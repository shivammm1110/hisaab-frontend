import 'dart:async';
import 'dart:convert';

import '../domain/errors.dart';
import '../domain/models.dart';
import 'api_client.dart';
import 'local_api_cache.dart';
import 'repositories.dart';

class ApiNotificationRepository implements NotificationRepository {
  ApiNotificationRepository({
    required this._client,
    required this._getCurrentUser,
    this.cache,
  });

  final HisaabApiClient _client;
  final UserProfile? Function() _getCurrentUser;
  final LocalApiCache? cache;

  List<NotificationItem> _items = [];
  int _unreadCount = 0;
  int _lastTotalCount = 0;
  String? _lastLatestId;

  int get totalCount => _lastTotalCount;
  String? get latestId => _lastLatestId;

  void clear() {
    _items = [];
    _unreadCount = 0;
    _lastTotalCount = 0;
    _lastLatestId = null;
  }

  void _updateSyncSnapshot() {
    _lastTotalCount = _items.length;
    if (_items.isEmpty) {
      _lastLatestId = null;
      return;
    }
    var latest = _items.first;
    for (final item in _items.skip(1)) {
      if (item.createdAt.isAfter(latest.createdAt)) {
        latest = item;
      }
    }
    _lastLatestId = latest.id;
  }

  bool loadFromCache() {
    final user = _getCurrentUser();
    if (user == null || cache == null) return false;
    final cached = cache!.loadNotifications(user.id);
    if (cached == null) return false;
    _unreadCount = cached.unreadCount;
    _items = List<NotificationItem>.from(cached.items);
    _updateSyncSnapshot();
    return true;
  }

  void _persistCache() {
    final user = _getCurrentUser();
    if (user == null || cache == null) return;
    cache!.saveNotifications(user.id, _unreadCount, _items);
  }

  @override
  Future<void> refresh() => syncFromServer();

  Future<void> syncFromServer() async {
    final actor = _getCurrentUser();
    if (actor == null) {
      clear();
      return;
    }

    final loaded = <NotificationItem>[];
    String? cursor;
    var serverUnread = 0;
    do {
      final res = await _client.getJson(
        '/api/v1/notifications',
        query: {
          'limit': '100',
          'cursor': ?cursor,
        },
      );
      final data = res['data'] as Map<String, dynamic>? ?? const {};
      serverUnread = (data['unreadCount'] as num?)?.toInt() ?? serverUnread;
      final items = data['items'] as List? ?? const [];
      for (final raw in items) {
        loaded.add(_fromDto(raw as Map<String, dynamic>));
      }
      final meta = res['meta'] as Map<String, dynamic>? ?? const {};
      cursor = meta['nextCursor'] as String?;
    } while (cursor != null);

    _items = loaded;
    _unreadCount = serverUnread;
    _updateSyncSnapshot();
    _persistCache();
  }

  Future<({bool changed, String? reason})> syncIfChanged() async {
    final actor = _getCurrentUser();
    if (actor == null) {
      clear();
      return (changed: false, reason: null);
    }

    final res = await _client.getJson('/api/v1/notifications/unread-count');
    final data = res['data'] as Map<String, dynamic>? ?? const {};
    final nextUnread = (data['unreadCount'] as num?)?.toInt() ?? 0;
    final nextTotal = (data['totalCount'] as num?)?.toInt() ?? 0;
    final nextLatestId = data['latestId'] as String?;

    if (nextUnread != _unreadCount ||
        nextTotal != _lastTotalCount ||
        nextLatestId != _lastLatestId) {
      await syncFromServer();
      return (changed: true, reason: 'polled');
    }
    return (changed: false, reason: null);
  }

  Stream<({int unreadCount, int totalCount, String? latestId, String? reason})>
      watchLiveEvents() async* {
    if (_getCurrentUser() == null) return;
    final streamed = await _client.openEventStream('/api/v1/notifications/stream');
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      return;
    }

    String? currentEvent;
    final dataBuffer = StringBuffer();

    await for (final line
        in streamed.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (_getCurrentUser() == null) break;
      if (line.isEmpty) {
        if (dataBuffer.isNotEmpty) {
          final rawData = dataBuffer.toString().trim();
          dataBuffer.clear();
          final eventName = currentEvent;
          currentEvent = null;
          if (eventName == null || eventName == 'notifications') {
            try {
              final decoded = jsonDecode(rawData);
              if (decoded is Map<String, dynamic>) {
                yield (
                  unreadCount: (decoded['unreadCount'] as num?)?.toInt() ?? 0,
                  totalCount: (decoded['totalCount'] as num?)?.toInt() ?? 0,
                  latestId: decoded['latestId'] as String?,
                  reason: decoded['reason'] as String?,
                );
              }
            } catch (_) {
              // Ignore malformed keepalive/partial event payloads.
            }
          }
        } else {
          currentEvent = null;
        }
        continue;
      }

      if (line.startsWith(':')) continue;
      if (line.startsWith('event:')) {
        currentEvent = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        if (dataBuffer.isNotEmpty) dataBuffer.write('\n');
        dataBuffer.write(line.substring(5).trimLeft());
      }
    }
  }

  UserProfile _requireActor() {
    final actor = _getCurrentUser();
    if (actor == null) {
      throw AppException(
        AppErrorCode.unauthenticated,
        'Please sign in to continue.',
      );
    }
    return actor;
  }

  @override
  List<NotificationItem> listNotifications() {
    _requireActor();
    return List<NotificationItem>.from(_items)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  int unreadCount() {
    if (_getCurrentUser() == null) return 0;
    return _unreadCount;
  }

  @override
  Future<void> markRead(String notificationId) async {
    _requireActor();
    final res =
        await _client.postJson('/api/v1/notifications/$notificationId/read');
    final data = res['data'] as Map<String, dynamic>? ?? const {};
    if (data['unreadCount'] is num) {
      _unreadCount = (data['unreadCount'] as num).toInt();
    }
    final rawNotif = data['notification'];
    if (rawNotif is Map<String, dynamic>) {
      final updated = _fromDto(rawNotif);
      final idx = _items.indexWhere((n) => n.id == updated.id);
      if (idx >= 0) {
        _items[idx] = updated;
      }
    }
    _persistCache();
  }

  @override
  Future<void> markAllRead() async {
    _requireActor();
    final res = await _client.postJson('/api/v1/notifications/read-all');
    final data = res['data'] as Map<String, dynamic>? ?? const {};
    _unreadCount = (data['unreadCount'] as num?)?.toInt() ?? 0;
    final now = DateTime.now().toUtc();
    _items = [
      for (final item in _items)
        item.isUnread ? item.copyWith(readAt: now) : item,
    ];
    _updateSyncSnapshot();
    _persistCache();
  }

  @override
  Future<void> deleteNotification(String notificationId) async {
    _requireActor();
    try {
      final res =
          await _client.deleteJson('/api/v1/notifications/$notificationId');
      final data = res['data'] as Map<String, dynamic>? ?? const {};
      _items.removeWhere((n) => n.id == notificationId);
      if (data['unreadCount'] is num) {
        _unreadCount = (data['unreadCount'] as num).toInt();
      } else {
        _unreadCount = _items.where((n) => n.isUnread).length;
      }
    } on AppException catch (e) {
      if (e.code != AppErrorCode.notFound) rethrow;
      // Already deleted (for example, after its group was deleted); drop locally.
      _items.removeWhere((n) => n.id == notificationId);
      _unreadCount = _items.where((n) => n.isUnread).length;
    }
    _updateSyncSnapshot();
    _persistCache();
  }

  static const Map<String, NotificationType> _typeMap = {
    'expense_added': NotificationType.expenseAdded,
    'expense_updated': NotificationType.expenseUpdated,
    'expense_deleted': NotificationType.expenseDeleted,
    'settlement_request': NotificationType.settlementRequest,
    'settlement_confirmed': NotificationType.settlementConfirmed,
    'settlement_rejected': NotificationType.settlementRejected,
    'settlement_recorded': NotificationType.settlementRecorded,
    'settlement_deleted': NotificationType.settlementDeleted,
    'member_joined': NotificationType.memberJoined,
    'member_role_changed': NotificationType.memberRoleChanged,
    'member_removed': NotificationType.memberRemoved,
    'ownership_transferred': NotificationType.ownershipTransferred,
    'payment_reminder': NotificationType.paymentReminder,
    'guest_linked': NotificationType.guestLinked,
  };

  static NotificationItem _fromDto(Map<String, dynamic> json) {
    final rawType = json['type'] as String;
    final parsedType = _typeMap[rawType] ??
        NotificationType.values.firstWhere(
          (t) => t.name == rawType,
          orElse: () => NotificationType.expenseAdded,
        );
    return NotificationItem(
      id: json['id'] as String,
      userId: json['userId'] as String,
      type: parsedType,
      title: json['title'] as String,
      body: json['body'] as String,
      groupId: json['groupId'] as String?,
      entityType: json['entityType'] as String?,
      entityId: json['entityId'] as String?,
      metadata: json['metadata'] is Map
          ? Map<String, dynamic>.from(json['metadata'] as Map)
          : null,
      readAt: json['readAt'] != null
          ? DateTime.parse(json['readAt'] as String).toUtc()
          : null,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
    );
  }
}
