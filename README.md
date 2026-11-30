# MT Alchemy â€” Corporate Platform Prototype

Flutter UI prototype for the MT Alchemy corporate platform
(consultancy Â· training Â· organisational development Â· store Â· LMS Â· portals).

## Run

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome   # or: windows / android / edge
```

## What is included

- Public site: Home, About, Services, Upskilling (Learning Hub),
  Store, Insights, Contact â€” responsive (`mobile < 700 < tablet < 1080 < desktop`)
  with shared `AppShell` nav + footer.
- Commerce: product detail, cart, checkout (validated form + digital /
  physical shipping logic), confirmation, my orders, digital library.
- LMS: course detail, course player, quiz (pass mark 4/5 with answer
  review), certificate preview / issued state, learner dashboard.
- Portals: employer dashboard, employees, assign course, reports,
  admin portal â€” all wrapped in the role-based `PortalShell`.
- Auth: login / register with role routing
  (Individual â†’ `/dashboard`, Employer/Trainer â†’ `/employer`,
  Administrator â†’ `/admin`).

## State

`lib/state/app_state.dart` is a `ChangeNotifier` singleton holding the
prototype state (session, cart, enrolment/progress, orders, digital
library, employees). `main.dart` wraps `MaterialApp` in a
`ListenableBuilder` so every `notifyListeners()` rebuilds the UI, and
checkout is committed atomically via `AppState.checkout()`.


## Setup

The app talks to Supabase (Postgres + Auth + Storage + Realtime) when
configured. Without configuration it runs in an honest demo mode (no real
auth, payments or persistence).

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY \
  --dart-define=CONTACT_EMAIL=hello@yourdomain.com \
  --dart-define=APP_ENV=dev
```

- `SUPABASE_URL` / `SUPABASE_ANON_KEY` - required for real auth, catalog,
  enrolment, quiz, certificate, order and portal data. The anon key is
  safe for client use only when Row Level Security is enabled.
- `CONTACT_EMAIL` - recipient for Gmail contact/compose flows
  (`--dart-define=CONTACT_EMAIL=you@example.com`). Empty disables prefill.
- `APP_ENV` - `dev` (default) or `production`.

Database schema, RLS policies and RPCs live in `supabase/migrations/0001_init.sql`.
## Verify

- `flutter analyze` â€” no issues.
- `flutter test` â€” brand palette, portal-route wrapping and content
  completeness checks pass (`test/widget_test.dart`).
