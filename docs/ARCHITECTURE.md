# Alchemy360 — Architecture

## Layers

1. **Configuration & Core (`lib/config/`, `lib/core/`)**
   - `AppConfig`: validates `APP_ENV` (`development`, `testing`, `staging`, `production`), `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `PAYMENT_SANDBOX`, and `CONTACT_EMAIL`.
   - `Backend`: explicit lifecycle states (`initializing`, `configurationMissing`, `configurationInvalid`, `initializationError`, `configured`, `connected`, `unavailable`, `error`) plus `checkHealth()` and `retry()`.
   - `AppFailure` / `Result<T>`: maps `AuthException`, `PostgrestException`, `TimeoutException`, and socket errors cleanly.
   - `LocalCache`: `SharedPreferences`-backed non-authoritative read/cart cache.

2. **Repositories (`lib/repositories/`)**
   - `AuthRepository`: Supabase Auth PKCE, `profiles` loading, sign-up/in/out, password reset/update, email confirmation resend.
   - `CatalogRepository`: `CourseRepository`, `ProductRepository`, `EnquiryRepository`.
   - `LearningRepository`: `QuizRepository` (strips `correct_index` via `get_quiz_questions` RPC), `ProgressRepository`, `CertificateRepository`.
   - `OrderRepository`: `CartRepository`, `OrderRepository` (idempotent `create_order` RPC + `recordSandboxPayment`), `DigitalLibraryRepository` (`signed-download` Edge Function).
   - `PortalRepository`, `TrainerRepository`, `AdminRepository`: organisation-scoped, trainer-scoped, and administrator-scoped operations.
   - `NotificationRepository`, `StorageRepository`: in-app notifications and validated Storage uploads/signed URLs.

3. **State & Realtime (`lib/state/`, `lib/services/`)**
   - Riverpod providers (`providers.dart`, `auth_controller.dart`, `cart_provider.dart`, `learning_providers.dart`, `portal_providers.dart`).
   - `RealtimeCoordinator` (`lib/services/realtime_service.dart`): opens user-scoped, org-scoped, and admin-scoped Supabase Realtime channels on sign-in and disposes on sign-out.
   - Legacy `AppState` is no longer referenced by any UI screen or shell.

4. **UI & Routing (`lib/routes.dart`, `lib/screens/`, `lib/widgets/`)**
   - `createOnGenerateRoute` enforces RBAC guards (`public`, `learner`, `trainer`, `employer`, `admin`) via `redirectForAccess`.
   - 26 routed screens across Public, Auth, Commerce, LMS, Employer, Trainer, and Admin portals.
   - `BackendStatusBanner` is mounted in `AppShell` and `PortalShell`.
