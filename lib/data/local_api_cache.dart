import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/balance_calculator.dart';
import '../domain/models.dart';
import '../domain/settlement_planner.dart';
import 'repositories.dart';

const int _cacheIsolateEncodeThresholdItems = 25;

String _encodeJsonPayloadInIsolate(Object payload) => jsonEncode(payload);

/// Persists online API repository snapshots to Hive (per-entity binary box
/// with off-thread serialization) or falls back to [SharedPreferences] so every
/// tab renders cached local data immediately before live API sync completes.
class LocalApiCache {
  LocalApiCache(this._prefs, {this.hiveBox});

  static const hiveBoxName = 'hisaab_online_cache_v2';
  static const _userKey = 'hisaab_online_cache_v1_user';
  static const _lastUserIdKey = 'hisaab_online_cache_v1_last_uid';

  static String _sessionsKey(String userId) =>
      'hisaab_online_cache_v1_sessions_$userId';
  static String _personalKey(String userId) =>
      'hisaab_online_cache_v1_personal_$userId';
  static String _groupsKey(String userId) =>
      'hisaab_online_cache_v1_groups_$userId';
  static String _groupIdsKey(String userId) =>
      'hisaab_online_cache_v2_group_ids_$userId';
  static String _groupItemKey(String userId, String groupId) =>
      'hisaab_online_cache_v2_group_item_${userId}_$groupId';
  static String _groupDetailKey(String userId, String groupId) =>
      'hisaab_online_cache_v2_group_detail_${userId}_$groupId';
  static String _notificationsKey(String userId) =>
      'hisaab_online_cache_v1_notifications_$userId';

  final SharedPreferences? _prefs;
  final Box<String>? hiveBox;

  bool get usesHive => hiveBox != null;

  String? _readString(String key) =>
      hiveBox?.get(key) ?? _prefs?.getString(key);

  void _writeString(String key, String value) {
    final box = hiveBox;
    if (box != null) {
      unawaited(box.put(key, value));
      return;
    }
    _prefs?.setString(key, value);
  }

  Future<void> _writeStringAsync(String key, String value) async {
    final box = hiveBox;
    if (box != null) {
      await box.put(key, value);
      return;
    }
    _prefs?.setString(key, value);
  }

  void _deleteKey(String key) {
    final box = hiveBox;
    if (box != null) {
      unawaited(box.delete(key));
    }
    _prefs?.remove(key);
  }

  UserProfile? loadUser() {
    final raw = _readString(_userKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      return UserProfile.fromJson(decoded);
    } catch (_) {
      _deleteKey(_userKey);
      return null;
    }
  }

  void saveUser(UserProfile user) {
    try {
      final previousUserId = _readString(_lastUserIdKey);
      if (previousUserId != null && previousUserId != user.id) {
        clearUserData(previousUserId);
      }
      _writeString(_lastUserIdKey, user.id);
      _writeString(_userKey, jsonEncode(user.toJson()));
    } catch (_) {}
  }

  void clearUser() {
    _deleteKey(_userKey);
  }

  List<AuthSessionInfo> loadSessions(String userId) {
    final raw = _readString(_sessionsKey(userId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map(
            (e) => AuthSessionInfo.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      _deleteKey(_sessionsKey(userId));
      return const [];
    }
  }

  void saveSessions(String userId, List<AuthSessionInfo> sessions) {
    try {
      _writeString(
        _sessionsKey(userId),
        jsonEncode(sessions.map((s) => s.toJson()).toList()),
      );
    } catch (_) {}
  }

  ({List<Category> categories, List<PersonalTransaction> transactions})?
      loadPersonal(String userId) {
    final raw = _readString(_personalKey(userId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final categories = (decoded['categories'] as List? ?? const [])
          .map((e) => Category.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final transactions = (decoded['transactions'] as List? ?? const [])
          .map(
            (e) => PersonalTransaction.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
      return (categories: categories, transactions: transactions);
    } catch (_) {
      _deleteKey(_personalKey(userId));
      return null;
    }
  }

  void savePersonal(
    String userId,
    List<Category> categories,
    List<PersonalTransaction> transactions,
  ) {
    if (hiveBox == null && _prefs == null) return;
    try {
      _writeString(
        _personalKey(userId),
        jsonEncode({
          'categories': categories.map((c) => c.toJson()).toList(),
          'transactions': transactions.map((t) => t.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }

  Future<void> savePersonalAsync(
    String userId,
    List<Category> categories,
    List<PersonalTransaction> transactions,
  ) async {
    if (hiveBox == null && _prefs == null) return;
    try {
      final payload = {
        'categories': categories.map((c) => c.toJson()).toList(),
        'transactions': transactions.map((t) => t.toJson()).toList(),
      };
      final encoded = transactions.length >= _cacheIsolateEncodeThresholdItems
          ? await compute(_encodeJsonPayloadInIsolate, payload)
          : jsonEncode(payload);
      await _writeStringAsync(_personalKey(userId), encoded);
    } catch (_) {}
  }

  List<String> _readHiveGroupIds(String userId) {
    final raw = hiveBox?.get(_groupIdsKey(userId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List).whereType<String>().toList();
    } catch (_) {
      return const [];
    }
  }

  ({List<GroupListItem> groupList, Map<String, GroupDetailData> details})?
      loadGroups(String userId) {
    final box = hiveBox;
    if (box != null) {
      final rawIds = box.get(_groupIdsKey(userId));
      if (rawIds != null && rawIds.isNotEmpty) {
        try {
          final groupIds = _readHiveGroupIds(userId);
          final groupList = <GroupListItem>[];
          final details = <String, GroupDetailData>{};
          for (final gid in groupIds) {
            final itemRaw = box.get(_groupItemKey(userId, gid));
            if (itemRaw != null && itemRaw.isNotEmpty) {
              groupList.add(
                _groupListItemFromJson(
                  Map<String, dynamic>.from(jsonDecode(itemRaw) as Map),
                ),
              );
            }
            final detailRaw = box.get(_groupDetailKey(userId, gid));
            if (detailRaw != null && detailRaw.isNotEmpty) {
              details[gid] = _groupDetailFromJson(
                Map<String, dynamic>.from(jsonDecode(detailRaw) as Map),
              );
            }
          }
          return (groupList: groupList, details: details);
        } catch (_) {
          _clearHiveGroupKeys(userId);
          return null;
        }
      }
    }

    // Legacy SharedPreferences fallback & upgrade path.
    final raw = _prefs?.getString(_groupsKey(userId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final groupList = (decoded['groupList'] as List? ?? const [])
          .map((e) => _groupListItemFromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final rawDetails = Map<String, dynamic>.from(
        decoded['details'] as Map? ?? const {},
      );
      final details = <String, GroupDetailData>{
        for (final entry in rawDetails.entries)
          entry.key: _groupDetailFromJson(
            Map<String, dynamic>.from(entry.value as Map),
          ),
      };
      if (box != null) {
        saveGroups(userId, groupList, details);
      }
      return (groupList: groupList, details: details);
    } catch (_) {
      _prefs?.remove(_groupsKey(userId));
      return null;
    }
  }

  void _clearHiveGroupKeys(String userId) {
    final box = hiveBox;
    if (box == null) return;
    final oldIds = _readHiveGroupIds(userId);
    for (final gid in oldIds) {
      unawaited(box.delete(_groupItemKey(userId, gid)));
      unawaited(box.delete(_groupDetailKey(userId, gid)));
    }
    unawaited(box.delete(_groupIdsKey(userId)));
  }

  void saveGroups(
    String userId,
    List<GroupListItem> groupList,
    Map<String, GroupDetailData> details,
  ) {
    final box = hiveBox;
    if (box != null) {
      try {
        final previousIds = _readHiveGroupIds(userId).toSet();
        final nextIds = <String>[];
        for (final item in groupList) {
          final gid = item.group.id;
          nextIds.add(gid);
          previousIds.remove(gid);
          unawaited(
            box.put(
              _groupItemKey(userId, gid),
              jsonEncode(_groupListItemToJson(item)),
            ),
          );
          final detail = details[gid];
          if (detail != null) {
            unawaited(
              box.put(
                _groupDetailKey(userId, gid),
                jsonEncode(_groupDetailToJson(detail)),
              ),
            );
          }
        }
        for (final staleId in previousIds) {
          unawaited(box.delete(_groupItemKey(userId, staleId)));
          unawaited(box.delete(_groupDetailKey(userId, staleId)));
        }
        unawaited(box.put(_groupIdsKey(userId), jsonEncode(nextIds)));
      } catch (_) {}
      return;
    }

    final prefs = _prefs;
    if (prefs == null) return;
    try {
      prefs.setString(
        _groupsKey(userId),
        jsonEncode({
          'groupList': groupList.map(_groupListItemToJson).toList(),
          'details': {
            for (final entry in details.entries)
              entry.key: _groupDetailToJson(entry.value),
          },
        }),
      );
    } catch (_) {}
  }

  Future<void> saveGroupsAsync(
    String userId,
    List<GroupListItem> groupList,
    Map<String, GroupDetailData> details,
  ) async {
    final box = hiveBox;
    if (box != null) {
      try {
        final previousIds = _readHiveGroupIds(userId).toSet();
        final nextIds = <String>[];
        final serializedItems = <String, String>{};
        for (final item in groupList) {
          final gid = item.group.id;
          nextIds.add(gid);
          previousIds.remove(gid);
          final detail = details[gid];
          final totalRecords = detail == null
              ? 0
              : detail.expenses.length +
                  detail.settlements.length +
                  detail.activities.length;
          if (totalRecords >= _cacheIsolateEncodeThresholdItems && detail != null) {
            final pairPayload = {
              'item': _groupListItemToJson(item),
              'detail': _groupDetailToJson(detail),
            };
            final itemRaw = jsonEncode(pairPayload['item']);
            final detailRaw = await compute(
              _encodeJsonPayloadInIsolate,
              pairPayload['detail']!,
            );
            serializedItems[_groupItemKey(userId, gid)] = itemRaw;
            serializedItems[_groupDetailKey(userId, gid)] = detailRaw;
          } else {
            serializedItems[_groupItemKey(userId, gid)] =
                jsonEncode(_groupListItemToJson(item));
            if (detail != null) {
              serializedItems[_groupDetailKey(userId, gid)] =
                  jsonEncode(_groupDetailToJson(detail));
            }
          }
        }
        for (final staleId in previousIds) {
          await box.delete(_groupItemKey(userId, staleId));
          await box.delete(_groupDetailKey(userId, staleId));
        }
        serializedItems[_groupIdsKey(userId)] = jsonEncode(nextIds);
        await box.putAll(serializedItems);
      } catch (_) {}
      return;
    }

    final prefs = _prefs;
    if (prefs == null) return;
    try {
      final payload = {
        'groupList': groupList.map(_groupListItemToJson).toList(),
        'details': {
          for (final entry in details.entries)
            entry.key: _groupDetailToJson(entry.value),
        },
      };
      final encoded = groupList.length >= 2
          ? await compute(_encodeJsonPayloadInIsolate, payload)
          : jsonEncode(payload);
      prefs.setString(_groupsKey(userId), encoded);
    } catch (_) {}
  }

  /// Incrementally updates a single group in Hive without re-serializing all
  /// other cached groups. Falls back to [saveGroups] when Hive is unavailable.
  void saveGroupSnapshot(
    String userId,
    GroupListItem item,
    GroupDetailData detail, {
    List<GroupListItem>? fallbackList,
    Map<String, GroupDetailData>? fallbackDetails,
  }) {
    final box = hiveBox;
    if (box != null) {
      try {
        final gid = item.group.id;
        final ids = _readHiveGroupIds(userId);
        if (!ids.contains(gid)) {
          unawaited(box.put(_groupIdsKey(userId), jsonEncode([...ids, gid])));
        }
        unawaited(
          box.put(
            _groupItemKey(userId, gid),
            jsonEncode(_groupListItemToJson(item)),
          ),
        );
        unawaited(
          box.put(
            _groupDetailKey(userId, gid),
            jsonEncode(_groupDetailToJson(detail)),
          ),
        );
      } catch (_) {}
      return;
    }
    if (fallbackList != null && fallbackDetails != null) {
      saveGroups(userId, fallbackList, fallbackDetails);
    }
  }

  /// Incrementally removes a single deleted/left group from Hive without
  /// re-serializing remaining groups.
  void removeGroupSnapshot(
    String userId,
    String groupId, {
    List<GroupListItem>? fallbackList,
    Map<String, GroupDetailData>? fallbackDetails,
  }) {
    final box = hiveBox;
    if (box != null) {
      try {
        final ids = _readHiveGroupIds(userId)..removeWhere((id) => id == groupId);
        unawaited(box.put(_groupIdsKey(userId), jsonEncode(ids)));
        unawaited(box.delete(_groupItemKey(userId, groupId)));
        unawaited(box.delete(_groupDetailKey(userId, groupId)));
      } catch (_) {}
      return;
    }
    if (fallbackList != null && fallbackDetails != null) {
      saveGroups(userId, fallbackList, fallbackDetails);
    }
  }

  ({int unreadCount, List<NotificationItem> items})? loadNotifications(
    String userId,
  ) {
    final raw = _readString(_notificationsKey(userId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final unreadCount = (decoded['unreadCount'] as num?)?.toInt() ?? 0;
      final items = (decoded['items'] as List? ?? const [])
          .map(
            (e) =>
                NotificationItem.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      return (unreadCount: unreadCount, items: items);
    } catch (_) {
      _deleteKey(_notificationsKey(userId));
      return null;
    }
  }

  void saveNotifications(
    String userId,
    int unreadCount,
    List<NotificationItem> items,
  ) {
    if (hiveBox == null && _prefs == null) return;
    try {
      _writeString(
        _notificationsKey(userId),
        jsonEncode({
          'unreadCount': unreadCount,
          'items': items.map((n) => n.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }

  void clearUserData(String userId) {
    _deleteKey(_sessionsKey(userId));
    _deleteKey(_personalKey(userId));
    _deleteKey(_groupsKey(userId));
    _clearHiveGroupKeys(userId);
    _deleteKey(_notificationsKey(userId));
    if (_readString(_lastUserIdKey) == userId) {
      _deleteKey(_lastUserIdKey);
    }
    clearUser();
  }

  static Map<String, dynamic> _groupListItemToJson(GroupListItem item) => {
        'group': item.group.toJson(),
        'callerMember': item.callerMember.toJson(),
        'members': item.members.map((m) => m.toJson()).toList(),
        'totalSpentPaise': item.totalSpentPaise,
        'callerNetPaise': item.callerNetPaise,
        'latestExpenseTitle': item.latestExpenseTitle,
        'latestActivityAt': item.latestActivityAt?.toUtc().toIso8601String(),
      };

  static GroupListItem _groupListItemFromJson(Map<String, dynamic> json) =>
      GroupListItem(
        group: Group.fromJson(Map<String, dynamic>.from(json['group'] as Map)),
        callerMember: GroupMember.fromJson(
          Map<String, dynamic>.from(json['callerMember'] as Map),
        ),
        members: (json['members'] as List? ?? const [])
            .map(
              (m) => GroupMember.fromJson(Map<String, dynamic>.from(m as Map)),
            )
            .toList(),
        totalSpentPaise: (json['totalSpentPaise'] as num).toInt(),
        callerNetPaise: (json['callerNetPaise'] as num).toInt(),
        latestExpenseTitle: json['latestExpenseTitle'] as String?,
        latestActivityAt: json['latestActivityAt'] != null
            ? DateTime.parse(json['latestActivityAt'] as String).toUtc()
            : null,
      );

  static Map<String, dynamic> _groupDetailToJson(GroupDetailData detail) => {
        'group': detail.group.toJson(),
        'callerMember': detail.callerMember.toJson(),
        'members': detail.members.map((m) => m.toJson()).toList(),
        'expenses': detail.expenses.map((e) => e.toJson()).toList(),
        'settlements': detail.settlements.map((s) => s.toJson()).toList(),
        'balances': {
          'groupTotalPaise': detail.balances.groupTotalPaise,
          'outstandingPaise': detail.balances.outstandingPaise,
          'members': detail.balances.members
              .map(
                (b) => {
                  'member': b.member.toJson(),
                  'paidPaise': b.paidPaise,
                  'owedPaise': b.owedPaise,
                  'outSettlementPaise': b.outSettlementPaise,
                  'inSettlementPaise': b.inSettlementPaise,
                  'netPaise': b.netPaise,
                  'contributionPercent': b.contributionPercent,
                },
              )
              .toList(),
        },
        'settlementPlan': detail.settlementPlan
            .map(
              (s) => {
                'fromMember': s.fromMember.toJson(),
                'toMember': s.toMember.toJson(),
                'amountPaise': s.amountPaise,
              },
            )
            .toList(),
        'invites': detail.invites.map((i) => i.toJson()).toList(),
        'activities': detail.activities.map((a) => a.toJson()).toList(),
      };

  static GroupDetailData _groupDetailFromJson(Map<String, dynamic> json) {
    final rawBalances = Map<String, dynamic>.from(json['balances'] as Map);
    final balanceMembers = (rawBalances['members'] as List? ?? const []).map(
      (raw) {
        final b = Map<String, dynamic>.from(raw as Map);
        return MemberBalance(
          member: GroupMember.fromJson(
            Map<String, dynamic>.from(b['member'] as Map),
          ),
          paidPaise: (b['paidPaise'] as num).toInt(),
          owedPaise: (b['owedPaise'] as num).toInt(),
          outSettlementPaise: (b['outSettlementPaise'] as num).toInt(),
          inSettlementPaise: (b['inSettlementPaise'] as num).toInt(),
          netPaise: (b['netPaise'] as num).toInt(),
          contributionPercent: (b['contributionPercent'] as num).toDouble(),
        );
      },
    ).toList();

    final settlementPlan = (json['settlementPlan'] as List? ?? const []).map(
      (raw) {
        final s = Map<String, dynamic>.from(raw as Map);
        return SettlementSuggestion(
          fromMember: GroupMember.fromJson(
            Map<String, dynamic>.from(s['fromMember'] as Map),
          ),
          toMember: GroupMember.fromJson(
            Map<String, dynamic>.from(s['toMember'] as Map),
          ),
          amountPaise: (s['amountPaise'] as num).toInt(),
        );
      },
    ).toList();

    return GroupDetailData(
      group: Group.fromJson(Map<String, dynamic>.from(json['group'] as Map)),
      callerMember: GroupMember.fromJson(
        Map<String, dynamic>.from(json['callerMember'] as Map),
      ),
      members: (json['members'] as List? ?? const [])
          .map((m) => GroupMember.fromJson(Map<String, dynamic>.from(m as Map)))
          .toList(),
      expenses: (json['expenses'] as List? ?? const [])
          .map((e) => Expense.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      settlements: (json['settlements'] as List? ?? const [])
          .map((s) => Settlement.fromJson(Map<String, dynamic>.from(s as Map)))
          .toList(),
      balances: GroupBalancesSummary(
        groupTotalPaise: (rawBalances['groupTotalPaise'] as num).toInt(),
        outstandingPaise: (rawBalances['outstandingPaise'] as num).toInt(),
        members: balanceMembers,
      ),
      settlementPlan: settlementPlan,
      invites: (json['invites'] as List? ?? const [])
          .map((i) => GroupInvite.fromJson(Map<String, dynamic>.from(i as Map)))
          .toList(),
      activities: (json['activities'] as List? ?? const [])
          .map(
            (a) => GroupActivity.fromJson(Map<String, dynamic>.from(a as Map)),
          )
          .toList(),
    );
  }
}
