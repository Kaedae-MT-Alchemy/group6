import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend.dart';
import '../repositories/auth_repository.dart';
import '../repositories/notification_repository.dart';
import '../state/learning_providers.dart';
import '../state/portal_providers.dart';
import '../state/providers.dart';

final notificationRepositoryProvider =
    Provider<NotificationRepository>((ref) => NotificationRepository());

class NotificationsState {
  final List<AppNotification> items;
  final bool loaded;

  const NotificationsState({this.items = const [], this.loaded = false});

  int get unreadCount => items.where((n) => !n.isRead).length;
}

class NotificationsNotifier extends Notifier<NotificationsState> {
  @override
  NotificationsState build() {
    ref.watch(currentUserProvider);
    Future.microtask(refresh);
    return const NotificationsState();
  }

  Future<void> refresh() async {
    if (!ref.read(backendConfiguredProvider)) {
      state = const NotificationsState(loaded: true);
      return;
    }
    final res = await ref.read(notificationRepositoryProvider).listRecent();
    state = NotificationsState(
      items: res.dataOrNull ?? const [],
      loaded: true,
    );
  }

  Future<void> markRead(String id) async {
    await ref.read(notificationRepositoryProvider).markRead(id);
    await refresh();
  }

  Future<void> markAllRead() async {
    await ref.read(notificationRepositoryProvider).markAllRead();
    await refresh();
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsNotifier, NotificationsState>(
        NotificationsNotifier.new);

/// Scoped Supabase Realtime subscriptions tied to the signed-in profile lifecycle.
class RealtimeCoordinator {
  RealtimeCoordinator(this._ref);

  final Ref _ref;
  final List<RealtimeChannel> _channels = [];
  String? _boundUserId;

  void sync(UserProfile? profile) {
    if (!Backend.isConfigured || profile == null) {
      dispose();
      return;
    }
    if (_boundUserId == profile.id && _channels.isNotEmpty) return;

    dispose();
    _boundUserId = profile.id;
    final client = Backend.client;

    // 1. Learner's own enrollments, orders, and notifications.
    final userChannel = client
        .channel('user-updates-${profile.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'enrollments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: profile.id,
          ),
          callback: (_) => _ref.read(enrolmentProvider.notifier).refresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: profile.id,
          ),
          callback: (_) {
            _ref.read(ordersProvider.notifier).refresh();
            _ref.read(libraryProvider.notifier).refresh();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: profile.id,
          ),
          callback: (_) => _ref.read(notificationsProvider.notifier).refresh(),
        )
        .subscribe();
    _channels.add(userChannel);

    // 2. Employer/trainer organisation-scoped roster & assignments.
    if (profile.isEmployer &&
        profile.organizationId != null &&
        profile.organizationId!.isNotEmpty) {
      final orgId = profile.organizationId!;
      final orgChannel = client
          .channel('org-updates-$orgId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'employees',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'organization_id',
              value: orgId,
            ),
            callback: (_) =>
                _ref.read(employerPortalProvider.notifier).refresh(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'course_assignments',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'organization_id',
              value: orgId,
            ),
            callback: (_) =>
                _ref.read(employerPortalProvider.notifier).refresh(),
          )
          .subscribe();
      _channels.add(orgChannel);
    }

    // 3. Admin operational feed.
    if (profile.isAdmin) {
      final adminChannel = client
          .channel('admin-updates-${profile.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'orders',
            callback: (_) => _ref.read(adminPortalProvider.notifier).refresh(),
          )
          .subscribe();
      _channels.add(adminChannel);
    }
  }

  void dispose() {
    if (_channels.isEmpty) {
      _boundUserId = null;
      return;
    }
    for (final ch in _channels) {
      if (Backend.isConfigured) {
        Backend.client.removeChannel(ch);
      }
    }
    _channels.clear();
    _boundUserId = null;
  }
}

final realtimeCoordinatorProvider = Provider<RealtimeCoordinator>((ref) {
  final coordinator = RealtimeCoordinator(ref);
  ref.listen<AsyncValue<UserProfile?>>(
    userProfileProvider,
    (_, next) => coordinator.sync(next.valueOrNull),
    fireImmediately: true,
  );
  ref.onDispose(coordinator.dispose);
  return coordinator;
});
