# Alchemy360 — Actions Requiring Explicit Human Approval

Before remote deployment or live staging execution can proceed, please approve and/or supply:

1. **Staging Supabase Project Credentials**
   - Provide `SUPABASE_URL` and publishable `SUPABASE_ANON_KEY` for a dedicated **staging** Supabase project (copy into git-ignored `config/staging.json`).
   - Optionally provide dedicated staging test accounts (`TEST_LEARNER_EMAIL`, `TEST_EMPLOYER_EMAIL`, `TEST_TRAINER_EMAIL`, `TEST_ADMIN_EMAIL`) or approve creating test users in staging Auth.
2. **Apply Database Migrations to Staging / Remote**
   - *Action*: Execute `supabase/migrations/0001_init.sql` followed by `supabase/migrations/0002_hardening_and_features.sql` against the target Supabase database (includes `course_lessons` video metadata and `course_materials_enrolled_read` Storage RLS).
   - *Risk*: Modifies remote schema, triggers, RPCs, storage buckets, and RLS policies.
3. **Deploy Edge Functions & Configure Server Secrets**
   - *Action*: Deploy `signed-download`, `payment-webhook`, `send-email`, and `ai-assistant`, and set secrets (`SUPABASE_SERVICE_ROLE_KEY`, `PAYMENT_WEBHOOK_SECRET`, `EMAIL_WORKER_SECRET`, `RESEND_API_KEY`, `AI_API_KEY`, `AI_PROVIDER`, `AI_MODEL`).
4. **Production Deployment / Live Payments (Hold Until Staging Passes)**
   - Do not apply to production or push to `origin/main` (triggers live GitHub Pages deployment) / activate live Billplz or paid email/AI services until staging verification passes.
