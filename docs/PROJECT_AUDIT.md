# Alchemy360 — Project Audit

## Findings Resolved

1. **Backend Configuration Root Cause**:
   - `AppConfig` relied on `--dart-define` with no templates, no format/placeholder validation, and a binary `Backend.isConfigured` flag that could not separate missing config from initialization failures or temporary offline states.
   - `BackendStatusBanner` was never mounted, and Android release builds lacked `INTERNET` / `ACCESS_NETWORK_STATE` permissions.
   - *Resolved*: Added `AppEnvironment`, `ConfigValidationResult`, `BackendStatus` enum (`initializing`, `configurationMissing`, `configurationInvalid`, `initializationError`, `configured`, `connected`, `unavailable`, `error`), `Backend.checkHealth()` + `retry()`, `backendStatusProvider`, mounted `BackendStatusBanner` in `AppShell` and `PortalShell`, added `config/*.example.json` + `.env.example`, and disabled demo fallback in `APP_ENV=production`.
2. **Legacy `AppState` Migration**:
   - Completed migration of all remaining 9 screens (`confirmation_screen`, `my_orders_screen`, `course_player_screen`, `learner_dashboard_screen`, `employer_dashboard_screen`, `employees_screen`, `assign_course_screen`, `reports_screen`, `admin_portal_screen`) to Riverpod providers.
3. **Trainer Portal**:
   - Added `/trainer` route, `AccessRole.trainer` guard, `TrainerRepository`, `trainerPortalProvider`, and `TrainerPortalScreen`.
4. **Supabase Contract & Security Hardening**:
   - Fixed `OrderRepository.createOrder` RPC parameter naming (`p_...`) and added server-side pricing/stock/coupon recomputation, `v_qty > 0` check, `idempotency_key`, `payments`, `record_sandbox_payment`, `get_quiz_questions`, `is_org_manager`, `notifications`, `email_outbox`, `course_lessons`, `course_trainers`, `training_sessions`, and Edge Functions (`signed-download`, `payment-webhook`, `send-email`).
5. **UI Overflow Bugs Caught by Authenticated Route Tests**:
   - Fixed `AppLogo` sidebar overflow in `lib/widgets/app_logo.dart` and `DropdownButtonFormField` overflow in `learner_dashboard_screen.dart`, `employees_screen.dart`, and `trainer_portal_screen.dart`.
