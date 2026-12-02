# Alchemy360 — Security Audit & Remediation

## Security Audit (`docs/SECURITY_AUDIT.md` & `docs/SECURITY_REMEDIATION.md`)

### Findings Identified & Remediated in Code / Migrations

1. **Quiz Correct-Answer Exposure (High)**
   - *Before*: `0001_init.sql` allowed `select using (true)` on `quiz_questions`, allowing REST clients to fetch `correct_index`.
   - *Fix* (`0002_hardening_and_features.sql` + `learning_repository.dart`): Restricted `quiz_questions` direct `SELECT` to `is_admin()` and added `get_quiz_questions(p_course_id)` RPC returning only `id, question, options, sort_order`.

2. **Client-Supplied Pricing & Negative Quantity Risk in `create_order` (Critical)**
   - *Before*: `create_order` trusted client-supplied `p_subtotal`, `p_discount`, `p_amount`, and `p_status`, did not guard `v_qty <= 0`, and had unprefixed parameter mismatch in `OrderRepository`.
   - *Fix*: `0002_hardening_and_features.sql` enforces `v_qty > 0`, locks product rows `FOR UPDATE`, recomputes subtotal, shipping, coupon discount, and total from DB tables, forces `pending` (or `paid` only when server total is `0`), and supports `idempotency_key`.

3. **Org Manager Privilege Escalation on `employees` / `course_assignments` (High)**
   - *Before*: `0001_init.sql` allowed any user whose `profiles.organization_id` matched to mutate `employees` or `course_assignments`.
   - *Fix*: Added `is_org_manager(p_org_id)` checking `role in ('employer', 'trainer', 'administrator')` and `is_active = true`.

4. **Profile Self-Modification & Account Deactivation (Medium)**
   - *Fix*: Tightened `profiles_update_own` to prevent modifying `role`, `organization_id`, `email_verified`, or `is_active`; added `deactivate_own_account()` RPC.

5. **Audit Log & Private Media Storage Access (Medium)**
   - *Fix*: Added `audit_admin_insert` policy, private storage buckets (`digital-products`, `course-materials`, `avatars`, `certificates`), `StorageRepository.validateUpload` (size + extension), `course_materials_enrolled_read` Storage RLS policy in `0002_hardening_and_features.sql` (restricting private lesson videos to enrolled learners, assigned trainers, or admins via short-lived signed URLs), and `signed-download` Edge Function verifying entitlement ownership.

6. **Production Demo-Mode Fail-Closed (High)**
   - *Fix*: `AppConfig.allowDemoFallback` and repositories refuse to serve sample catalogue/enrolment/portal data when `APP_ENV=production` and Supabase is unconfigured.

7. **Certificate Enumeration & Non-Manager Employee Invite (High — Stage 1 Audit)**
   - *Fix*: Dropped `certificates_public_verify` (`using (true)`) and replaced with exact-code `verify_certificate(p_code)` RPC; tightened `invite_employee` RPC to require `is_org_manager(p_organization_id)`.

8. **Edge Function Hardening (`payment-webhook`, `send-email`, `ai-assistant`)**
   - *Fix*: Added JSON parse guard, order verification, and `payments` insert in `payment-webhook`; administrator/worker-secret auth and HTML escaping in `send-email`; and in `ai-assistant`, enforced authenticated JWT verification, per-user rate limiting, input/history length caps, 18s upstream timeout, user-scoped RLS context queries (preventing access to unenrolled courses or quiz answers), server-side `AI_API_KEY` handling only, and strict non-mutation / non-clinical system instructions.

### Remaining External Verification Required
- Apply `0001_init.sql` and `0002_hardening_and_features.sql` to a staging/live Supabase project (requires owner approval) and run multi-role RLS integration checks.
- Configure `PAYMENT_WEBHOOK_SECRET`, `RESEND_API_KEY`, and `AI_API_KEY` (+ optional `AI_PROVIDER`, `AI_MODEL`) in Supabase Edge Function secrets before enabling live payments, email delivery, or AI chat.
