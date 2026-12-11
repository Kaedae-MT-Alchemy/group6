# Alchemy360 - Development Report (Real-Time Layer)

Date: 2026-12-12

## 1. Codebase Analysis

Alchemy360 is a Flutter (Web + Android) corporate learning/commerce platform with a Supabase backend.

- **Frontend**: 60 Dart files under `lib/` - public marketing site (`AppShell`), learner LMS, commerce, and role-based portals (`PortalShell` for learner/employer/trainer/admin).
- **State**: Riverpod notifiers/providers (`lib/state/`), repository pattern (`lib/repositories/`), typed `Result<T>`/`AppFailure` (`lib/core/`).
- **Routing**: single `onGenerateRoute` table in `lib/routes.dart` with a pure RBAC guard (`accessFor` / `redirectForAccess`).
- **Backend**: 5 SQL migrations, staging seed, and 5 Edge Functions under `supabase/`.
- **Baseline health**: `flutter analyze` clean, `flutter test` 51/51 passing, and existing Supabase Realtime subscriptions in `lib/services/realtime_service.dart`.

### Gap identified

Realtime was wired for data (enrollments, orders, notifications, org roster, admin feed) but had **no user-facing real-time UX**:

1. No connection/health indicator - users could not tell if live updates were working.
2. No notification centre on the public shell - the bell existed only inside portals.
3. No in-app signal when a new notification arrived on an open screen.

## 2. What Was Built

### 2.1 Realtime connection tracking (`lib/services/realtime_service.dart`)

- `RealtimeConnection` enum: `disabled`, `connecting`, `live`, `reconnecting`, `offline`.
- Pure `aggregateRealtimeStatus(...)` collapses per-channel state (any live channel wins; otherwise connecting > reconnecting > offline).
- `RealtimeStatusNotifier` + `realtimeStatusProvider` expose aggregate state to the UI.
- `RealtimeCoordinator` now reports `connecting` before subscribe and maps Supabase `RealtimeSubscribeStatus` (`subscribed`, `channelError`, `timedOut`, `closed`) into the enum, clearing state on rebind/sign-out.

### 2.2 Shared live-updates widgets (`lib/widgets/live_updates.dart`)

- `LiveStatusChip` - compact dot + label ("Live", "Connecting", "Reconnecting", "Offline"); hidden when realtime is disabled so public pages stay clean.
- `NotificationBellButton` - unread badge; opens the notification centre.
- `NotificationCenterDialog` - shared read/unread list, mark-all-read, deep links to `action_route`.
- `RealtimeNotificationListener` - listens to the notifications provider and raises a snackbar for genuinely new unread items. A priming pass absorbs the backlog so sign-in does not spam. No timers or repeating animations, so tests stay deterministic.

### 2.3 Integration

- `AppShell` (public chrome): live chip + bell in the desktop top bar, live chip + bell in the mobile drawer, and the toast listener wrapping the body.
- `PortalShell`: replaced the private `_NotificationBell` with the shared widget, added the live chip on desktop, and wrapped portal content in the toast listener.
- Removed ~105 lines of duplicated notification UI from `portal_shell.dart`.

## 3. Verification

| Check | Result |
|---|---|
| `flutter analyze` | 0 issues |
| `flutter test` | 58/58 passing (51 existing + 7 new) |
| New tests (`test/realtime_status_test.dart`) | Aggregation rules, notifier report/clear, chip states, bell badge + dialog |

## 4. Notes / Follow-ups

- Live behaviour (actual `subscribed` events, toast on a real INSERT) requires a signed-in session against a migrated Supabase project; unit/widget coverage validates the state machine and UI deterministically.
- Next real-time candidates: presence ("who is online") for portals, live order-status timeline, and collaborative annotations on course lessons.
- Existing technical debt remains tracked in `docs/TECHNICAL_DEBT.md`.
