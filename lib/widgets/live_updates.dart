import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/realtime_service.dart';
import '../theme/app_theme.dart';

/// Compact connection indicator for the live-updates layer.
///
/// Hidden entirely when realtime is disabled (signed out / no backend),
/// so public pages stay clean.
class LiveStatusChip extends ConsumerWidget {
  final bool compact;

  const LiveStatusChip({super.key, this.compact = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(realtimeStatusProvider);
    if (status == RealtimeConnection.disabled) return const SizedBox.shrink();

    final (Color color, String label) = switch (status) {
      RealtimeConnection.live => (AppColors.success, 'Live'),
      RealtimeConnection.connecting => (AppColors.warning, 'Connecting'),
      RealtimeConnection.reconnecting => (AppColors.warning, 'Reconnecting'),
      RealtimeConnection.offline => (AppColors.muted, 'Offline'),
      RealtimeConnection.disabled => (AppColors.muted, 'Offline'),
    };

    return Tooltip(
      message: 'Real-time updates: $label',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: .4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: .55),
                    blurRadius: 5,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bell with unread badge that opens the notification centre.
class NotificationBellButton extends ConsumerWidget {
  final Color? iconColor;

  const NotificationBellButton({super.key, this.iconColor});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread =
        ref.watch(notificationsProvider.select((n) => n.unreadCount));
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => const NotificationCenterDialog(),
      ),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.notifications_outlined, size: 22, color: iconColor),
          if (unread > 0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.purple,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '$unread',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shared notification list with read-state actions.
class NotificationCenterDialog extends ConsumerWidget {
  const NotificationCenterDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(notificationsProvider);
    final unread = notes.unreadCount;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const Text('Notifications'),
          const Spacer(),
          if (unread > 0)
            TextButton(
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markAllRead(),
              child: const Text('Mark all read'),
            ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: notes.items.isEmpty
            ? const Text(
                'No notifications yet.',
                style: TextStyle(color: AppColors.muted),
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final n in notes.items)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          n.isRead
                              ? Icons.notifications_none_rounded
                              : Icons.notifications_active_rounded,
                          color: n.isRead ? AppColors.muted : AppColors.purple,
                        ),
                        title: Text(
                          n.title,
                          style: TextStyle(
                            fontWeight: n.isRead
                                ? FontWeight.w500
                                : FontWeight.w800,
                          ),
                        ),
                        subtitle: n.body.isEmpty ? null : Text(n.body),
                        onTap: () async {
                          final navigator = Navigator.of(context);
                          await ref
                              .read(notificationsProvider.notifier)
                              .markRead(n.id);
                          navigator.pop();
                          final route = n.actionRoute;
                          if (route != null && route.startsWith('/')) {
                            navigator.pushNamed(route);
                          }
                        },
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// Surfaces newly arrived realtime notifications as a snackbar.
///
/// Priming pass absorbs the existing backlog so sign-in does not spam.
class RealtimeNotificationListener extends ConsumerStatefulWidget {
  final Widget child;

  const RealtimeNotificationListener({super.key, required this.child});

  @override
  ConsumerState<RealtimeNotificationListener> createState() =>
      _RealtimeNotificationListenerState();
}

class _RealtimeNotificationListenerState
    extends ConsumerState<RealtimeNotificationListener> {
  final Set<String> _seen = {};
  bool _primed = false;

  @override
  Widget build(BuildContext context) {
    ref.listen<NotificationsState>(notificationsProvider, (previous, next) {
      final ids = {for (final n in next.items) n.id};
      if (!_primed) {
        _seen.addAll(ids);
        _primed = true;
        return;
      }
      final fresh = next.items
          .where((n) => !n.isRead && !_seen.contains(n.id))
          .toList();
      _seen.addAll(ids);
      if (fresh.isEmpty || !mounted) return;

      final latest = fresh.first;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            fresh.length > 1 ? '${fresh.length} new updates' : latest.title,
          ),
          action: latest.actionRoute != null &&
                  latest.actionRoute!.startsWith('/')
              ? SnackBarAction(
                  label: 'View',
                  onPressed: () =>
                      Navigator.pushNamed(context, latest.actionRoute!),
                )
              : null,
        ),
      );
    });
    return widget.child;
  }
}
