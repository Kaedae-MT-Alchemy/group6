# Alchemy360 — Actions Requiring Explicit Human Approval

Phase 6 staging validation must pass before executing any production approvals below.

## Approval Requests (Staging First, Then Production)

1. **Staging Database, Seed, Media, Secrets & Edge Functions**
   - *Action*: Populate git-ignored `config/staging.json`, apply `0001_init.sql` → `0005_rpc_privilege_hardening.sql`, run `supabase/seeds/staging_seed.sql`, upload MP4 to `course-materials/eq-foundations/lesson1.mp4`, set staging secrets (including Billplz sandbox, Resend test, AI test keys), deploy all 5 Edge Functions (`signed-download`, `create-payment-checkout`, `payment-webhook`, `send-email`, `ai-assistant`), and run `test/staging_live_test.dart`.
   - *Target environment*: Staging Supabase project.
   - *Resources affected*: Staging Postgres schema, Storage buckets, 5 Edge Functions, 4 Auth test accounts.
   - *Reason*: Satisfy mandatory Phase 6 E2E gate prior to production.
   - *Risks*: Schema modification on staging; test API/email quota usage.
   - *Recovery/Rollback*: Reset staging DB or restore staging snapshot (zero effect on production).

2. **Production Database Migrations (`0001`–`0005` ONLY — NO `staging_seed.sql`)**
   - *Action*: Take pre-migration DB snapshot (`pg_dump`/PITR checkpoint) and apply `0001_init.sql` → `0005_rpc_privilege_hardening.sql`.
   - *Target environment*: Dedicated Production Supabase project.
   - *Resources affected*: Production tables, RLS policies, RPCs, triggers, Storage policies.
   - *Reason*: Enforce production schema, strict `PUBLIC`/`anon` RPC privilege revocation, RLS isolation, video/quiz/certificate integrity, atomic orders/webhooks, and AI quotas.
   - *Risks*: Drops/replaces superseded policies/signatures and revokes public function defaults; use snapshot restore / forward fix if rollback needed.
   - *Recovery/Rollback*: Restore from pre-migration backup / Supabase PITR checkpoint.

3. **Production Server Secrets & Edge Functions Deployment**
   - *Action*: Set `SUPABASE_SERVICE_ROLE_KEY`, `PAYMENT_WEBHOOK_SECRET`, `BILLPLZ_API_KEY`, `BILLPLZ_COLLECTION_ID`, `BILLPLZ_X_SIGNATURE_KEY`, `BILLPLZ_SANDBOX="false"`, `RESEND_API_KEY`, `EMAIL_WORKER_SECRET`, `EMAIL_FROM`, `AI_API_KEY`, `AI_PROVIDER`, `AI_MODEL` and deploy all 5 Edge Functions.
   - *Target environment*: Production Supabase project.
   - *Resources affected*: Production Edge Functions & third-party provider quotas.
   - *Reason*: Power server-side AI, Billplz checkout/webhooks, signed downloads, and outbox email.
   - *Risks*: Runtime errors or API spend on misconfiguration; rotate secrets or unset keys to fail closed.
   - *Recovery/Rollback*: Rotate secrets (`supabase secrets set`) or redeploy previous Edge Function revision.

4. **Verified Email Domain DNS & Live Payment Activation**
   - *Action*: Verify SPF, DKIM, and DMARC DNS records for `EMAIL_FROM` in Resend, verify Billplz production merchant account, set `PAYMENT_SANDBOX=false` in prod config, and verify with an approved test delivery/transaction.
   - *Target environment*: DNS, Resend, Billplz, Production backend.
   - *Resources affected*: Customer payments and outbound emails.
   - *Reason*: Prevent unauthenticated email drops or failed/unverified payment capture.
   - *Risks*: Financial / deliverability issues if misconfigured.
   - *Recovery/Rollback*: Disable `payments_enabled` feature flag or revert `BILLPLZ_SANDBOX`; reconcile via `payment_webhook_events` and `payments`.

5. **Production Web Push & Android Play Store Publication**
   - *Action*: Configure production GitHub secrets/vars (`APP_ENV=production`, `PAYMENT_SANDBOX=false`), push verified commit to `origin/main`, provision local upload keystore in `android/key.properties`, and publish signed `.aab`.
   - *Target environment*: GitHub Pages (`MtAlchemy360`) & Google Play Console.
   - *Resources affected*: Live public website and Play Store listing.
   - *Reason*: Publish updated production apps only after Phase 6 + production smoke tests pass.
   - *Risks*: Public regression if released before staging E2E passes.
   - *Recovery/Rollback*: Revert `main` commit and re-run GitHub Pages workflow; halt Play Console rollout.
