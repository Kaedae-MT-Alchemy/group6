# Alchemy360 — Actions Requiring Explicit Human Approval

None of the following external, destructive, financial, or production-impacting actions have been executed automatically:

1. **Remote Supabase Database Migrations**
   - *Action*: Apply `supabase/migrations/0001_init.sql` and `supabase/migrations/0002_hardening_and_features.sql` to your Supabase project (`supabase db push` or SQL Editor).
   - *Risk*: Modifies remote schema, RPCs, triggers, and RLS policies.
2. **Supabase Edge Functions Deployment & Secrets**
   - *Action*: Deploy `signed-download`, `payment-webhook`, and `send-email` and configure `SUPABASE_SERVICE_ROLE_KEY`, `PAYMENT_WEBHOOK_SECRET`, and `RESEND_API_KEY`.
   - *Risk*: Enables server-side file signing, webhook handling, and outbound emails.
3. **Production Environment Secrets (`SUPABASE_URL`, `SUPABASE_ANON_KEY`)**
   - *Action*: Create `config/dev.json` / `config/prod.json` (git-ignored) and set GitHub Actions repository variables/secrets if you want the GitHub Pages deployment connected to a live Supabase project.
4. **Live Payment Gateway Activation (Malaysia)**
   - *Action*: Register and configure a live Billplz / ToyyibPay / Stripe Malaysia account, set `PAYMENT_SANDBOX=false`, and toggle `feature_flags.payments_sandbox = false`.
   - *Risk*: Processes real financial transactions.
5. **Production Deployment of These New Changes to `main`**
   - *Action*: Pushing these local commits to `origin/main` triggers `.github/workflows/deploy.yml` (GitHub Pages deployment). Local changes are ready for your review before pushing.
