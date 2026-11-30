import '../core/backend.dart';
import '../core/result.dart';

class AppNotification {
  final String id;
  final String title;
  final String body;
  final String category;
  final String? actionRoute;
  final bool isRead;
  final String createdAt;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    this.actionRoute,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: '${json['id']}',
        title: '${json['title'] ?? ''}',
        body: '${json['body'] ?? ''}',
        category: '${json['category'] ?? 'general'}',
        actionRoute: json['action_route']?.toString(),
        isRead: json['is_read'] == true,
        createdAt: '${json['created_at'] ?? ''}',
      );
}

class NotificationRepository {
  Future<Result<List<AppNotification>>> listRecent() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final uid = Backend.client.auth.currentUser?.id;
    if (uid == null) return const Failure(AppFailure.unauthorized());
    try {
      final rows = await Backend.client
          .from('notifications')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(30);
      return Success([
        for (final r in rows) AppNotification.fromJson(r),
      ]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load notifications.'));
    }
  }

  Future<Result<void>> markRead(String notificationId) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final uid = Backend.client.auth.currentUser?.id;
    if (uid == null) return const Failure(AppFailure.unauthorized());
    try {
      await Backend.client
          .from('notifications')
          .update({'is_read': true})
          .eq('id', notificationId)
          .eq('user_id', uid);
      return const Success(null);
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e));
    }
  }

  Future<Result<void>> markAllRead() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final uid = Backend.client.auth.currentUser?.id;
    if (uid == null) return const Failure(AppFailure.unauthorized());
    try {
      await Backend.client
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', uid)
          .eq('is_read', false);
      return const Success(null);
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e));
    }
  }
}
