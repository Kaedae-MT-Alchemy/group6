# Alchemy360 — Phase 7 Production Operations, Security & Recovery Runbook

> **Gate Notice:** Phase 6 controlled staging validation has **not executed yet**. Do **not** apply production migrations, set production secrets, enable live payments, publish Play Store builds, or trigger live GitHub Pages deployment until Phase 6 passes cleanly and explicit human approvals are granted.

---

## 1. Production Environment Separation Checklist (Phase 7.2)

- **Dedicated Supabase Production Project**: Separate `project-ref`, `SUPABASE_URL`, and publishable `SUPABASE_ANON_KEY` from staging (stored in git-ignored `config/prod.json` and GitHub Repository Secrets/Variables, never committed).
- **Mandatory Compile-Time Flags**:
  - `APP_ENV=production` (disables demo-mode fallback cleanly across all repositories).
  - `PAYMENT_SANDBOX=false` (enforced by `AppConfig.validateValues`: setting `PAYMENT_SANDBOX=true` in production fails validation).
  - `PAYMENT_PROVIDER=billplz` (only after merchant onboarding and checkout adapter verification).
  - `CONTACT_EMAIL` set to verified production address; `CERTIFICATE_BASE_URL` set to production verification URL.
- **Auth Redirect URLs (Supabase Auth → URL Configuration)**:
  - Web: `https://muraripothuru.github.io/MtAlchemy360/`
  - Android deep link: `my.mtalchemy://login-callback`
- **Secret Boundary Verification**:
  - Client builds (`build/web`, `.apk`, `.aab`) contain **zero** `SUPABASE_SERVICE_ROLE_KEY`, `AI_API_KEY`, `PAYMENT_WEBHOOK_SECRET`, `RESEND_API_KEY`, or keystore passwords.

---

## 2. Production Database Migration, Backup & Recovery Plan (Phase 7.3)

- **Migration Order (Production — Requires Explicit Approval)**:
  1. Take a pre-migration snapshot (`pg_dump` / Supabase PITR checkpoint / daily backup verification).
  2. Apply in exact order:
     - `supabase/migrations/0001_init.sql`
     - `supabase/migrations/0002_hardening_and_features.sql`
     - `supabase/migrations/0003_staging_security_and_ai.sql`
     - `supabase/migrations/0004_phase5_security_hardening.sql`
     - `supabase/migrations/0005_rpc_privilege_hardening.sql`
  3. **NEVER execute `supabase/seeds/staging_seed.sql`** against production; seed real production courses, lessons, media, and products explicitly.
- **Rollback Limitations & Recovery**:
  - Migrations drop legacy vulnerable policies/signatures (`create_order` 11-arg, `record_lesson_completion` 2-arg, `enrollments_own`, `quiz_questions_read`, `certificates_public_verify`) and alter `profiles`/`orders`/`ai_usage_logs`/`lesson_progress`.
  - Forward-fix patches or pre-migration Supabase PITR / `pg_dump` snapshot restore are required rather than ad-hoc down-scripts once live traffic writes data.

---

## 3. Edge Functions, Payments & Email Integration (Phases 7.4–7.5)

- **Edge Functions**: `signed-download`, `create-payment-checkout`, `payment-webhook --no-verify-jwt`, `send-email`, `ai-assistant`.
- **Production Secrets (`supabase secrets set`)**:
  `SUPABASE_SERVICE_ROLE_KEY`, `PAYMENT_WEBHOOK_SECRET`, `BILLPLZ_API_KEY`, `BILLPLZ_COLLECTION_ID`, `BILLPLZ_X_SIGNATURE_KEY`, `BILLPLZ_SANDBOX`, `RESEND_API_KEY`, `EMAIL_WORKER_SECRET`, `EMAIL_FROM`, `AI_API_KEY`, `AI_PROVIDER`, `AI_MODEL`, optional `AI_BASE_URL`.
- **Malaysia Payment Status**:
  - Hosted Billplz v3 bill creation (`create-payment-checkout`, wired via `OrderRepository.createPaymentCheckout` and `ConfirmationScreen`), HMAC-SHA256 webhook verification (`x-signature` JSON and Billplz `x_signature` form callbacks), replay protection (`payment_webhook_events`), idempotent order transition, digital entitlement grant, and stock restoration on failure are all implemented.
  - **Gap**: Staging sandbox E2E test with Billplz sandbox credentials and production Billplz merchant verification (`BILLPLZ_SANDBOX=false`) have not executed yet. Keep live billing disabled until merchant onboarding & staging pass.
- **Email Domain Readiness**:
  - Before enabling live `send-email`, verify SPF, DKIM, and DMARC DNS records on the sending domain matching `EMAIL_FROM` in Resend, and run approved test-recipient deliveries first.

---

## 4. Android Release Signing (Phase 7.8)

- `android/app/build.gradle.kts` reads git-ignored `android/key.properties` when present (`android/key.properties.example` provided); keep upload keystores (`*.jks`, `*.keystore`) outside version control.

---

## 5. Operational Monitoring & Maintenance Checklist (Phase 7.9)

- **Database & RLS Health**: Monitor Postgres CPU/connections, slow queries (`pg_stat_statements`), `ai_usage_logs` daily spikes, and `audit_log` role/flag mutations.
- **Edge Functions & Auth**: Alert on HTTP `5xx`/`502`/`504` rates in `ai-assistant`, `401`/`403` bursts on `payment-webhook` / `signed-download`, and failed Auth logins / unusual password reset volume.
- **Payment & Email Reconciliation**: Alert on `orders.status = 'pending'` older than gateway expiry and `email_outbox.status = 'failed'` rows.
- **AI Cost Control**: Monitor `ai_usage_logs` daily volume (`60 req/user/24h` enforced server-side) and billing thresholds at the configured AI provider (`AI_PROVIDER`).
- **Storage & Media**: Track bucket capacity across `avatars`, `course-materials`, `digital-products`, `certificates`, and client video playback error rates.
- **Backup & Incident Cadence**: Automated daily DB snapshots (plus PITR in production), monthly dependency & vulnerability review (`flutter pub outdated`, Edge Function Deno pin audits), and documented incident escalation via owner/security contact.
