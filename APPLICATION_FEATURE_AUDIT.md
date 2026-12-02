# Alchemy360 - Application Feature Audit

## 1. Audit Scope and Method

- App: MT Alchemy / Alchemy360 (Flutter web + Riverpod + Supabase).
- Source root: `lib/`
- Backend: Supabase project `https://jcyyjdypdnejmqtlvqkt.supabase.co` (`jcyyjdypdnejmqtlvqkt`).
- Method: static inspection of screens, routes, providers, repositories, models, widgets, services; cross-checked with migrations and Edge Functions; live deployment checks where possible.

Status legend:
- PASS - implemented and positively verified against the real backend.
- PARTIAL - implemented but incomplete or only partially verified.
- FAIL - implemented and attempted, but failed or non-functional.
- BLOCKED - cannot be verified due to missing credentials/infrastructure.
- NOT_TESTED - inspected but no actual backend test executed.
- NOT_IMPLEMENTED - control/feature does not exist yet.

## 2. Route and Access Map (from `lib/routes.dart`)

| Route | AccessRole | Screen | Notes |
|---|---|---|---|
| `/` | public | HomeScreen | Marketing homepage |
| `/about` | public | AboutScreen | |
| `/services` | public | ServicesScreen | |
| `/upskilling` | public | LearningHubScreen | |
| `/course` | learner | CourseDetailScreen | arg: course |
| `/register` | public | RegisterScreen | |
| `/login` | public | LoginScreen | |
| `/dashboard` | learner | LearnerDashboardScreen | |
| `/player` | learner | CoursePlayerScreen | arg: none |
| `/quiz` | learner | QuizScreen | |
| `/certificate` | learner | CertificateScreen | |
| `/store` | public | StoreScreen | |
| `/product` | public | ProductDetailScreen | arg: product |
| `/cart` | public | CartScreen | warning mapped as public |
| `/checkout` | public | CheckoutScreen | warning mapped as public |
| `/confirmation` | public | ConfirmationScreen | |
| `/orders` | learner | MyOrdersScreen | |
| `/digital-library` | learner | DigitalLibraryScreen | |
| `/insights` | public | InsightsScreen | |
| `/contact` | public | ContactScreen | |
| `/employer` | employer | EmployerDashboardScreen | |
| `/employer/employees` | employer | EmployeesScreen | |
| `/employer/assign` | employer | AssignCourseScreen | |
| `/employer/reports` | employer | ReportsScreen | |
| `/trainer` | trainer | TrainerPortalScreen | |
| `/admin` | admin | AdminPortalScreen | |

Guard implementation: `accessFor`, `redirectForAccess`, `createOnGenerateRoute`, `onGenerateRoute`, `_AccessDeniedPage` in `lib/routes.dart`.

## 3. Screen and Control Inventory

### 3.1 Public website (`AppShell`)
- **HomeScreen** `/`: marketing content, CTAs. Backend: static/brand data.

### 3.2 Auth (`AppShell`)
- **LoginScreen** `/login`: GoTrue email/password, `next` redirect, session persistence, error handling.
- **RegisterScreen** `/register`: account creation, role selection, email verification.

### 3.3 Learner LMS (`AppShell`, learner-gated)
- **LearnerDashboardScreen** `/dashboard`, **CourseDetailScreen** `/course`, **CoursePlayerScreen** `/player`, **QuizScreen** `/quiz`, **CertificateScreen** `/certificate`.

### 3.4 Commerce (`AppShell`)
- **StoreScreen** `/store`, **ProductDetailScreen** `/product`, **CartScreen** `/cart`, **CheckoutScreen** `/checkout`, **ConfirmationScreen** `/confirmation`, **MyOrdersScreen** `/orders`.

### 3.5 Portals (`PortalShell`)
- **EmployerDashboardScreen** `/employer`, **EmployeesScreen** `/employer/employees`, **AssignCourseScreen** `/employer/assign`, **ReportsScreen** `/employer/reports`.
- **TrainerPortalScreen** `/trainer`.
- **AdminPortalScreen** `/admin`.

### 3.6 Widgets / services / state
- `widgets/app_shell.dart`, `widgets/portal_shell.dart`, `widgets/ai_assistant_sheet.dart`, `widgets/course_video_player.dart`, `widgets/cards.dart`, `widgets/common.dart`, `widgets/app_logo.dart`.
- `services/realtime_service.dart`, repositories (auth, catalog, learning, order, portal, notification, ai, storage), state providers.

## 4. Feature Matrix (Feature | Screen | Backend | Persistence | Security | Test result)

| Feature | Screen | Backend | Persistence | Security | Test result |
|---|---|---|---|---|---|
| Marketing pages & navigation | public screens | static/Supabase catalog | static | public | NOT_TESTED |
| Register / Login / Logout | auth screens | GoTrue / profiles | users + profiles | RLS + PKCE | NOT_TESTED (auth URL/DB pending) |
| Learner dashboard | `/dashboard` | profiles/enrollments | Postgres | RLS learner own data | NOT_TESTED |
| Course detail / enroll / player | `/course`, `/player` | catalog/enrollments/courses | Postgres + Storage signed URLs | RLS + trainer assignment | NOT_TESTED |
| Quiz | `/quiz` | RPC `submit_quiz_attempt`, `get_quiz_questions` | Postgres | RPC + rate limit | NOT_TESTED |
| Certificate | `/certificate` | RPC `issue_certificate` | Postgres | RPC | NOT_TESTED |
| Store / cart / checkout / orders | commerce screens | Edge Functions `create-payment-checkout`, `payment-webhook` | Postgres | HMAC webhook + RLS | NOT_TESTED |
| AI assistant | `widgets/ai_assistant_sheet.dart` | Edge `ai-assistant` | Postgres quota | server-only key, guardrails | NOT_TESTED |
| Notifications | notification repo | Postgres + realtime | Postgres | RLS | NOT_TESTED |
| Employer portal | `/employer*` | portal RPCs/policies | Postgres | org isolation | NOT_TESTED |
| Trainer portal | `/trainer` | assignment policies | Postgres | trainer assignment | NOT_TESTED |
| Admin portal | `/admin` | admin RPCs | Postgres | admin RPC | NOT_TESTED |

## 5. Access-Control Observations

- `accessFor` + `redirectForAccess` implement role gates; `_AccessDeniedPage` renders restricted UI with login CTA.
- Cross-role learner access is intentionally allowed in `redirectForAccess` (learner route accepts employer/trainer/administrator) - verify product intent and negative tests.
- Cart/checkout/confirmation are currently classified as `AccessRole.public` in `accessFor` - review whether authentication should be required.

## 6. Current Production Status Summary

- Production build/deploy: PASS (live).
- Supabase auth: PASS reachable; DB schema: NOT APPLIED.
- Feature runtime E2E: NOT_TESTED.
- Client secret scan: PASS.

## 7. Next Steps

1. Phase 0 deliverable complete.
2. Phase 1: obtain backup -> apply migrations.
3. Proceed phase-by-phase per master brief.

## 8. Known Incomplete / Demo / Placeholder Features

- **Live backend dependent features**: BLOCKED — learner LMS (dashboard, enrollment, player, quiz, certificate), commerce/checkout/payments, AI assistant, notifications, reporting, portals. Reason: production migrations `0001`-`0005` not applied (remote schema empty); backup blocked; no real-backend E2E yet.
- **Demo / prototype data**: storefront sample ratings (`lib/data/models.dart`), reporting source lists sample/demo data (`lib/data/reporting.dart`), local demo presentation state (`lib/state/app_state.dart`).
- **Demo checkout**: disabled; real checkout via `cartProvider` (`lib/state/app_state.dart`).
- **Backend unconfigured fallback**: catalog repository serves sample data when backend is not configured (`lib/repositories/catalog_repository.dart`).

## 9. Verified Wiring Notes

- `localCacheProvider` throws `UnimplementedError` by default but is overridden in `main()` via `LocalCache.open()` — wiring OK.
- Auth gate, backend status banner, portal repository scoping present.

## 10. Phase 0 Conclusion

- Audit deliverable created at repo root: `APPLICATION_FEATURE_AUDIT.md`.
- Phase 0 deliverable status: PARTIAL at feature level for backend-dependent features (blocked), complete for routing/access structure.