# Alchemy360 — Production Readiness Report

**Overall Status**: **NOT READY FOR PRODUCTION DEPLOYMENT** until a live Supabase project is provisioned, `0001_init.sql` + `0002_hardening_and_features.sql` are applied, Edge Functions/secrets are deployed, and live end-to-end verification is completed.

## Feature Classification

### IMPLEMENTED AND VERIFIED (Local Static Analysis, Unit/Widget Tests & Web Build)
- Centralized environment configuration & validation (`lib/config/app_config.dart`, `config/*.example.json`, `.env.example`)
- Granular backend lifecycle & health status (`BackendStatus`, `Backend.checkHealth()`, `BackendStatusBanner` in `AppShell`/`PortalShell`)
- RBAC route guards & role-based home routing (`lib/routes.dart`, `UserProfile.homeRoute`)
- Full Riverpod migration across all 26 routed screens (zero remaining UI `AppState.instance` dependencies)
- Public Website (`Home`, `About`, `Services`, `Learning Hub`, `Store`, `Insights`, `Contact`)
- Client-side storage upload validation (`StorageRepository.validateUpload`) and server-side quiz grading rules

### IMPLEMENTED BUT NOT VERIFIED AGAINST LIVE SERVICE
- Supabase Auth (Sign up, Sign in, Password reset, Email confirmation, Session persistence)
- PostgreSQL schema, RLS policies, and RPCs (`supabase/migrations/0001_init.sql`, `0002_hardening_and_features.sql`)
- Supabase Realtime (`RealtimeCoordinator` in `lib/services/realtime_service.dart`) and In-App Notifications (`NotificationRepository`)
- LMS persistence (`ProgressRepository`, `QuizRepository` via `get_quiz_questions` + `submit_quiz_attempt`, `CertificateRepository`)
- Commerce (`OrderRepository.createOrder` with server-side pricing/stock/idempotency, `recordSandboxPayment`, `DigitalLibraryRepository` via `signed-download`)
- Employer Portal (`PortalRepository`), Trainer Portal (`TrainerRepository`), and Admin Portal (`AdminRepository`)
- Supabase Edge Functions (`signed-download`, `payment-webhook`, `send-email`)

### BLOCKED BY CONFIGURATION
- Live Supabase connectivity (`SUPABASE_URL`, `SUPABASE_ANON_KEY` not supplied in workspace or CI secrets)
- Email delivery (`RESEND_API_KEY` not configured)
- Payment gateway webhook signature verification (`PAYMENT_WEBHOOK_SECRET` not configured)

### PENDING APPROVAL
- Applying `0001_init.sql` & `0002_hardening_and_features.sql` to remote Supabase database
- Deploying Supabase Edge Functions and setting server secrets
- Activating live Malaysia payment gateway (Billplz / ToyyibPay / Stripe)
- Pushing local changes to `origin/main` (triggers `.github/workflows/deploy.yml` GitHub Pages deployment)
