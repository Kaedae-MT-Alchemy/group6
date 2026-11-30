# Alchemy360 — Actions Requiring Explicit Human Approval

Before Stages 3–9 can execute against a real staging Supabase backend, please approve and/or supply:

1. **Staging Supabase Project Credentials**
   - Provide `SUPABASE_URL` and publishable `SUPABASE_ANON_KEY` for a dedicated **staging** Supabase project (copy into git-ignored `config/staging.json`).
   - Optionally provide dedicated staging test accounts (`TEST_LEARNER_EMAIL`, `TEST_EMPLOYER_EMAIL`, `TEST_TRAINER_EMAIL`, `TEST_ADMIN_EMAIL`) or approve creating test users in staging Auth.
2. **Apply Database Migrations to Staging**
   - *Action*: Execute `supabase/migrations/0001_init.sql` followed by `supabase/migrations/0002_hardening_and_features.sql` against the staging database.
   - *Risk*: Modifies remote staging schema, triggers, RPCs, storage buckets, and RLS policies.
3. **Deploy Edge Functions & Test Secrets to Staging**
   - *Action*: Deploy `signed-download`, `payment-webhook`, and `send-email`, and set staging secrets (`SUPABASE_SERVICE_ROLE_KEY`, `PAYMENT_WEBHOOK_SECRET`, `EMAIL_WORKER_SECRET`, optional test `RESEND_API_KEY`).
4. **Production Deployment / Live Payments (Hold Until Staging Passes)**
   - Do not apply to production or push to `origin/main` / activate live Billplz/email until staging Stages 4–9 pass.
