# Alchemy360 - Development Progress

## Verified Checkpoint (Runs `46811203562`, `46812243763` on `main` / `b3c1103`)

- **GitHub Actions Presence**: Verified `SUPABASE_ANON_KEY` (Repository Secret) and `SUPABASE_URL`, `APP_ENV` (Repository Variables) are present on `Muraripothuru/MtAlchemy360` (secret values never printed; only names/timestamps surfaced via `gh`).
- **APP_ENV Value Cleanup**: Repository Variable `APP_ENV` was contaminated with a leading whitespace character and has been reset to clean `production` via `gh variable set`. Re-verified in fresh Actions run: `APP_ENV: production`.
- **Workflow & Live Website (`46812243763`): `Deploy Flutter Web to GitHub Pages` succeeded (`build` ~1m41s, `deploy` ~4s). Build log confirmed `SUPABASE_URL: https://jcyyjdypdnejmqtlvqkt.supabase.co`, real anon key present, `APP_ENV: production`, `PAYMENT_SANDBOX: false`; build completed `✓ Built build/web`, artifact uploaded, deployment reported success.
- **Live Supabase Connectivity (Verified)**: Production project `https://jcyyjdypdnejmqtlvqkt.supabase.co` is LIVE - GoTrue `/auth/v1/health` returned HTTP 200 (`{"version":"v2.199.0",...}`); anon key accepted by the Supabase gateway (validity checked against the live project, secret never printed).
- **Compiled Production Artifact (Verified)**: Live `https://muraripothuru.github.io/MtAlchemy360/main.dart.js` contains the real project URL (`https://jcyyjdypdnejmqtlvqkt.supabase.co`) and the real publishable anon key, plus clean `APP_ENV=production`; placeholder markers (`your-project-ref`, `YOUR_*_PROJECT`) are absent from the compiled values.
- **Live Supabase Health Check (Database Schema Pending)**: PostgREST probes for `public.profiles`, `public.courses`, `public/orders`, and `public/quiz_questions` returned `PGRST205 Could not find the table ... in the schema cache` - confirming migrations `0001_init.sql` through `0005_rpc_privilege_hardening.sql` have NOT yet been applied to the production project.
- **Auth Tests (Registration / Login / Logout / Session)**: Still NOT executed/claimed. Blocked until production migrations are applied, Supabase Auth URL/redirect configuration for the GitHub Pages origin is confirmed, and an approved test account exists.

## Unblocked / In-Flight Items

- Production migrations (`0001`-`0005`) pending explicit human approval before execution (plan prepared; not executed).
- Supabase Auth URL Configuration (Site URL / redirect URLs) pending dashboard verification (could not be read without a Supabase admin access token from this environment).
- Edge Function deployment, server-side secrets, Billplz live activation, and Resend live email remain gated behind approvals (see `docs/APPROVAL_REQUIRED_ACTIONS.md`).

## Local Verification (Post-Final Code Edit)

- `flutter analyze` (`4.2s`, 0 issues), `flutter test` (`51/51` passed), `flutter build web --release --base-href "/MtAlchemy360/"` (`47.9s`, 0 secret matches), `Get-Command .\scripts\deploy_staging.ps1` (syntax OK).
## Phase 1 - Supabase Database and Backup (Current Status)

- **Backup**: BLOCKED - `supabase db dump --remote` requires Docker/Podman; Docker is not installed/available in this environment; `supabase backups list` showed PITR disabled/no backups. No complete, verifiable backup exists. Migrations were NOT applied.
- **Migration inspection**: Local migrations `0001_init.sql` through `0005_rpc_privilege_hardening.sql` inspected (ordering, dependencies, safety, destructive operations, RLS, grants, functions, indexes). Audit recorded in `docs/SECURITY_REMEDIATION.md`.
- **Production state**: Remote migration history empty; expected tables absent (PGRST205) -> migrations pending application.
- **Actions taken**: No production data modified, no migrations applied, no users created, no RLS changed.

## Phase 1 - Next Steps

- Resolve Docker availability or use supported alternative backup method (Dashboard PITR).
- After verified backup: prepare migrations 0001-0005 in order, inspect statements, await explicit approval, then apply (no seeds).