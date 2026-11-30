# Alchemy360 — Technical Debt

1. **Legacy `AppState` Retention (`lib/state/app_state.dart`)**
   - All 26 UI routes are migrated off `AppState.instance` to Riverpod providers. `app_state.dart` remains only because `test/widget_test.dart` references legacy no-op assertions; remove both once those legacy tests are retired.
2. **Static Catalogue Fallback in Non-Production (`lib/data/brand_data.dart`)**
   - Non-production unconfigured runs use `Content` sample data for UI previewing; in production (`APP_ENV=production`), `AppConfig.allowDemoFallback` disables demo fallback.
3. **Public Screen Dynamic Content**
   - `insights_screen.dart` and `services_screen.dart` currently render static `Content.insights` / `Content.services` cards rather than querying `public.insights` dynamically.
4. **CI Flutter Version Drift**
   - GitHub Actions `subosito/flutter-action@v2` (`stable`, Flutter 3.50.1) flags `package:flutter/material.dart` as deprecated in favor of `package:material_ui/material_ui.dart` (40 info lints), whereas local Flutter is older (`3.47.x`). Align CI `flutter-version` or migrate imports once all dev machines upgrade.
5. **Live Backend & Payment Verification**
   - Real Supabase Auth, PostgreSQL RLS, Realtime channels, Storage signed URLs, and Billplz/webhook flows are implemented in code/SQL/Edge Functions and await live Supabase project credentials + approval to deploy and test end-to-end.
