# Alchemy360 — Technical Debt

1. **Legacy `AppState` Retention (`lib/state/app_state.dart`)**
   - All 26 UI routes are migrated off `AppState.instance` to Riverpod providers. `app_state.dart` remains only because `test/widget_test.dart` references legacy no-op assertions; remove both once those legacy tests are retired.
2. **Static Catalogue Fallback in Non-Production (`lib/data/brand_data.dart`)**
   - Non-production unconfigured runs use `Content` sample data (and `CourseLessonRepository.sampleAccessibleVideoUrl` for Lesson 1 preview) when offline; in production (`APP_ENV=production`), `AppConfig.allowDemoFallback` disables demo fallback.
3. **Public Screen Dynamic Content**
   - `insights_screen.dart` and `services_screen.dart` currently render static `Content.insights` / `Content.services` cards rather than querying `public.insights` dynamically.
4. **CI Flutter Version Drift**
   - GitHub Actions `subosito/flutter-action@v2` (`stable`, Flutter 3.50.1) flags `package:flutter/material.dart` lint drift on newer SDKs; keep local and CI SDK pins aligned when upgrading.
5. **Live Backend, Video Streaming & AI Deployment Verification**
   - Real Supabase Auth, PostgreSQL RLS, private Storage signed video streaming (`course-materials`), `ai-assistant` Edge Function responses, Realtime channels, Storage signed downloads, and Billplz/webhook flows are implemented in code/SQL/Edge Functions and await live Supabase project credentials + Edge Function secrets + explicit deployment approval to test end-to-end.
