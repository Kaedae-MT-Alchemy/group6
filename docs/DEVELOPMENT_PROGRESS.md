# Alchemy360 — Development Progress

## Completed Engineering Phases

- **Phase A (Inspection & Audit)**: Audited all 26 routes, state providers, repositories, Supabase SQL, CI, Web, and Android configs.
- **Phase B & C (Backend Config & Environments)**: Implemented `AppEnvironment`, `AppConfig.validate()`, `BackendStatus`, `Backend.checkHealth()` / `retry()`, `backendStatusProvider`, `BackendStatusBanner` in both shells, `config/*.example.json` + `.env.example`, and Android network permissions.
- **Phase D–O (Supabase Schema, Auth, Realtime, LMS, Portals, Commerce, Sandbox Payments, Email Outbox & Storage)**:
  - Authored `supabase/migrations/0002_hardening_and_features.sql`.
  - Authored Edge Functions: `signed-download`, `payment-webhook`, `send-email`.
  - Migrated all remaining Commerce, LMS, Employer, and Admin screens off `AppState` to Riverpod.
  - Added Trainer Portal (`/trainer`), `RealtimeCoordinator`, `NotificationRepository`, `StorageRepository`, and `CertificateRepository` UI wiring.
- **Phase Q–U (Security, Testing & CI)**:
  - Added `test/backend_config_test.dart`, `test/auth_guards_test.dart`, `test/portal_routes_test.dart`, and `/trainer` in `test/all_routes_test.dart`.
  - Fixed `AppLogo` and `DropdownButtonFormField` layout overflows discovered by `portal_routes_test.dart`.
  - Updated `.github/workflows/ci.yml` to verify `flutter build web --base-href "/MtAlchemy360/"`.
