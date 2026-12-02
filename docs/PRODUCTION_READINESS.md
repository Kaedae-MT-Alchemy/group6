# Alchemy360 — Production Readiness Report

**Overall Status**: **NOT READY FOR LIVE PRODUCTION** — application features, WhatsApp/Gmail links, video player (`video_player`), AI chatbot client & Edge Function, static analysis (0 issues), 46/46 unit/widget tests, Flutter Web bundle, and Android release APK are verified locally; **live backend deployment, Storage video uploads, AI provider secrets, and end-to-end staging tests remain pending credentials and explicit human approval**.

## Feature Classification

### IMPLEMENTED AND VERIFIED (Local Static Analysis, 46 Unit/Widget Tests, Web Build, Android Release APK)
- Environment validation & separation (`lib/config/app_config.dart`, `config/*.example.json`, `.env.example`)
- Backend lifecycle & health status (`BackendStatus`, `Backend.checkHealth()`, `Backend.retry()`, `BackendStatusBanner`)
- RBAC route guards & role routing (`lib/routes.dart`, `UserProfile.homeRoute`)
- Full Riverpod migration across all 26 routed screens
- WhatsApp (`wa.me`) & Gmail (`mail.google.com/mail/?view=cm`) helpers + clickable actions on Footer, Contact, and Certificate screens
- Cross-platform `CourseVideoPlayer` widget (`video_player` 2.14.1) with play/pause/seek/speed/mute/fullscreen, retry/unavailable states, and 85% completion tracking
- AI Assistant client (`AiAssistantRepository`, `AiAssistantNotifier`, `AiAssistantFab` / `showAiAssistantSheet`) with input bounds, history trimming, auth checks, and explicit AI disclaimer
- Fixed `DigitalLibraryScreen` signed-URL download invocation and clean catalogue/portal copy

### IMPLEMENTED BUT NOT LIVE-VERIFIED
- Supabase SQL schema, RPCs, triggers, indexes, Realtime publication, and Storage RLS (`0001_init.sql`, `0002_hardening_and_features.sql` including `course_materials_enrolled_read`)
- Private Storage signed video streaming (`CourseLessonRepository.resolveVideoUrl` against `course-materials` bucket) and physical/live browser MP4 playback
- Supabase Edge Function `ai-assistant` with live `AI_API_KEY` (`openai` / `gemini` / `anthropic`), JWT verification, and sliding-window rate limiting
- Supabase Auth, Realtime subscriptions, LMS persistence, Commerce (`create_order`, `record_sandbox_payment`, `signed-download`, `payment-webhook`, `send-email`), and Employer/Trainer/Admin portals

### PENDING EXTERNAL SECRETS & EXPLICIT APPROVAL
- Staging/production `SUPABASE_URL` & publishable `SUPABASE_ANON_KEY`
- Approval to apply `0001_init.sql` & `0002_hardening_and_features.sql` to remote Supabase
- Approval to deploy Edge Functions (`signed-download`, `payment-webhook`, `send-email`, `ai-assistant`) and configure secrets (`AI_API_KEY`, `PAYMENT_WEBHOOK_SECRET`, `RESEND_API_KEY`, etc.)
- Approval to push to `origin/main` (triggers GitHub Pages deployment) and upload protected course video assets into `course-materials`
