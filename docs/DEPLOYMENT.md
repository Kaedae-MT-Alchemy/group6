# Alchemy360 — Deployment Guide & Staging Checklist

## 1. Staging Deployment Checklist (Requires Approval Before Remote Execution)

1. **Create Dedicated Staging Supabase Project**
   - Obtain staging **Project Ref**, `SUPABASE_URL`, and publishable `SUPABASE_ANON_KEY`.
   - Copy `config/staging.env.example.json` → `config/staging.json` (git-ignored) and populate values (ensure `APP_ENV` is `"staging"`, `PAYMENT_SANDBOX` is `true`, and `SUPABASE_URL` differs from `config/prod.json`).
2. **Dry-Run Pre-Flight Check (Safe Locally)**
   ```powershell
   .\scripts\deploy_staging.ps1
   ```
   Verifies `APP_ENV=staging`, blocks production URL overlap, checks all 4 migrations + 4 Edge Functions exist, never prints secret values, and writes a verification log under `logs/`.
3. **Apply Database Migrations in Order (Staging Only — Requires Explicit Approval)**
   - Order:
     1. `supabase/migrations/0001_init.sql`
     2. `supabase/migrations/0002_hardening_and_features.sql`
     3. `supabase/migrations/0003_staging_security_and_ai.sql`
     4. `supabase/migrations/0004_phase5_security_hardening.sql`
     5. `supabase/migrations/0005_rpc_privilege_hardening.sql`
   - Guided execution (prompts `"DEPLOY STAGING <project-ref>"`):
     ```powershell
     .\scripts\deploy_staging.ps1 -Execute
     ```
   - Or manual CLI commands:
     ```bash
     supabase login
     supabase link --project-ref <STAGING_PROJECT_REF>
     supabase db push
     ```
4. **Configure Server-Side Edge Function Secrets**
   ```bash
   supabase secrets set \
     SUPABASE_SERVICE_ROLE_KEY="<STAGING_SERVICE_ROLE_KEY>" \
     PAYMENT_WEBHOOK_SECRET="<STAGING_HMAC_SECRET>" \
     BILLPLZ_API_KEY="<BILLPLZ_SANDBOX_API_KEY>" \
     BILLPLZ_COLLECTION_ID="<BILLPLZ_SANDBOX_COLLECTION_ID>" \
     BILLPLZ_X_SIGNATURE_KEY="<BILLPLZ_SANDBOX_X_SIG_KEY>" \
     BILLPLZ_SANDBOX="true" \
     RESEND_API_KEY="<TEST_RESEND_KEY>" \
     EMAIL_WORKER_SECRET="<STAGING_WORKER_SECRET>" \
     EMAIL_FROM="MT Alchemy Staging <no-reply@your-verified-domain>" \
     AI_API_KEY="<STAGING_AI_PROVIDER_KEY>" \
     AI_PROVIDER="openai" \
     AI_MODEL="gpt-4o-mini"
   ```
   *(Valid `AI_PROVIDER` values: `openai`, `gemini`, `anthropic`. Optional: `AI_BASE_URL`.)*
5. **Deploy Edge Functions Manually (if not using `deploy_staging.ps1 -Execute`)**
   ```bash
   supabase functions deploy signed-download
   supabase functions deploy create-payment-checkout
   supabase functions deploy payment-webhook --no-verify-jwt
   supabase functions deploy send-email
   supabase functions deploy ai-assistant
   ```
6. **Create Staging Test Accounts & Load Dataset**
   - Create confirmed Auth users in **Supabase Dashboard → Authentication → Users** (or Admin API):
     - `learner@staging.local`
     - `employer@staging.local`
     - `trainer@staging.local`
     - `admin@staging.local`
   - Upload a real MP4 file into private bucket `course-materials` at path `eq-foundations/lesson1.mp4`.
   - Run `supabase/seeds/staging_seed.sql` in the staging SQL Editor.
7. **Execute Controlled Staging E2E Verification**
   ```bash
   flutter test test/staging_live_test.dart \
     --dart-define-from-file=config/staging.json \
     --dart-define=RUN_LIVE_STAGING_TESTS=true \
     --dart-define=TEST_LEARNER_EMAIL=learner@staging.local \
     --dart-define=TEST_LEARNER_PASSWORD=<PASS> \
     --dart-define=TEST_EMPLOYER_EMAIL=employer@staging.local \
     --dart-define=TEST_EMPLOYER_PASSWORD=<PASS> \
     --dart-define=TEST_TRAINER_EMAIL=trainer@staging.local \
     --dart-define=TEST_TRAINER_PASSWORD=<PASS> \
     --dart-define=TEST_ADMIN_EMAIL=admin@staging.local \
     --dart-define=TEST_ADMIN_PASSWORD=<PASS>
   ```

---

## 2. Flutter Web (GitHub Pages)

- Workflow: `.github/workflows/deploy.yml`
- Live URL: `https://muraripothuru.github.io/MtAlchemy360/`
- Required build flag for subpath hosting: `--base-href "/MtAlchemy360/"`
- Configure GitHub Actions repository variables/secrets (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `APP_ENV=production`, `PAYMENT_SANDBOX=false`) before expecting live auth/database/payment operations on the deployed web build.

## 3. Android Release Build

- Permissions configured in `android/app/src/main/AndroidManifest.xml` (`INTERNET`, `ACCESS_NETWORK_STATE`).
- `android/gradle.properties` sets `kotlin.incremental=false` for cross-drive build reliability on Windows.
- Commands:
  ```bash
  flutter build apk --release --dart-define-from-file=config/prod.json
  # or App Bundle:
  flutter build appbundle --release --dart-define-from-file=config/prod.json
  ```
