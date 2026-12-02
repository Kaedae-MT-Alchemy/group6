# Alchemy360 — Environment & Secrets Setup

## Root Cause of `"Backend is not configured"`

The Flutter app reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` at compile/run time via `--dart-define` / `--dart-define-from-file` in `lib/config/app_config.dart`. Previously:
- No `--dart-define-from-file` templates existed in the repo.
- `Backend` only tracked a single boolean (`_configured`), failing to distinguish missing config from invalid URLs, initialization failures, or temporary network unavailability.
- `BackendStatusBanner` was not mounted in `AppShell` or `PortalShell`.
- `android/app/src/main/AndroidManifest.xml` lacked `INTERNET` and `ACCESS_NETWORK_STATE` permissions for release Android builds.

## Where to Obtain Values

1. Open your Supabase project dashboard → **Project Settings → API**.
2. Copy:
   - **Project URL** → `SUPABASE_URL` (e.g. `https://xyzcompany.supabase.co`)
   - **Publishable / anon key** → `SUPABASE_ANON_KEY` (safe for client use when RLS is enabled; **never** use the `service_role` key in Flutter).
3. Optional compile-time defines:
   - `CONTACT_EMAIL`: recipient email for contact/enquiry and Gmail compose flows.
   - `CERTIFICATE_BASE_URL`: public verification URL prefix.
   - `PAYMENT_PROVIDER`: `sandbox` (dev/staging) or `billplz` (Malaysia production).
   - `PAYMENT_SANDBOX`: `true` in dev/staging, `false` in production.

## Environment Files

Templates are provided in `config/` and `.env.example` (real `config/*.json` files are git-ignored):
- `config/dev.env.example.json` → copy to `config/dev.json`
- `config/test.env.example.json` → copy to `config/test.json`
- `config/staging.env.example.json` → copy to `config/staging.json`
- `config/prod.env.example.json` → copy to `config/prod.json`

## Running & Building

```bash
# Local development
flutter run -d chrome --dart-define-from-file=config/dev.json

# Production Web build (GitHub Pages subpath)
flutter build web --base-href "/MtAlchemy360/" --dart-define-from-file=config/prod.json

# Production Android APK / App Bundle
flutter build apk --release --dart-define-from-file=config/prod.json
```

In `APP_ENV=production`:
- Demo-mode fallback is disabled: missing or invalid Supabase config displays an explicit configuration error instead of sample data.
- `PAYMENT_SANDBOX=true` is rejected by `AppConfig.validateValues(...)` so staging/sandbox configuration cannot accidentally mix into production builds.
- Placeholder values (`YOUR_DEV_PROJECT`, `YOUR_STAGING_PROJECT`, `YOUR_PROD_PROJECT`, `YOUR_STAGING_SUPABASE_...`, etc.) are rejected cleanly.

## Supabase Edge Function Secrets (Server-Side Only)

Set these via Supabase CLI (`supabase secrets set ...`), **never** in Flutter or GitHub Pages:
- `SUPABASE_SERVICE_ROLE_KEY`
- `PAYMENT_WEBHOOK_SECRET`
- `BILLPLZ_API_KEY` (for `create-payment-checkout` Edge Function)
- `BILLPLZ_COLLECTION_ID`
- `BILLPLZ_X_SIGNATURE_KEY`
- `BILLPLZ_SANDBOX` (`true` in staging sandbox, `false` only in verified live production)
- `RESEND_API_KEY` (for `send-email` Edge Function)
- `EMAIL_FROM`
- `EMAIL_WORKER_SECRET`
- `AI_API_KEY` (provider API key for `ai-assistant` Edge Function)
- `AI_PROVIDER` (`openai` default | `gemini` | `anthropic`)
- `AI_MODEL` (optional override, e.g. `gpt-4o-mini`, `gemini-2.0-flash`, `claude-3-5-haiku-latest`)
- `AI_BASE_URL` (optional OpenAI-compatible base URL)
