import '../domain/models.dart';
import 'local_database.dart';
import 'repositories.dart';

class LocalNotificationRepository implements NotificationRepository {
  LocalNotificationRepository(this._db);

  final LocalHisaabDatabase _db;

  @override
  List<NotificationItem> listNotifications() {
    final actor = _db.requireUser();
    return _db.notifications
        .where((n) => n.userId == actor.id)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  int unreadCount() {
    final actor = _db.activeUser;
    if (actor == null) return 0;
    return _db.notifications
        .where((n) => n.userId == actor.id && n.isUnread)
        .length;
  }

  @override
  Future<void> markRead(String notificationId) async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      final idx = _db.notifications.indexWhere(
        (n) => n.id == notificationId && n.userId == actor.id && n.isUnread,
      );
      if (idx >= 0) {
        _db.notifications[idx] = _db.notifications[idx].copyWith(
          readAt: DateTime.now().toUtc(),
        );
      }
    });
  }

  @override
  Future<void> markAllRead() async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      for (var i = 0; i < _db.notifications.length; i++) {
        final n = _db.notifications[i];
        if (n.userId == actor.id && n.isUnread) {
          _db.notifications[i] = n.copyWith(readAt: now);
        }
      }
    });
  }

  @override
  Future<void> deleteNotification(String notificationId) async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      _db.notifications.removeWhere(
        (n) => n.id == notificationId && n.userId == actor.id,
      );
    });
  }

  @override
  Future<void> refresh() async {}
}
