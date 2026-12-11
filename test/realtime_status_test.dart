import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mt_alchemy/repositories/notification_repository.dart';
import 'package:mt_alchemy/services/realtime_service.dart';
import 'package:mt_alchemy/widgets/live_updates.dart';

class _FakeRealtimeStatus extends RealtimeStatusNotifier {
  _FakeRealtimeStatus(this.initial);
  final RealtimeConnection initial;

  @override
  RealtimeConnection build() => initial;
}

class _FakeNotifications extends NotificationsNotifier {
  _FakeNotifications(this.initial);
  final NotificationsState initial;

  @override
  NotificationsState build() => initial;
}

AppNotification _note(String id, {bool read = false}) => AppNotification(
      id: id,
      title: 'Update $id',
      body: 'Body $id',
      category: 'general',
      isRead: read,
      createdAt: '2026-12-12T00:00:00Z',
    );

void main() {
  group('aggregateRealtimeStatus', () {
    test('no channels means realtime is disabled', () {
      expect(aggregateRealtimeStatus(const []), RealtimeConnection.disabled);
    });

    test('a single live channel marks the app live', () {
      expect(
        aggregateRealtimeStatus(
            const [RealtimeConnection.offline, RealtimeConnection.live]),
        RealtimeConnection.live,
      );
    });

    test('connecting is surfaced before reconnecting and offline', () {
      expect(
        aggregateRealtimeStatus(const [
          RealtimeConnection.offline,
          RealtimeConnection.reconnecting,
          RealtimeConnection.connecting,
        ]),
        RealtimeConnection.connecting,
      );
    });

    test('all closed channels report offline', () {
      expect(
        aggregateRealtimeStatus(
            const [RealtimeConnection.offline, RealtimeConnection.offline]),
        RealtimeConnection.offline,
      );
    });
  });

  test('status notifier aggregates per-channel reports and clears', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(realtimeStatusProvider.notifier);

    expect(container.read(realtimeStatusProvider), RealtimeConnection.disabled);

    notifier.report('user-1', RealtimeConnection.live);
    expect(container.read(realtimeStatusProvider), RealtimeConnection.live);

    notifier.report('org-1', RealtimeConnection.reconnecting);
    expect(container.read(realtimeStatusProvider), RealtimeConnection.live);

    notifier.report('user-1', RealtimeConnection.offline);
    expect(
        container.read(realtimeStatusProvider), RealtimeConnection.reconnecting);

    notifier.clear();
    expect(container.read(realtimeStatusProvider), RealtimeConnection.disabled);
  });

  testWidgets('LiveStatusChip hides when disabled and labels each state',
      (tester) async {
    Future<void> pump(RealtimeConnection status) async {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(status),
          overrides: [
            realtimeStatusProvider.overrideWith(() => _FakeRealtimeStatus(status)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: LiveStatusChip()),
          ),
        ),
      );
      await tester.pump();
    }

    await pump(RealtimeConnection.disabled);
    expect(find.text('Live'), findsNothing);

    await pump(RealtimeConnection.live);
    expect(find.text('Live'), findsOneWidget);

    await pump(RealtimeConnection.reconnecting);
    expect(find.text('Reconnecting'), findsOneWidget);

    await pump(RealtimeConnection.offline);
    expect(find.text('Offline'), findsOneWidget);
  });

  testWidgets('NotificationBellButton shows unread badge and opens the centre',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsProvider.overrideWith(
            () => _FakeNotifications(
              NotificationsState(
                items: [_note('1'), _note('2'), _note('3', read: true)],
                loaded: true,
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: NotificationBellButton()),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Update 1'), findsOneWidget);
  });
}
