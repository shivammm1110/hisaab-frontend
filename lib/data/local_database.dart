import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../domain/errors.dart';
import '../domain/models.dart';
import '../domain/password_policy.dart';
import 'seed_data.dart';

class LocalHisaabDatabase {
  LocalHisaabDatabase._([this._prefs]);

  static const _storageKey = 'hisaab_local_db_v1';
  static const _uuid = Uuid();

  final SharedPreferences? _prefs;

  String? currentUserId;
  String? currentSessionId;
  String? pendingInviteToken;

  List<UserProfile> users = [];
  List<OtpChallenge> otpChallenges = [];
  List<AuthSessionInfo> sessions = [];
  List<Category> categories = [];
  List<PersonalTransaction> personalTransactions = [];
  List<Contact> contacts = [];
  List<Loan> loans = [];
  List<LoanPayment> loanPayments = [];
  List<Group> groups = [];
  List<GroupMember> groupMembers = [];
  List<GroupInvite> groupInvites = [];
  List<Expense> expenses = [];
  List<Settlement> settlements = [];
  List<NotificationItem> notifications = [];
  List<GroupActivity> groupActivities = [];
  List<IdempotencyRecord> idempotencyRecords = [];

  /// Creates an in-memory instance (ideal for deterministic unit & integration tests).
  factory LocalHisaabDatabase.inMemory({bool seedDemo = false}) {
    final db = LocalHisaabDatabase._();
    db.categories = SeedData.systemCategories();
    if (seedDemo) {
      db.ensureDemoSeeded();
      db.currentUserId = SeedData.demoUserId;
    }
    return db;
  }

  /// Loads persisted state from [SharedPreferences] or initializes defaults.
  static Future<LocalHisaabDatabase> open() async {
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase._(prefs);
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        db._loadFromJson(decoded);
        db._runRetentionCleanup();
        return db;
      } catch (_) {
        // Fall through to clean initialization if stored snapshot is corrupt.
      }
    }
    db.categories = SeedData.systemCategories();
    await db.persist();
    return db;
  }

  String newId(String prefix) => '${prefix}_${_uuid.v4().replaceAll('-', '').substring(0, 12)}';

  UserProfile? get activeUser {
    if (currentUserId == null) return null;
    for (final u in users) {
      if (u.id == currentUserId && !u.isDeleted) return u;
    }
    return null;
  }

  UserProfile requireUser() {
    final u = activeUser;
    if (u == null) {
      throw AppException(AppErrorCode.unauthenticated, 'Please sign in to continue.');
    }
    return u;
  }

  /// Keeps an online authenticated user synced in-memory so non-migrated
  /// local repositories (e.g. groups/notifications before M3/M7) never crash.
  void syncOnlineUser(UserProfile? user) {
    if (user == null) {
      currentUserId = null;
      return;
    }
    currentUserId = user.id;
    final idx = users.indexWhere((u) => u.id == user.id);
    if (idx >= 0) {
      users[idx] = user;
    } else {
      users.add(user);
    }
  }

  /// Resolves an ACTIVE membership for [actorId] in [groupId].
  /// Returns 404 NOT_FOUND for non-members so group existence is never leaked (Section D7).
  ({Group group, GroupMember member}) requireActiveGroupMember(
    String groupId, {
    bool requireNotArchived = false,
  }) {
    final actor = requireUser();
    Group? group;
    for (final g in groups) {
      if (g.id == groupId && !g.isDeleted) {
        group = g;
        break;
      }
    }
    if (group == null) {
      throw AppException(AppErrorCode.notFound, 'Group not found.');
    }

    GroupMember? membership;
    for (final m in groupMembers) {
      if (m.groupId == groupId &&
          m.userId == actor.id &&
          m.status == MemberStatus.active) {
        membership = m;
        break;
      }
    }
    if (membership == null) {
      throw AppException(AppErrorCode.notFound, 'Group not found.');
    }

    if (requireNotArchived && group.isArchived) {
      throw AppException(
        AppErrorCode.groupArchived,
        'This group is archived and read-only. Unarchive it in Group Settings to make changes.',
      );
    }

    return (group: group, member: membership);
  }

  /// Ensures demo seed entities exist (idempotent; preserves user edits once seeded).
  void ensureDemoSeeded() {
    final hasDemo = users.any((u) => u.id == SeedData.demoUserId && !u.isDeleted);
    if (hasDemo) return;

    final demo = SeedData.buildDemoWorkspace();
    for (final u in demo.users) {
      if (!users.any((existing) => existing.id == u.id)) {
        users.add(u);
      }
    }
    _mergeById(personalTransactions, demo.personalTransactions, (e) => e.id);
    _mergeById(contacts, demo.contacts, (e) => e.id);
    _mergeById(loans, demo.loans, (e) => e.id);
    _mergeById(loanPayments, demo.loanPayments, (e) => e.id);
    _mergeById(groups, demo.groups, (e) => e.id);
    _mergeById(groupMembers, demo.groupMembers, (e) => e.id);
    _mergeById(groupInvites, demo.groupInvites, (e) => e.id);
    _mergeById(expenses, demo.expenses, (e) => e.id);
    _mergeById(settlements, demo.settlements, (e) => e.id);
    _mergeById(notifications, demo.notifications, (e) => e.id);
    _mergeById(groupActivities, demo.activities, (e) => e.id);
  }

  static void _mergeById<T>(
    List<T> target,
    List<T> additions,
    String Function(T) getId,
  ) {
    final existingIds = target.map(getId).toSet();
    for (final item in additions) {
      if (!existingIds.contains(getId(item))) {
        target.add(item);
      }
    }
  }

  /// Executes [action] with rollback on failure and atomic persistence on success.
  Future<T> runTransaction<T>(T Function() action) async {
    final backup = _toJsonMap();
    try {
      final result = action();
      await persist();
      return result;
    } catch (e) {
      _loadFromJson(backup);
      rethrow;
    }
  }

  /// Checks idempotency within [scope] for [key] and [requestPayload].
  /// Returns previously created `resourceId` on matching retry, or `null` for new writes.
  String? findIdempotentResource({
    required String scope,
    required String key,
    required Object requestPayload,
  }) {
    if (key.trim().isEmpty) {
      throw AppException(
        AppErrorCode.badRequest,
        'Idempotency key is required.',
      );
    }
    final requestHash = PasswordPolicy.sha256Hex(jsonEncode(requestPayload));
    for (final rec in idempotencyRecords) {
      if (rec.scope == scope && rec.key == key) {
        if (rec.requestHash != requestHash) {
          throw AppException(
            AppErrorCode.badRequest,
            'Idempotency key reused with a different request payload.',
          );
        }
        return rec.resourceId;
      }
    }
    return null;
  }

  void saveIdempotency({
    required String scope,
    required String key,
    required Object requestPayload,
    required String resourceId,
  }) {
    idempotencyRecords.add(
      IdempotencyRecord(
        scope: scope,
        key: key,
        requestHash: PasswordPolicy.sha256Hex(jsonEncode(requestPayload)),
        resourceId: resourceId,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> persist() async {
    if (_prefs == null) return;
    await _prefs.setString(_storageKey, jsonEncode(_toJsonMap()));
  }

  void _runRetentionCleanup() {
    final now = DateTime.now().toUtc();
    final cutoff30 = now.subtract(const Duration(days: 30));
    final cutoff90 = now.subtract(const Duration(days: 90));

    notifications.removeWhere((n) => n.createdAt.isBefore(cutoff90));
    groupInvites.removeWhere(
      (i) =>
          (i.isRevoked && i.revokedAt!.isBefore(cutoff30)) ||
          i.expiresAt.isBefore(cutoff30),
    );
    personalTransactions.removeWhere(
      (t) => t.deletedAt != null && t.deletedAt!.isBefore(cutoff30),
    );
    loanPayments.removeWhere(
      (p) => p.deletedAt != null && p.deletedAt!.isBefore(cutoff30),
    );
    loans.removeWhere(
      (l) => l.deletedAt != null && l.deletedAt!.isBefore(cutoff30),
    );
    expenses.removeWhere(
      (e) => e.deletedAt != null && e.deletedAt!.isBefore(cutoff30),
    );
    settlements.removeWhere(
      (s) => s.deletedAt != null && s.deletedAt!.isBefore(cutoff30),
    );
  }

  Map<String, dynamic> _toJsonMap() => {
        'currentUserId': currentUserId,
        'currentSessionId': currentSessionId,
        'pendingInviteToken': pendingInviteToken,
        'users': users.map((e) => e.toJson()).toList(),
        'otpChallenges': otpChallenges.map((e) => e.toJson()).toList(),
        'sessions': sessions.map((e) => e.toJson()).toList(),
        'categories': categories.map((e) => e.toJson()).toList(),
        'personalTransactions':
            personalTransactions.map((e) => e.toJson()).toList(),
        'contacts': contacts.map((e) => e.toJson()).toList(),
        'loans': loans.map((e) => e.toJson()).toList(),
        'loanPayments': loanPayments.map((e) => e.toJson()).toList(),
        'groups': groups.map((e) => e.toJson()).toList(),
        'groupMembers': groupMembers.map((e) => e.toJson()).toList(),
        'groupInvites': groupInvites.map((e) => e.toJson()).toList(),
        'expenses': expenses.map((e) => e.toJson()).toList(),
        'settlements': settlements.map((e) => e.toJson()).toList(),
        'notifications': notifications.map((e) => e.toJson()).toList(),
        'groupActivities': groupActivities.map((e) => e.toJson()).toList(),
        'idempotencyRecords':
            idempotencyRecords.map((e) => e.toJson()).toList(),
      };

  void _loadFromJson(Map<String, dynamic> json) {
    currentUserId = json['currentUserId'] as String?;
    currentSessionId = json['currentSessionId'] as String?;
    pendingInviteToken = json['pendingInviteToken'] as String?;

    List<T> decodeList<T>(
      String key,
      T Function(Map<String, dynamic>) fromJson,
    ) {
      final raw = json[key] as List?;
      if (raw == null) return [];
      return raw
          .map((item) => fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    users = decodeList('users', UserProfile.fromJson);
    otpChallenges = decodeList('otpChallenges', OtpChallenge.fromJson);
    sessions = decodeList('sessions', AuthSessionInfo.fromJson);
    categories = decodeList('categories', Category.fromJson);
    if (categories.isEmpty) {
      categories = SeedData.systemCategories();
    }
    personalTransactions =
        decodeList('personalTransactions', PersonalTransaction.fromJson);
    contacts = decodeList('contacts', Contact.fromJson);
    loans = decodeList('loans', Loan.fromJson);
    loanPayments = decodeList('loanPayments', LoanPayment.fromJson);
    groups = decodeList('groups', Group.fromJson);
    groupMembers = decodeList('groupMembers', GroupMember.fromJson);
    groupInvites = decodeList('groupInvites', GroupInvite.fromJson);
    expenses = decodeList('expenses', Expense.fromJson);
    settlements = decodeList('settlements', Settlement.fromJson);
    notifications = decodeList('notifications', NotificationItem.fromJson);
    groupActivities = decodeList('groupActivities', GroupActivity.fromJson);
    idempotencyRecords =
        decodeList('idempotencyRecords', IdempotencyRecord.fromJson);
  }
}
