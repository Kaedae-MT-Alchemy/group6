# MT Alchemy — Alchemy360

Corporate people-development, training, upskilling, LMS, commerce, and coaching platform built with **Flutter**, **Riverpod**, **Supabase** (PostgreSQL + Auth + RLS + Storage + Realtime), and **Supabase Edge Functions**.

- **GitHub Repository**: https://github.com/Muraripothuru/MtAlchemy360
- **Published Web App (GitHub Pages)**: https://muraripothuru.github.io/MtAlchemy360/

---

## Core Features

- **Public Website**: Home, About, Services, Learning Hub (`/upskilling`), Store (`/store`), Insights (`/insights`), and Contact (`/contact`) with responsive `AppShell` navigation and footer.
- **Contact Integrations**: Clickable WhatsApp links (`https://wa.me/<digits>` + separate Call `tel:` actions) and Gmail compose (`https://mail.google.com/mail/?view=cm&to=...`) with encoded `mailto:` and clipboard fallbacks.
- **LMS & Course Video Player**: Cross-platform `CourseVideoPlayer` (`video_player`, Web + Android), signed private `course-materials` URLs for enrolled learners/trainers, resume tracking, server-enforced `>= 85%` video watch completion rules, server-graded 5-question quizzes, and verifiable certificates (`/certificate`).
- **Role-Based Portals (`PortalShell`)**: Separate RBAC-guarded areas for **Learner** (`/dashboard`), **Employer** (`/employer`, `/employer/employees`, `/employer/assign`, `/employer/reports`), **Trainer** (`/trainer`), and **Administrator** (`/admin`).
- **E-Commerce & Payments**: Cart, coupon validation, server-authoritative order creation (`create_order`), hosted Billplz Malaysia checkout Edge Function (`create-payment-checkout`), HMAC-verified webhooks (`payment-webhook`), sandbox testing controls (non-production only), and signed `DigitalLibraryScreen` downloads (`signed-download`).
- **AI Assistant**: Authenticated, persistently rate-limited server-side assistant (`ai-assistant` Edge Function supporting OpenAI, Gemini, or Anthropic via server secrets) accessible via responsive `AiAssistantFab`.

---

## Architecture & Tech Stack

- **Frontend**: Flutter Web & Android, Riverpod (`lib/state/`), Repository pattern (`lib/repositories/`), typed `Result<T>` / `AppFailure` error handling (`lib/core/`), explicit backend lifecycle (`BackendStatus` / `BackendStatusBanner`).
- **Backend (`supabase/`)**:
  - Migrations `0001_init.sql` → `0005_rpc_privilege_hardening.sql` (Postgres tables, triggers, FKs, indexes, RLS, `SECURITY DEFINER` RPCs with `PUBLIC`/`anon` privileges revoked from sensitive functions, atomic webhook & AI quota tables).
  - Edge Functions: `signed-download`, `create-payment-checkout`, `payment-webhook`, `send-email`, `ai-assistant`.

---

## Local Setup & Environment Configuration

Copy a template from `config/*.example.json` into a git-ignored `config/*.json` file (`dev.json`, `staging.json`, or `prod.json` — never commit real keys):

```bash
flutter pub get
flutter run -d chrome --dart-define-from-file=config/dev.json
```

### Build & Verify

```bash
flutter analyze
flutter test
flutter build web --release --base-href "/MtAlchemy360/"
flutter build apk --release
```

Latest verified local baseline: **51/51** tests passing (`flutter test`), **0** analyzer issues (`flutter analyze`), Web release bundle built cleanly (`build/web`), and Android `.apk` / `.aab` release tooling configured (`android/key.properties.example`).

---

## Deployment & Remaining Backend Requirements

- **Web Hosting**: Pushing to `main` runs `.github/workflows/deploy.yml` and deploys `build/web` to GitHub Pages (`https://muraripothuru.github.io/MtAlchemy360/`).
- **Staging & Live Supabase Backend**: Detailed steps live in [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md), [docs/ENVIRONMENT_SETUP.md](docs/ENVIRONMENT_SETUP.md), and [docs/PRODUCTION_OPERATIONS.md](docs/PRODUCTION_OPERATIONS.md). Live staging DB migration (`0001`–`0005`), Edge Function secret provisioning (`SUPABASE_SERVICE_ROLE_KEY`, `AI_API_KEY`, `BILLPLZ_*`, `RESEND_API_KEY`), private Storage media upload, and live Billplz/Resend end-to-end validation remain pending external credentials and approval.
