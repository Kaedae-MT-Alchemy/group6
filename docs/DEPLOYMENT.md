# Alchemy360 — Deployment Guide

## Flutter Web (GitHub Pages)

- Workflow: `.github/workflows/deploy.yml`
- Live URL: `https://muraripothuru.github.io/MtAlchemy360/`
- Required build flag for subpath hosting: `--base-href "/MtAlchemy360/"`
- To connect the deployed web build to a live Supabase project, configure GitHub Actions repository variables/secrets (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `APP_ENV=production`) and pass them as `--dart-define` arguments to `flutter build web`.

## Android

- Permissions configured in `android/app/src/main/AndroidManifest.xml` (`INTERNET`, `ACCESS_NETWORK_STATE`).
- Build command:
  ```bash
  flutter build apk --release --dart-define-from-file=config/prod.json
  # or App Bundle:
  flutter build appbundle --release --dart-define-from-file=config/prod.json
  ```

## Supabase Backend

1. Run `supabase/migrations/0001_init.sql` then `supabase/migrations/0002_hardening_and_features.sql`.
2. Deploy Edge Functions in `supabase/functions/` (`signed-download`, `payment-webhook`, `send-email`).
3. Configure Edge Function secrets (`SUPABASE_SERVICE_ROLE_KEY`, `PAYMENT_WEBHOOK_SECRET`, `RESEND_API_KEY`).
