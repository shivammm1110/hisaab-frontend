import '../domain/balance_calculator.dart';
import '../domain/dates.dart';
import '../domain/errors.dart';
import '../domain/models.dart';
import '../domain/money.dart';
import '../domain/phone.dart';
import '../domain/settlement_planner.dart';
import '../domain/split_calculator.dart';
import 'api_client.dart';
import 'local_api_cache.dart';
import 'repositories.dart';

class ApiGroupRepository implements GroupRepository {
  ApiGroupRepository({
    required this._client,
    required this._getCurrentUser,
    this._onClearPendingInvite,
    this.cache,
  });

  final HisaabApiClient _client;
  final UserProfile? Function() _getCurrentUser;
  final void Function()? _onClearPendingInvite;
  final LocalApiCache? cache;

  List<GroupListItem> _groupList = [];
  final Map<String, GroupDetailData> _detailsByGroupId = {};
  final Map<String, InvitePreview> _invitePreviews = {};

  void clear() {
    _groupList = [];
    _detailsByGroupId.clear();
    _invitePreviews.clear();
  }

  bool loadFromCache() {
    final actor = _getCurrentUser();
    if (actor == null || cache == null) return false;
    final cached = cache!.loadGroups(actor.id);
    if (cached == null) return false;
    _groupList = List<GroupListItem>.from(cached.groupList);
    _detailsByGroupId
      ..clear()
      ..addAll(cached.details);
    return true;
  }

  void _persistCache() {
    final actor = _getCurrentUser();
    if (actor == null || cache == null) return;
    cache!.saveGroups(actor.id, _groupList, _detailsByGroupId);
  }

  Future<void> _persistCacheAsync() async {
    final actor = _getCurrentUser();
    if (actor == null || cache == null) return;
    await cache!.saveGroupsAsync(actor.id, _groupList, _detailsByGroupId);
  }

  void _persistSingleGroupCache(String groupId) {
    final actor = _getCurrentUser();
    if (actor == null || cache == null) return;
    final detail = _detailsByGroupId[groupId];
    GroupListItem? item;
    for (final candidate in _groupList) {
      if (candidate.group.id == groupId) {
        item = candidate;
        break;
      }
    }
    if (item != null && detail != null) {
      cache!.saveGroupSnapshot(
        actor.id,
        item,
        detail,
        fallbackList: _groupList,
        fallbackDetails: _detailsByGroupId,
      );
    } else {
      _persistCache();
    }
  }

  void _removeGroupFromCache(String groupId) {
    final actor = _getCurrentUser();
    if (actor == null || cache == null) return;
    cache!.removeGroupSnapshot(
      actor.id,
      groupId,
      fallbackList: _groupList,
      fallbackDetails: _detailsByGroupId,
    );
  }

  @override
  Future<void> refresh() => syncFromServer();

  @override
  Future<void> refreshGroup(String groupId) async {
    _requireActor();
    await _hydrateGroupDetail(groupId);
  }

  Future<void> syncFromServer() async {
    final actor = _getCurrentUser();
    if (actor == null) {
      clear();
      return;
    }

    try {
      final syncRes = await _client.getJson('/api/v1/groups/sync');
      final rawSnapshots = syncRes['data'] as List? ?? const [];
      _groupList = [];
      _detailsByGroupId.clear();
      for (final raw in rawSnapshots) {
        _applySyncSnapshot(
          raw as Map<String, dynamic>,
          persist: false,
        );
      }
      await _persistCacheAsync();
      return;
    } on AppException catch (e) {
      if (e.code != AppErrorCode.notFound) rethrow;
    }

    await _legacySyncFromServer();
  }

  Future<void> _legacySyncFromServer() async {
    final listRes = await _client.getJson('/api/v1/groups');
    final rawItems = listRes['data'] as List? ?? const [];
    final items = rawItems
        .map((e) => _groupListItemFromDto(e as Map<String, dynamic>))
        .toList();
    _groupList = items;

    final ids = items.map((g) => g.group.id).toSet();
    _detailsByGroupId.removeWhere((k, _) => !ids.contains(k));

    await Future.wait(
      items.map((item) => _legacyHydrateGroupDetail(item.group.id, persist: false)),
    );
    await _persistCacheAsync();
  }

  GroupDetailData _buildAndStoreDetail({
    required Group group,
    required GroupMember callerMember,
    required List<GroupMember> members,
    required Map<String, dynamic> balancesDto,
    required List<Expense> expenses,
    required List<Settlement> settlements,
    required List<GroupInvite> invites,
    required List<GroupActivity> activities,
    required bool persist,
  }) {
    final membersById = {for (final m in members) m.id: m};
    final balances = _balancesFromDto(balancesDto, membersById);
    final rawPlan = balancesDto['settlementPlan'] as List? ?? const [];
    final settlementPlan = <SettlementSuggestion>[];
    for (final stepRaw in rawPlan) {
      final step = stepRaw as Map<String, dynamic>;
      final fromM = membersById[step['fromMemberId'] as String];
      final toM = membersById[step['toMemberId'] as String];
      if (fromM != null && toM != null) {
        settlementPlan.add(
          SettlementSuggestion(
            fromMember: fromM,
            toMember: toM,
            amountPaise: (step['amountPaise'] as num).toInt(),
          ),
        );
      }
    }

    final hydrated = GroupDetailData(
      group: group,
      callerMember: callerMember,
      members: members,
      expenses: expenses,
      settlements: settlements,
      balances: balances,
      settlementPlan: settlementPlan,
      invites: invites,
      activities: activities,
    );

    _detailsByGroupId[group.id] = hydrated;
    _upsertGroupListItemFromDetail(hydrated);
    if (persist) _persistSingleGroupCache(group.id);
    return hydrated;
  }

  GroupDetailData _applySyncSnapshot(
    Map<String, dynamic> snap, {
    bool persist = true,
  }) {
    final group = _groupFromDto(snap['group'] as Map<String, dynamic>);
    final callerMember =
        _memberFromDto(snap['callerMember'] as Map<String, dynamic>);
    final members = (snap['members'] as List? ?? const [])
        .map((m) => _memberFromDto(m as Map<String, dynamic>))
        .toList();
    final balancesDto = snap['balances'] as Map<String, dynamic>;
    final expenses = (snap['expenses'] as List? ?? const [])
        .map((e) => _expenseFromDto(e as Map<String, dynamic>))
        .toList();
    final settlements = (snap['settlements'] as List? ?? const [])
        .map((s) => _settlementFromDto(s as Map<String, dynamic>))
        .toList();
    final invites = (snap['invites'] as List? ?? const [])
        .map((i) => _inviteFromDto(i as Map<String, dynamic>))
        .toList();
    final activities = (snap['activities'] as List? ?? const [])
        .map((a) => _activityFromDto(a as Map<String, dynamic>))
        .toList();

    return _buildAndStoreDetail(
      group: group,
      callerMember: callerMember,
      members: members,
      balancesDto: balancesDto,
      expenses: expenses,
      settlements: settlements,
      invites: invites,
      activities: activities,
      persist: persist,
    );
  }

  Future<GroupDetailData> _hydrateGroupDetail(
    String groupId, {
    bool persist = true,
  }) async {
    try {
      final res = await _client.getJson('/api/v1/groups/$groupId/sync');
      return _applySyncSnapshot(
        res['data'] as Map<String, dynamic>,
        persist: persist,
      );
    } on AppException catch (e) {
      if (e.code != AppErrorCode.notFound) rethrow;
    }

    return _legacyHydrateGroupDetail(groupId, persist: persist);
  }

  Future<GroupDetailData> _legacyHydrateGroupDetail(
    String groupId, {
    bool persist = true,
  }) async {
    final results = await Future.wait([
      _client.getJson('/api/v1/groups/$groupId'),
      _client.getJson('/api/v1/groups/$groupId/balances'),
      _fetchAllExpenses(groupId),
      _fetchAllSettlements(groupId),
      _client.getJson('/api/v1/groups/$groupId/invites'),
      _fetchAllActivities(groupId),
    ]);

    final detailDto =
        (results[0] as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final balancesDto =
        (results[1] as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final expenses = results[2] as List<Expense>;
    final settlements = results[3] as List<Settlement>;
    final rawInvites =
        (results[4] as Map<String, dynamic>)['data'] as List? ?? const [];
    final activities = results[5] as List<GroupActivity>;

    return _buildAndStoreDetail(
      group: _groupFromDto(detailDto['group'] as Map<String, dynamic>),
      callerMember:
          _memberFromDto(detailDto['callerMember'] as Map<String, dynamic>),
      members: (detailDto['members'] as List? ?? const [])
          .map((m) => _memberFromDto(m as Map<String, dynamic>))
          .toList(),
      balancesDto: balancesDto,
      expenses: expenses,
      settlements: settlements,
      invites: rawInvites
          .map((i) => _inviteFromDto(i as Map<String, dynamic>))
          .toList(),
      activities: activities,
      persist: persist,
    );
  }

  Future<List<Expense>> _fetchAllExpenses(String groupId) async {
    final loaded = <Expense>[];
    String? cursor;
    do {
      final res = await _client.getJson(
        '/api/v1/groups/$groupId/expenses',
        query: {
          'limit': '100',
          'cursor': ?cursor,
        },
      );
      final data = res['data'] as Map<String, dynamic>? ?? const {};
      final items = data['items'] as List? ?? const [];
      for (final raw in items) {
        loaded.add(_expenseFromDto(raw as Map<String, dynamic>));
      }
      final meta = res['meta'] as Map<String, dynamic>? ?? const {};
      cursor = meta['nextCursor'] as String?;
    } while (cursor != null);
    return loaded;
  }

  Future<List<Settlement>> _fetchAllSettlements(String groupId) async {
    final loaded = <Settlement>[];
    String? cursor;
    do {
      final res = await _client.getJson(
        '/api/v1/groups/$groupId/settlements',
        query: {
          'limit': '100',
          'cursor': ?cursor,
        },
      );
      final data = res['data'] as Map<String, dynamic>? ?? const {};
      final items = data['items'] as List? ?? const [];
      for (final raw in items) {
        loaded.add(_settlementFromDto(raw as Map<String, dynamic>));
      }
      final meta = res['meta'] as Map<String, dynamic>? ?? const {};
      cursor = meta['nextCursor'] as String?;
    } while (cursor != null);
    return loaded;
  }

  Future<List<GroupActivity>> _fetchAllActivities(String groupId) async {
    final loaded = <GroupActivity>[];
    String? cursor;
    do {
      final res = await _client.getJson(
        '/api/v1/groups/$groupId/activity',
        query: {
          'limit': '100',
          'cursor': ?cursor,
        },
      );
      final data = res['data'] as Map<String, dynamic>? ?? const {};
      final items = data['items'] as List? ?? const [];
      for (final raw in items) {
        loaded.add(_activityFromDto(raw as Map<String, dynamic>));
      }
      final meta = res['meta'] as Map<String, dynamic>? ?? const {};
      cursor = meta['nextCursor'] as String?;
    } while (cursor != null);
    return loaded;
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
  List<GroupListItem> listGroups({
    GroupStatus? status,
    GroupKind? kind,
    String? search,
  }) {
    _requireActor();
    final q = search?.trim().toLowerCase() ?? '';
    return _groupList.where((item) {
      if (status != null && item.group.status != status) return false;
      if (kind == GroupKind.direct && !item.isOneToOne) return false;
      if (kind == GroupKind.group && item.isOneToOne) return false;
      if (q.isNotEmpty) {
        final inTitle = item.displayTitle.toLowerCase().contains(q) ||
            item.group.name.toLowerCase().contains(q) ||
            item.group.description.toLowerCase().contains(q);
        final inExpense =
            (item.latestExpenseTitle ?? '').toLowerCase().contains(q);
        final inMembers = item.members.any(
          (m) => m.displayName.toLowerCase().contains(q),
        );
        if (!inTitle && !inExpense && !inMembers) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.effectiveActivityAt.compareTo(a.effectiveActivityAt));
  }

  @override
  GroupDetailData getGroupDetail(String groupId) {
    _requireActor();
    final detail = _detailsByGroupId[groupId];
    if (detail == null) {
      throw AppException(AppErrorCode.notFound, 'Group not found.');
    }
    return detail;
  }

  @override
  Expense getExpenseDetail(String groupId, String expenseId) {
    final detail = getGroupDetail(groupId);
    for (final exp in detail.expenses) {
      if (exp.id == expenseId && !exp.isDeleted) return exp;
    }
    throw AppException(AppErrorCode.notFound, 'Expense not found.');
  }

  @override
  Future<Group> createGroup({
    required String name,
    required GroupType type,
    required String emoji,
    GroupKind kind = GroupKind.group,
    String description = '',
    String? startsOn,
    String? endsOn,
    List<String> memberUserIds = const [],
    List<GuestMemberInput> guestMembers = const [],
    List<String> placeholderMemberNames = const [],
  }) async {
    _requireActor();
    final cleanName = name.trim();
    if (kind == GroupKind.group &&
        (cleanName.isEmpty || cleanName.length > 60)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Group name must be 1–60 characters.',
        field: 'name',
      );
    }
    if (kind == GroupKind.direct &&
        (memberUserIds.length + guestMembers.length != 1 ||
            placeholderMemberNames.isNotEmpty)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Select 1 friend or enter their mobile number to start a 1-to-1 split.',
        field: 'memberUserIds',
      );
    }

    final res = await _client.postJson(
      '/api/v1/groups',
      body: {
        'kind': kind.name,
        if (cleanName.isNotEmpty) 'name': cleanName,
        'type': type.name,
        if (emoji.trim().isNotEmpty) 'emoji': emoji.trim(),
        'description': description.trim(),
        if (startsOn != null && startsOn.trim().isNotEmpty)
          'startsOn': startsOn.trim(),
        if (endsOn != null && endsOn.trim().isNotEmpty)
          'endsOn': endsOn.trim(),
        'memberUserIds': memberUserIds,
        if (guestMembers.isNotEmpty)
          'guestMembers': guestMembers
              .map((g) => {'name': g.name.trim(), 'phone': g.phone.trim()})
              .toList(),
        'placeholderMemberNames': placeholderMemberNames
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
      },
    );
    final detailDto = res['data'] as Map<String, dynamic>;
    final createdGroup =
        _groupFromDto(detailDto['group'] as Map<String, dynamic>);
    await _hydrateGroupDetail(createdGroup.id);
    return createdGroup;
  }

  @override
  Future<PhoneLookupResult> lookupPhoneParticipant(String rawPhone) async {
    _requireActor();
    final normalized = PhoneUtils.normalize(rawPhone, field: 'phone');
    final res = await _client.getJson(
      '/api/v1/users/search',
      query: {'phone': normalized},
    );
    final data = res['data'] as Map<String, dynamic>? ?? const {};
    final savedContactName = data['savedContactName'] as String?;
    final userJson = data['user'] as Map<String, dynamic>?;
    final guestJson = data['guest'] as Map<String, dynamic>?;
    return PhoneLookupResult(
      user: (data['found'] == true && userJson != null)
          ? FoundUserSummary(
              id: userJson['id'] as String,
              name: userJson['name'] as String,
              isSelf: (data['isSelf'] as bool?) ?? false,
              savedContactName: savedContactName,
            )
          : null,
      guest: guestJson != null
          ? FoundGuestSummary(
              id: guestJson['id'] as String,
              defaultName: guestJson['defaultName'] as String,
              phoneMasked: (guestJson['phoneMasked'] as String?) ?? '',
            )
          : null,
      savedContactName: savedContactName,
    );
  }

  @override
  Future<FoundUserSummary?> searchUserByPhone(String rawPhone) async {
    final lookup = await lookupPhoneParticipant(rawPhone);
    return lookup.user;
  }

  @override
  Future<GroupMember> addRegisteredMember({
    required String groupId,
    required String userId,
    String? customName,
  }) async {
    _requireActor();
    final res = await _client.postJson(
      '/api/v1/groups/$groupId/members',
      body: {
        'userId': userId,
        if (customName != null && customName.trim().isNotEmpty)
          'customName': customName.trim(),
      },
    );
    final added = _memberFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return added;
  }

  @override
  Future<GroupMember> addGuestMember({
    required String groupId,
    required String name,
    required String phone,
  }) async {
    _requireActor();
    final res = await _client.postJson(
      '/api/v1/groups/$groupId/members',
      body: {
        'name': name.trim(),
        'phone': phone.trim(),
      },
    );
    final added = _memberFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return added;
  }

  @override
  Future<GroupMember> updateMemberContactName({
    required String groupId,
    required String memberId,
    required String name,
  }) async {
    _requireActor();
    final res = await _client.putJson(
      '/api/v1/groups/$groupId/members/$memberId/contact-name',
      body: {'name': name.trim()},
    );
    final updated = _memberFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return updated;
  }

  @override
  Future<Group> updateGroup({
    required String groupId,
    required String name,
    required GroupType type,
    required String emoji,
    String description = '',
    String? startsOn,
    String? endsOn,
  }) async {
    _requireActor();
    final res = await _client.patchJson(
      '/api/v1/groups/$groupId',
      body: {
        'name': name.trim(),
        'type': type.name,
        'emoji': emoji.trim(),
        'description': description.trim(),
        'startsOn':
            (startsOn != null && startsOn.trim().isNotEmpty) ? startsOn.trim() : null,
        'endsOn':
            (endsOn != null && endsOn.trim().isNotEmpty) ? endsOn.trim() : null,
      },
    );
    final updated = _groupFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return updated;
  }

  @override
  Future<Group> setArchived(String groupId, {required bool archived}) async {
    _requireActor();
    final res = await _client.postJson(
      '/api/v1/groups/$groupId/archive',
      body: {'archived': archived},
    );
    final updated = _groupFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return updated;
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    _requireActor();
    await _client.deleteJson('/api/v1/groups/$groupId');
    _detailsByGroupId.remove(groupId);
    _groupList.removeWhere((g) => g.group.id == groupId);
    _removeGroupFromCache(groupId);
  }

  @override
  Future<GroupMember> addPlaceholderMember({
    required String groupId,
    required String name,
  }) async {
    _requireActor();
    final res = await _client.postJson(
      '/api/v1/groups/$groupId/members',
      body: {'name': name.trim()},
    );
    final added = _memberFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return added;
  }

  @override
  Future<GroupMember> changeMemberRole({
    required String groupId,
    required String memberId,
    required MemberRole newRole,
  }) async {
    _requireActor();
    final res = await _client.patchJson(
      '/api/v1/groups/$groupId/members/$memberId',
      body: {'role': newRole.name},
    );
    final updated = _memberFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return updated;
  }

  @override
  Future<void> removeMember({
    required String groupId,
    required String memberId,
  }) async {
    _requireActor();
    await _client.deleteJson('/api/v1/groups/$groupId/members/$memberId');
    await _hydrateGroupDetail(groupId);
  }

  @override
  Future<void> leaveGroup(String groupId) async {
    _requireActor();
    await _client.postJson('/api/v1/groups/$groupId/leave');
    _detailsByGroupId.remove(groupId);
    _groupList.removeWhere((g) => g.group.id == groupId);
    _removeGroupFromCache(groupId);
  }

  @override
  Future<void> transferOwnership({
    required String groupId,
    required String toMemberId,
  }) async {
    _requireActor();
    await _client.postJson(
      '/api/v1/groups/$groupId/transfer-ownership',
      body: {'toMemberId': toMemberId},
    );
    await _hydrateGroupDetail(groupId);
  }

  @override
  Future<CreatedInviteResult> createInvite({
    required String groupId,
    required int expiryDays,
    bool singleUse = false,
    String? claimMemberId,
  }) async {
    _requireActor();
    final res = await _client.postJson(
      '/api/v1/groups/$groupId/invites',
      body: {
        'expiryDays': expiryDays,
        'singleUse': singleUse,
        'claimMemberId': ?claimMemberId,
      },
    );
    final data = res['data'] as Map<String, dynamic>;
    final invite = _inviteFromDto(data['invite'] as Map<String, dynamic>);
    final rawToken = data['rawToken'] as String;
    await _hydrateGroupDetail(groupId);
    return CreatedInviteResult(invite: invite, rawToken: rawToken);
  }

  @override
  Future<void> revokeInvite({
    required String groupId,
    required String inviteId,
  }) async {
    _requireActor();
    await _client.deleteJson('/api/v1/groups/$groupId/invites/$inviteId');
    await _hydrateGroupDetail(groupId);
  }

  @override
  InvitePreview previewInvite(String rawToken) {
    final cached = _invitePreviews[rawToken.trim()];
    if (cached == null) {
      throw AppException(AppErrorCode.notFound, 'Invitation preview not loaded.');
    }
    return cached;
  }

  @override
  Future<InvitePreview> fetchInvitePreview(String rawToken) async {
    final token = rawToken.trim();
    final encoded = Uri.encodeComponent(token);
    final res = await _client.getJson('/api/v1/invites/$encoded');
    final preview =
        _invitePreviewFromDto(res['data'] as Map<String, dynamic>);
    _invitePreviews[token] = preview;
    return preview;
  }

  @override
  Future<String> acceptInvite({
    required String rawToken,
    String? claimMemberId,
  }) async {
    _requireActor();
    final token = rawToken.trim();
    final encoded = Uri.encodeComponent(token);
    final res = await _client.postJson(
      '/api/v1/invites/$encoded/accept',
      body: {
        'claimMemberId': ?claimMemberId,
      },
    );
    final data = res['data'] as Map<String, dynamic>;
    final groupId = data['groupId'] as String;
    _onClearPendingInvite?.call();
    _invitePreviews.remove(token);
    await _hydrateGroupDetail(groupId);
    return groupId;
  }

  @override
  Future<Expense> createExpense({
    required String groupId,
    required String title,
    required int totalPaise,
    required SplitType splitType,
    required String categoryId,
    required String expenseDate,
    String note = '',
    required List<ExpensePayer> payers,
    required List<SplitParticipantInput> splitInputs,
    required String idempotencyKey,
  }) async {
    _requireActor();
    CalendarDate.validate(expenseDate, field: 'expenseDate');
    final res = await _client.postJson(
      '/api/v1/groups/$groupId/expenses',
      headers: {'Idempotency-Key': idempotencyKey},
      body: {
        'title': title.trim(),
        'totalPaise': totalPaise,
        'splitType': splitType.name,
        'categoryId': categoryId,
        'expenseDate': expenseDate,
        'note': note.trim(),
        'payers': _encodePayers(payers),
        'splits': _encodeSplits(splitInputs),
      },
    );
    final created = _expenseFromDto(
      res['data'] as Map<String, dynamic>,
      idempotencyKey: idempotencyKey,
    );
    await _hydrateGroupDetail(groupId);
    return created;
  }

  @override
  Future<Expense> updateExpense({
    required String groupId,
    required String expenseId,
    required int expectedVersion,
    required String title,
    required int totalPaise,
    required SplitType splitType,
    required String categoryId,
    required String expenseDate,
    String note = '',
    required List<ExpensePayer> payers,
    required List<SplitParticipantInput> splitInputs,
  }) async {
    _requireActor();
    CalendarDate.validate(expenseDate, field: 'expenseDate');
    try {
      final res = await _client.patchJson(
        '/api/v1/groups/$groupId/expenses/$expenseId',
        body: {
          'expectedVersion': expectedVersion,
          'title': title.trim(),
          'totalPaise': totalPaise,
          'splitType': splitType.name,
          'categoryId': categoryId,
          'expenseDate': expenseDate,
          'note': note.trim(),
          'payers': _encodePayers(payers),
          'splits': _encodeSplits(splitInputs),
        },
      );
      final updated = _expenseFromDto(res['data'] as Map<String, dynamic>);
      await _hydrateGroupDetail(groupId);
      return updated;
    } on AppException catch (e) {
      if (e.code == AppErrorCode.versionConflict) {
        try {
          await _hydrateGroupDetail(groupId);
        } catch (_) {}
      }
      rethrow;
    }
  }

  static List<Map<String, dynamic>> _encodePayers(
    List<ExpensePayer> payers,
  ) {
    return payers
        .map((p) => {'memberId': p.memberId, 'paidPaise': p.paidPaise})
        .toList();
  }

  static List<Map<String, dynamic>> _encodeSplits(
    List<SplitParticipantInput> splitInputs,
  ) {
    return splitInputs
        .map(
          (s) => {
            'memberId': s.memberId,
            'exactPaise': ?s.exactPaise,
            'percentBp': ?s.percentBp,
            'shares': ?s.shares,
          },
        )
        .toList();
  }

  @override
  Future<void> softDeleteExpense({
    required String groupId,
    required String expenseId,
  }) async {
    _requireActor();
    await _client.deleteJson('/api/v1/groups/$groupId/expenses/$expenseId');
    await _hydrateGroupDetail(groupId);
  }

  @override
  Future<void> restoreExpense({
    required String groupId,
    required String expenseId,
  }) async {
    _requireActor();
    await _client.postJson('/api/v1/groups/$groupId/expenses/$expenseId/restore');
    await _hydrateGroupDetail(groupId);
  }

  @override
  Future<Settlement> recordSettlement({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required int amountPaise,
    required String settledOn,
    String note = '',
    required String idempotencyKey,
  }) async {
    _requireActor();
    if (amountPaise < Money.minPaise || amountPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount must be positive.',
        field: 'amountPaise',
      );
    }
    CalendarDate.validate(settledOn, field: 'settledOn');

    final res = await _client.postJson(
      '/api/v1/groups/$groupId/settlements',
      headers: {'Idempotency-Key': idempotencyKey},
      body: {
        'fromMemberId': fromMemberId,
        'toMemberId': toMemberId,
        'amountPaise': amountPaise,
        'settledOn': settledOn,
        'note': note.trim(),
      },
    );
    final created = _settlementFromDto(
      res['data'] as Map<String, dynamic>,
      idempotencyKey: idempotencyKey,
    );
    await _hydrateGroupDetail(groupId);
    return created;
  }

  @override
  Future<Settlement> confirmSettlement({
    required String groupId,
    required String settlementId,
  }) async {
    _requireActor();
    final res = await _client.postJson(
      '/api/v1/groups/$groupId/settlements/$settlementId/confirm',
    );
    final updated = _settlementFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return updated;
  }

  @override
  Future<Settlement> rejectSettlement({
    required String groupId,
    required String settlementId,
    String? note,
  }) async {
    _requireActor();
    final res = await _client.postJson(
      '/api/v1/groups/$groupId/settlements/$settlementId/reject',
      body: {
        if (note != null && note.trim().isNotEmpty) 'reason': note.trim(),
      },
    );
    final updated = _settlementFromDto(res['data'] as Map<String, dynamic>);
    await _hydrateGroupDetail(groupId);
    return updated;
  }

  @override
  Future<void> deleteSettlement({
    required String groupId,
    required String settlementId,
  }) async {
    _requireActor();
    await _client.deleteJson('/api/v1/groups/$groupId/settlements/$settlementId');
    await _hydrateGroupDetail(groupId);
  }

  @override
  Future<void> sendPaymentReminder({
    required String groupId,
    required String debtorMemberId,
    required int amountPaise,
  }) async {
    _requireActor();
    await _client.postJson(
      '/api/v1/groups/$groupId/reminders',
      body: {
        'debtorMemberId': debtorMemberId,
        'amountPaise': amountPaise,
      },
    );
  }

  void _upsertGroupListItemFromDetail(GroupDetailData detail) {
    final callerNet =
        detail.balances.byMemberId(detail.callerMember.id)?.netPaise ?? 0;
    final liveExpenses = detail.expenses.where((e) => !e.isDeleted).toList()
      ..sort((a, b) {
        final d = b.expenseDate.compareTo(a.expenseDate);
        if (d != 0) return d;
        return b.createdAt.compareTo(a.createdAt);
      });
    var latestActivityAt = detail.group.updatedAt;
    for (final e in liveExpenses) {
      if (e.createdAt.isAfter(latestActivityAt)) {
        latestActivityAt = e.createdAt;
      }
    }
    for (final s in detail.settlements) {
      if (s.isDeleted) continue;
      final t = s.updatedAt ?? s.createdAt;
      if (t.isAfter(latestActivityAt)) {
        latestActivityAt = t;
      }
    }
    final item = GroupListItem(
      group: detail.group,
      callerMember: detail.callerMember,
      members: detail.members.where((m) => m.isActive).toList(),
      totalSpentPaise: detail.balances.groupTotalPaise,
      callerNetPaise: callerNet,
      latestExpenseTitle: liveExpenses.isNotEmpty ? liveExpenses.first.title : null,
      latestActivityAt: latestActivityAt,
    );
    final idx = _groupList.indexWhere((g) => g.group.id == detail.group.id);
    if (idx >= 0) {
      _groupList[idx] = item;
    } else {
      _groupList.insert(0, item);
    }
  }

  static GroupListItem _groupListItemFromDto(Map<String, dynamic> json) {
    return GroupListItem(
      group: _groupFromDto(json['group'] as Map<String, dynamic>),
      callerMember: _memberFromDto(json['callerMember'] as Map<String, dynamic>),
      members: (json['members'] as List? ?? const [])
          .map((m) => _memberFromDto(m as Map<String, dynamic>))
          .toList(),
      totalSpentPaise: (json['totalSpentPaise'] as num).toInt(),
      callerNetPaise: (json['callerNetPaise'] as num).toInt(),
      latestExpenseTitle: json['latestExpenseTitle'] as String?,
      latestActivityAt: json['latestActivityAt'] != null
          ? DateTime.parse(json['latestActivityAt'] as String).toUtc()
          : null,
    );
  }

  static Group _groupFromDto(Map<String, dynamic> json) {
    return Group(
      id: json['id'] as String,
      kind: GroupKind.values.asNameMap()[json['kind'] as String?] ??
          GroupKind.group,
      name: json['name'] as String,
      type: GroupType.values.byName(json['type'] as String),
      emoji: (json['emoji'] as String?) ?? '✨',
      description: (json['description'] as String?) ?? '',
      currency: (json['currency'] as String?) ?? 'INR',
      status: GroupStatus.values.asNameMap()[json['status'] as String?] ??
          GroupStatus.active,
      startsOn: json['startsOn'] as String?,
      endsOn: json['endsOn'] as String?,
      createdById: json['createdById'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deletedAt: json['deletedAt'] != null
          ? DateTime.parse(json['deletedAt'] as String).toUtc()
          : null,
      deletedByName: json['deletedByName'] as String?,
    );
  }

  static GroupMember _memberFromDto(Map<String, dynamic> json) {
    final userId = json['userId'] as String?;
    final displayName = (json['displayName'] as String?) ?? 'Member';
    final isGuest = (json['isGuest'] as bool?) ?? false;
    final guestPhoneMasked = json['guestPhoneMasked'] as String?;
    final hasCustomName = (json['hasCustomName'] as bool?) ?? false;
    return GroupMember(
      id: json['id'] as String,
      groupId: json['groupId'] as String,
      userId: userId,
      guestPhoneMasked: guestPhoneMasked,
      isGuestFlag: isGuest,
      hasCustomName: hasCustomName,
      placeholderName: (userId == null && !isGuest) ? displayName : null,
      displayNameSnapshot: displayName,
      role: MemberRole.values.byName(json['role'] as String),
      status: MemberStatus.values.byName(json['status'] as String),
      joinedAt: DateTime.parse(json['joinedAt'] as String).toUtc(),
      leftAt: json['leftAt'] != null
          ? DateTime.parse(json['leftAt'] as String).toUtc()
          : null,
    );
  }

  static GroupBalancesSummary _balancesFromDto(
    Map<String, dynamic> json,
    Map<String, GroupMember> membersById,
  ) {
    final rawMembers = json['members'] as List? ?? const [];
    final balances = <MemberBalance>[];
    for (final raw in rawMembers) {
      final m = raw as Map<String, dynamic>;
      final memberId = m['memberId'] as String;
      final member = membersById[memberId];
      if (member == null) continue;
      balances.add(
        MemberBalance(
          member: member,
          paidPaise: (m['paidPaise'] as num).toInt(),
          owedPaise: (m['owedPaise'] as num).toInt(),
          outSettlementPaise: (m['outSettlementPaise'] as num).toInt(),
          inSettlementPaise: (m['inSettlementPaise'] as num).toInt(),
          netPaise: (m['netPaise'] as num).toInt(),
          contributionPercent: (m['contributionPercent'] as num).toDouble(),
        ),
      );
    }

    return GroupBalancesSummary(
      groupTotalPaise: (json['groupTotalPaise'] as num).toInt(),
      outstandingPaise: (json['outstandingPaise'] as num).toInt(),
      members: balances,
    );
  }

  static Expense _expenseFromDto(
    Map<String, dynamic> json, {
    String idempotencyKey = '',
  }) {
    final rawPayers = json['payers'] as List? ?? const [];
    final rawSplits = json['splits'] as List? ?? const [];
    final rawEditHistory = json['editHistory'] as List? ?? const [];
    return Expense(
      id: json['id'] as String,
      groupId: json['groupId'] as String,
      title: json['title'] as String,
      totalPaise: (json['totalPaise'] as num).toInt(),
      splitType: SplitType.values.byName(json['splitType'] as String),
      categoryId: json['categoryId'] as String,
      expenseDate: json['expenseDate'] as String,
      note: (json['note'] as String?) ?? '',
      createdById: json['createdById'] as String,
      updatedById: json['updatedById'] as String?,
      version: (json['version'] as num).toInt(),
      idempotencyKey: idempotencyKey,
      payers: rawPayers
          .map((p) => ExpensePayer.fromJson(Map<String, dynamic>.from(p as Map)))
          .toList(),
      splits: rawSplits
          .map((s) => ExpenseSplit.fromJson(Map<String, dynamic>.from(s as Map)))
          .toList(),
      editHistory: rawEditHistory
          .map(
            (e) => ExpenseEditEntry.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deletedAt: json['deletedAt'] != null
          ? DateTime.parse(json['deletedAt'] as String).toUtc()
          : null,
    );
  }

  static Settlement _settlementFromDto(
    Map<String, dynamic> json, {
    String idempotencyKey = '',
  }) {
    return Settlement(
      id: json['id'] as String,
      groupId: json['groupId'] as String,
      fromMemberId: json['fromMemberId'] as String,
      toMemberId: json['toMemberId'] as String,
      fromUserId: json['fromUserId'] as String?,
      toUserId: json['toUserId'] as String?,
      amountPaise: (json['amountPaise'] as num).toInt(),
      note: (json['note'] as String?) ?? '',
      rejectionReason: json['rejectionReason'] as String?,
      settledOn: json['settledOn'] as String,
      status: Settlement.parseStatus(json['status']),
      requestedByMemberId: json['requestedByMemberId'] as String?,
      respondedByMemberId: json['respondedByMemberId'] as String?,
      respondedAt: json['respondedAt'] != null
          ? DateTime.parse(json['respondedAt'] as String).toUtc()
          : null,
      createdById: json['createdById'] as String,
      idempotencyKey: idempotencyKey,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String).toUtc()
          : null,
      deletedAt: json['deletedAt'] != null
          ? DateTime.parse(json['deletedAt'] as String).toUtc()
          : null,
    );
  }

  static GroupInvite _inviteFromDto(Map<String, dynamic> json) {
    return GroupInvite(
      id: json['id'] as String,
      groupId: json['groupId'] as String,
      tokenHash: (json['tokenHash'] as String?) ?? '',
      createdById: json['createdById'] as String,
      claimMemberId: json['claimMemberId'] as String?,
      expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
      maxUses: (json['maxUses'] as num?)?.toInt(),
      useCount: (json['useCount'] as num).toInt(),
      revokedAt: json['revokedAt'] != null
          ? DateTime.parse(json['revokedAt'] as String).toUtc()
          : null,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
    );
  }

  static InvitePreview _invitePreviewFromDto(Map<String, dynamic> json) {
    final groupId = json['groupId'] as String;
    final now = DateTime.now().toUtc();
    final rawPlaceholders = json['unclaimedPlaceholders'] as List? ?? const [];
    final placeholders = rawPlaceholders.map((p) {
      final m = p as Map<String, dynamic>;
      final name = (m['displayName'] as String?) ?? 'Member';
      return GroupMember(
        id: m['id'] as String,
        groupId: groupId,
        userId: null,
        placeholderName: name,
        displayNameSnapshot: name,
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now,
      );
    }).toList();

    return InvitePreview(
      inviteId: json['inviteId'] as String,
      groupId: groupId,
      groupName: json['groupName'] as String,
      groupEmoji: (json['groupEmoji'] as String?) ?? '✨',
      inviterName: (json['inviterName'] as String?) ?? 'Group admin',
      activeMemberCount: (json['activeMemberCount'] as num).toInt(),
      expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
      isExpired: (json['isExpired'] as bool?) ?? false,
      isRevoked: (json['isRevoked'] as bool?) ?? false,
      isUsedUp: (json['isUsedUp'] as bool?) ?? false,
      isAlreadyMember: (json['isAlreadyMember'] as bool?) ?? false,
      claimMemberName: json['claimMemberName'] as String?,
      unclaimedPlaceholders: placeholders,
    );
  }

  static const Map<String, GroupActivityAction> _actionMap = {
    'group_created': GroupActivityAction.groupCreated,
    'group_updated': GroupActivityAction.groupUpdated,
    'group_archived': GroupActivityAction.groupArchived,
    'group_unarchived': GroupActivityAction.groupUnarchived,
    'group_deleted': GroupActivityAction.groupDeleted,
    'expense_added': GroupActivityAction.expenseAdded,
    'expense_updated': GroupActivityAction.expenseUpdated,
    'expense_deleted': GroupActivityAction.expenseDeleted,
    'settlement_requested': GroupActivityAction.settlementRequested,
    'settlement_confirmed': GroupActivityAction.settlementConfirmed,
    'settlement_rejected': GroupActivityAction.settlementRejected,
    'settlement_recorded': GroupActivityAction.settlementRecorded,
    'settlement_deleted': GroupActivityAction.settlementDeleted,
    'member_added': GroupActivityAction.memberAdded,
    'member_joined': GroupActivityAction.memberJoined,
    'member_left': GroupActivityAction.memberLeft,
    'member_removed': GroupActivityAction.memberRemoved,
    'member_role_changed': GroupActivityAction.memberRoleChanged,
    'ownership_transferred': GroupActivityAction.ownershipTransferred,
    'invite_created': GroupActivityAction.inviteCreated,
    'invite_revoked': GroupActivityAction.inviteRevoked,
  };

  static GroupActivity _activityFromDto(Map<String, dynamic> json) {
    final rawAction = json['action'] as String;
    final action = _actionMap[rawAction] ??
        GroupActivityAction.values.firstWhere(
          (a) => a.name == rawAction,
          orElse: () => GroupActivityAction.groupUpdated,
        );
    return GroupActivity(
      id: json['id'] as String,
      groupId: json['groupId'] as String,
      actorMemberId: json['actorMemberId'] as String,
      action: action,
      entityType: json['entityType'] as String,
      entityId: json['entityId'] as String,
      summary: json['summary'] as String,
      metadata: json['metadata'] is Map
          ? Map<String, dynamic>.from(json['metadata'] as Map)
          : null,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
    );
  }
}
