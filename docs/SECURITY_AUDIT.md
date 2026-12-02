# Alchemy360 — Security Audit & Remediation

## Security Audit Findings Identified & Remediated

1. **Quiz Correct-Answer Exposure & Concurrency Rate-Limit Race (High)** — `0002_hardening_and_features.sql`, `0004_phase5_security_hardening.sql`
   - Restricted direct `quiz_questions` `SELECT` to `is_admin()`, exposed safe `get_quiz_questions(p_course_id)` RPC, and added `pg_advisory_xact_lock` in `submit_quiz_attempt` to prevent parallel burst attempts from bypassing the 10 attempts/24h cap.

2. **Client-Supplied Pricing & Negative Quantity Risk in `create_order` (Critical)** — `0002_hardening_and_features.sql`
   - Server locks product rows `FOR UPDATE`, validates `v_qty > 0`, recomputes subtotal/shipping/coupon/total from database tables, and enforces idempotency keys.

3. **Atomic Webhook Deduplication & Failure Stock Restoration (High)** — `0004_phase5_security_hardening.sql`, `supabase/functions/payment-webhook/index.ts`
   - Moved webhook verification post-HMAC transition into atomic `apply_payment_webhook` RPC (restricted strictly to `service_role`), handling unique-violation deduplication (`payment_webhook_events`), order lock (`FOR UPDATE`), digital entitlements, confirmation outbox, and reserved stock restoration on `failed` webhooks.

4. **Employer Organization Isolation & Multi-Tenant Boundaries (High)** — `0002_hardening_and_features.sql`, `0004_phase5_security_hardening.sql`
   - Restricted `organizations` `INSERT` (`orgs_insert_employer`) to active `employer` / `administrator` profiles, tightened `employees_org`, `assignments_org`, `orders_own`, and `invite_employee` to `is_org_manager(organization_id)` (`employer`, `trainer`, `administrator`) so regular non-manager org members cannot read peer employee emails or company orders.

5. **Trainer Assignment & Session Spoofing Protection (High — Phase Five)** — `0004_phase5_security_hardening.sql`
   - Added `is_assigned_trainer(p_course_id)` requiring an active `trainer` row in `course_trainers` (or admin), applied it to `training_sessions_trainer` policies so unassigned users/trainers cannot create/modify sessions on other courses, and restricted `trainer_assigned_learners()` to active `trainer` / `administrator` profiles.

6. **Enrollment Progress Tampering, Video Completion & Quiz-Bypass Protection (High — Phases Four & Five)** — `0003_staging_security_and_ai.sql`, `0004_phase5_security_hardening.sql`
   - Replaced `enrollments_own` (`FOR ALL`) with granular `SELECT`, `INSERT` (`progress = 0`, `completed_lessons = '[]'`), and `UPDATE` (locking `progress` and `completed_lessons` via subquery `WITH CHECK`).
   - Added `lesson_progress`, `report_lesson_watch`, and server-enforced `record_lesson_completion(uuid, text, numeric)` validating real `course_lessons` membership, rejecting `'quiz'` lesson spoofing (quizzes unlock only via passing `submit_quiz_attempt`), enforcing `>= 0.85` watch ratio on video lessons, and verifying quiz pass inside `issue_certificate`.

7. **Private Storage Path Traversal & TTL Hardening (Medium — Phase Five)** — `lib/repositories/storage_repository.dart`, `supabase/functions/signed-download/index.ts`
   - Added `StorageRepository.validateObjectPath` + signed URL TTL clamping (`10..3600s`), matching path checks (`..`, leading `/`, `\`) in `signed-download`, and `'course-materials/'` prefix resilience in Storage RLS.

8. **AI Persistent Quota & Prompt-Injection Defense (High — Phases Four & Five)** — `0003_staging_security_and_ai.sql`, `supabase/functions/ai-assistant/index.ts`
   - Enforced advisory-locked persistent DB quota (`check_and_record_ai_usage`: 15 req / 10 min + 60 req / 24h, `service_role` only), expanded prompt-injection / exfiltration patterns, wrapped queries in `<user_query>` tags, removed all PII from system context, capped output at 450 tokens, and fixed `courses.blurb` schema selection.

9. **Environment Config Isolation (Medium — Phase Five)** — `lib/config/app_config.dart`, `scripts/deploy_staging.ps1`
   - Added template placeholder rejection (`YOUR_DEV_PROJECT`, `YOUR_STAGING_PROJECT`, `YOUR_PROD_PROJECT`, `YOUR_STAGING_SUPABASE_...`) and rejected `PAYMENT_SANDBOX=true` when `APP_ENV=production`.

10. **Strict `PUBLIC`/`anon` RPC Privilege Revocation & Malaysia Billplz Adapter (High — Phase Six Blocker Resolution)** — `0005_rpc_privilege_hardening.sql`, `create-payment-checkout/index.ts`, `payment-webhook/index.ts`
    - Explicitly revoked PostgreSQL default `PUBLIC` and `anon` execute permissions across all 13 authenticated RPCs (`is_admin`, `is_org_manager`, `is_assigned_trainer`, `deactivate_own_account`, `invite_employee`, `signed_download_url`, `submit_quiz_attempt`, `report_lesson_watch`, `record_lesson_completion`, `issue_certificate`, `trainer_assigned_learners`, `create_order`, `record_sandbox_payment`) and stripped `PUBLIC`/`anon`/`authenticated` from `check_and_record_ai_usage`, `apply_payment_webhook`, `handle_new_user`, and `sync_email_verified`.
    - Implemented Billplz v3 hosted bill creation (`create-payment-checkout` Edge Function using server-only `BILLPLZ_API_KEY` and `BILLPLZ_COLLECTION_ID`, sandbox or live host toggle) and added Billplz form-encoded `x_signature` HMAC-SHA256 verification alongside raw JSON `x-signature` inside `payment-webhook`.

---

## Post-Production-Connection Verification (Live Client Bundle Secret Scan - 2026-12-02)

- **Live bundle scanned**: `https://muraripothuru.github.io/MtAlchemy360/main.dart.js` (served by GitHub Pages for build `46812243763`, commit `b3c1103`).
- **Scan pattern**: service-role key, `SUPABASE_SERVICE_ROLE`, `AI_API_KEY`, `PAYMENT_WEBHOOK_SECRET`, `RESEND_API_KEY`, `BILLPLZ_API_KEY`, `BILLPLZ_X_SIGNATURE`, database password, `postgres://` URI, and JWT prefix patterns.
- **Result**: **PASS - 0 matches** in the deployed production bundle. No server-side secrets are exposed to the Flutter client.

## Current Production Security Status

- RLS: enabled on intended tables (pending migration application on live project).
- Sensitive RPC `PUBLIC`/`anon` revocation: implemented in `0005_rpc_privilege_hardening.sql` (pending live application).
- Production payment sandbox: `PAYMENT_SANDBOX=false` in GitHub Actions build defines (Billplz live activation still pending approval).