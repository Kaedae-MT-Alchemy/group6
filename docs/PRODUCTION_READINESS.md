# Alchemy360 — Production Readiness Report (Blocker Status Update)

**Overall Status**: **Not ready** / **Awaiting approval** — local code blockers resolved (strict `PUBLIC`/`anon` RPC privilege revocation `0005_rpc_privilege_hardening.sql`, Malaysia Billplz checkout adapter `create-payment-checkout`, Billplz `x_signature` webhook verification, `npx supabase` CLI fallback in `scripts/deploy_staging.ps1`, 51/51 local tests, Web build verified); **Phase 6 is NOT complete yet** because external staging infrastructure credentials, provider test keys, and human deployment approval are still required to run live validation.

## Blocker Status Summary

1. **Staging Supabase Project & `config/staging.json`**: **Blocked (External Input Needed)** — `.gitignore` & template ready; no staging `SUPABASE_URL`/`SUPABASE_ANON_KEY` supplied yet.
2. **Supabase CLI**: **Resolved (`npx supabase` fallback)** — `npx 11.17.0` available locally; `deploy_staging.ps1` automatically resolves `supabase` or `npx --yes supabase`.
3. **Sensitive RPC `PUBLIC`/`anon` Privileges**: **Resolved Locally (`0005_rpc_privilege_hardening.sql`)** — awaiting remote DB migration approval.
4. **Malaysia Payment Gateway Checkout Adapter**: **Implemented Locally (`create-payment-checkout` + Billplz `x_signature`)** — awaiting Billplz sandbox credentials, deployment approval, and live webhook testing.
5. **Email Delivery (Resend & Approved Test Recipients)**: **Blocked (External Secrets & Approval Needed)** — `send-email` implemented; awaiting staging `RESEND_API_KEY`, verified sender domain (`EMAIL_FROM`), and approved test-recipient test.
6. **Live AI, Video Streaming, RLS & 4-Role E2E**: **Blocked (Pending Staging Deployment)** — automated suite ready in `test/staging_live_test.dart` (`RUN_LIVE_STAGING_TESTS=true`).
