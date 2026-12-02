# Alchemy360 — Testing & Verification

## Executed Commands & Observed Results (Latest Run)

- `flutter pub add video_player` → Resolved `video_player: 2.14.1` (`video_player_web`, `video_player_android`), exit code `0`.
- `flutter analyze` → **No issues found!** (ran in `5.9s` after final Dart edit).
- `flutter test` → **46/46 tests passed!** across 9 test files (`00:03 +46: All tests passed!`, ran after final Dart edit):
  - `test/all_routes_test.dart`: 26-route mobile layout sweep
  - `test/portal_routes_test.dart`: 12 authenticated LMS/Commerce/Employer/Trainer/Admin route builds (`1280x900`)
  - `test/backend_config_test.dart`: `AppConfig.validateValues`, `BackendStatus` distinction, `AppFailure.fromObject`
  - `test/auth_guards_test.dart`: RBAC `redirectForAccess` matrix, `UserProfile.homeRoute`, `StorageRepository.validateUpload`, `QuizRepository` grading
  - `test/gmail_links_test.dart`: Gmail `view=cm` compose URI (`to`, `su`, `body`), `mailto:` fallback encoding, `ContactLinks` `wa.me` digit normalization & prefilled text encoding
  - `test/features_integration_test.dart`: `CourseLessonRepository` preview & URL/Storage path resolution, `CourseVideoPlayer` unavailable/malformed/retry UI states, `AiAssistantRepository` input validation & history trimming, `AiAssistantNotifier` unavailable handling, `AiAssistantFab` responsive modal sheet & disclaimer
  - `test/staging_live_test.dart`: opt-in live staging test harness (disabled unless `RUN_LIVE_STAGING_TESTS=true`)
  - `test/smoke_test.dart`: desktop & mobile layout smoke tests for About & Services
  - `test/widget_test.dart`: brand palette, portal routes, reporting calculations
- `flutter build web --base-href "/MtAlchemy360/"` → **Built `build\web`** (`119.5s`, exit code `0`; Wasm dry run succeeded).
- `flutter build apk --release` → **Built `build\app\outputs\flutter-apk\app-release.apk` (58.7MB)** (`175.2s`, exit code `0`).
- Sample MP4 CORS/reachability check (`curl.exe -sI https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4`) → `HTTP/1.1 200 OK`, `Content-Type: video/mp4`, `Access-Control-Allow-Origin: *`.

## Not Yet Run (Requires Live Backend / Device / Approval)
- Live Supabase staging verification (`test/staging_live_test.dart` with `RUN_LIVE_STAGING_TESTS=true`), multi-role RLS isolation, live Storage signed-URL streaming from private `course-materials` bucket, live `ai-assistant` Edge Function responses with configured `AI_API_KEY`, and physical Android device / interactive browser playback smoke testing.
