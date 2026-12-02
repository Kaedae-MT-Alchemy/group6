# Alchemy360 — Architecture

## Layers

1. **Configuration & Core (`lib/config/`, `lib/core/`)**
   - `AppConfig`: validates `APP_ENV` (`development`, `testing`, `staging`, `production`), `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `PAYMENT_SANDBOX`, and `CONTACT_EMAIL`.
   - `Backend`: explicit lifecycle states (`initializing`, `configurationMissing`, `configurationInvalid`, `initializationError`, `configured`, `connected`, `unavailable`, `error`) plus `checkHealth()` and `retry()`.
   - `AppFailure` / `Result<T>`: maps `AuthException`, `PostgrestException`, `FunctionException`, `TimeoutException`, and socket errors cleanly.
   - `LocalCache`: `SharedPreferences`-backed non-authoritative read/cart cache.

2. **Contact & External Link Helpers (`lib/utils/`)**
   - `ContactLinks`: normalizes Malaysian/international phone numbers into digits-only format and opens `https://wa.me/<digits>` (with optional prefilled `text` and clipboard fallback), while preserving explicit Call (`tel:`) actions.
   - `GmailLinks`: opens Gmail compose (`https://mail.google.com/mail/?view=cm&to=...&su=...&body=...`) on web, attempts Gmail / external mail on mobile with encoded `mailto:` fallback, and preserves `tel:` dialing.

3. **Repositories (`lib/repositories/`)**
   - `AuthRepository`: Supabase Auth PKCE, `profiles` loading, sign-up/in/out, password reset/update, email confirmation resend.
   - `CatalogRepository`: `CourseRepository`, `ProductRepository`, `EnquiryRepository`.
   - `LearningRepository`: `QuizRepository` (strips `correct_index` via `get_quiz_questions` RPC), `ProgressRepository`, `CertificateRepository`, and `CourseLessonRepository` (ordered `course_lessons` loading + signed URL resolution for private `course-materials` Storage videos).
   - `OrderRepository`: `CartRepository`, `OrderRepository` (idempotent `create_order` RPC + `recordSandboxPayment`), `DigitalLibraryRepository` (`signed-download` Edge Function).
   - `AiAssistantRepository`: validates messages and calls the authenticated, rate-limited `ai-assistant` Edge Function.
   - `PortalRepository`, `TrainerRepository`, `AdminRepository`: organisation-scoped, trainer-scoped, and administrator-scoped operations.
   - `NotificationRepository`, `StorageRepository`: in-app notifications and validated Storage uploads/signed URLs.

4. **State & Realtime (`lib/state/`, `lib/services/`)**
   - Riverpod providers (`providers.dart`, `auth_controller.dart`, `cart_provider.dart`, `learning_providers.dart`, `portal_providers.dart`, `assistant_provider.dart`).
   - `RealtimeCoordinator` (`lib/services/realtime_service.dart`): opens user-scoped, org-scoped, and admin-scoped Supabase Realtime channels on sign-in and disposes on sign-out.
   - Legacy `AppState` is no longer referenced by any UI screen or shell.

5. **UI, Video Playback, AI Assistant & Routing (`lib/routes.dart`, `lib/screens/`, `lib/widgets/`)**
   - `createOnGenerateRoute` enforces RBAC guards (`public`, `learner`, `trainer`, `employer`, `admin`) via `redirectForAccess`.
   - `CourseVideoPlayer` (`lib/widgets/course_video_player.dart`): cross-platform (`video_player`, Android + Web) playback with seek, speed, mute, fullscreen, signed-URL retry, resume seeding, and `>= 85%` completion tracking.
   - `AiAssistantFab` & responsive `showAiAssistantSheet` (`lib/widgets/ai_assistant_sheet.dart`) mounted on `AppShell` and `PortalShell`.
   - `BackendStatusBanner` mounted in `AppShell` and `PortalShell`.
