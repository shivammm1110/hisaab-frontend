import 'dart:math';

import '../domain/balance_calculator.dart';
import '../domain/dates.dart';
import '../domain/errors.dart';
import '../domain/models.dart';
import '../domain/money.dart';
import '../domain/password_policy.dart';
import '../domain/phone.dart';
import '../domain/settlement_planner.dart';
import '../domain/split_calculator.dart';
import 'local_database.dart';
import 'repositories.dart';

class LocalGroupRepository implements GroupRepository {
  LocalGroupRepository(this._db);

  final LocalHisaabDatabase _db;
  static final _rng = Random.secure();

  @override
  List<GroupListItem> listGroups({
    GroupStatus? status,
    GroupKind? kind,
    String? search,
  }) {
    final actor = _db.requireUser();
    final q = search?.trim().toLowerCase() ?? '';
    final items = <GroupListItem>[];

    for (final g in _db.groups) {
      if (status != null && g.status != status) continue;

      GroupMember? caller;
      final groupMembers = <GroupMember>[];
      for (final m in _db.groupMembers) {
        if (m.groupId == g.id) {
          groupMembers.add(m);
          if (m.userId == actor.id && m.status == MemberStatus.active) {
            caller = m;
          }
        }
      }
      if (caller == null) continue;
      if (g.isDeleted && caller.role == MemberRole.owner) continue;

      final mappedGroupMembers = groupMembers
          .map((m) => _db.mapMemberForViewer(m, actor.id))
          .toList();
      final mappedCaller = _db.mapMemberForViewer(caller, actor.id);

      final liveExpenses = _db.expenses
          .where((e) => e.groupId == g.id && !e.isDeleted)
          .toList()
        ..sort((a, b) {
          final d = b.expenseDate.compareTo(a.expenseDate);
          if (d != 0) return d;
          return b.createdAt.compareTo(a.createdAt);
        });
      final liveSettlements = _db.settlements
          .where((s) => s.groupId == g.id && !s.isDeleted)
          .toList();

      var latestActivityAt = g.updatedAt;
      for (final e in liveExpenses) {
        if (e.createdAt.isAfter(latestActivityAt)) {
          latestActivityAt = e.createdAt;
        }
      }
      for (final s in liveSettlements) {
        final t = s.updatedAt ?? s.createdAt;
        if (t.isAfter(latestActivityAt)) {
          latestActivityAt = t;
        }
      }

      final orderedActive = SplitCalculator.orderMembers(
        mappedGroupMembers.where((m) => m.isActive),
      );
      final latestExpenseTitle =
          liveExpenses.isNotEmpty ? liveExpenses.first.title : null;

      final balances = BalanceCalculator.compute(
        members: mappedGroupMembers,
        expenses: liveExpenses,
        settlements: liveSettlements,
      );
      final callerBalance = balances.byMemberId(mappedCaller.id);

      final item = GroupListItem(
        group: g,
        callerMember: mappedCaller,
        members: orderedActive,
        totalSpentPaise: balances.groupTotalPaise,
        callerNetPaise: callerBalance?.netPaise ?? 0,
        latestExpenseTitle: latestExpenseTitle,
        latestActivityAt: latestActivityAt,
      );

      if (kind == GroupKind.direct && !item.isOneToOne) continue;
      if (kind == GroupKind.group && item.isOneToOne) continue;

      if (q.isNotEmpty) {
        final inTitle = item.displayTitle.toLowerCase().contains(q) ||
            g.name.toLowerCase().contains(q) ||
            g.description.toLowerCase().contains(q);
        final inExpense = (latestExpenseTitle ?? '').toLowerCase().contains(q);
        final inMembers = orderedActive.any(
          (m) => m.displayName.toLowerCase().contains(q),
        );
        if (!inTitle && !inExpense && !inMembers) continue;
      }

      items.add(item);
    }

    items.sort((a, b) => b.effectiveActivityAt.compareTo(a.effectiveActivityAt));
    return items;
  }

  @override
  GroupDetailData getGroupDetail(String groupId) {
    final access = _db.requireActiveGroupMember(groupId, allowDeleted: true);
    final actorId = _db.requireUser().id;
    final allMembers = SplitCalculator.orderMembers(
      _db.groupMembers
          .where((m) => m.groupId == groupId)
          .map((m) => _db.mapMemberForViewer(m, actorId)),
    );
    final liveExpenses = _db.expenses
        .where((e) => e.groupId == groupId && !e.isDeleted)
        .toList()
      ..sort((a, b) {
        final d = b.expenseDate.compareTo(a.expenseDate);
        if (d != 0) return d;
        return b.createdAt.compareTo(a.createdAt);
      });
    final liveSettlements = _db.settlements
        .where((s) => s.groupId == groupId && !s.isDeleted)
        .toList()
      ..sort((a, b) {
        final d = b.settledOn.compareTo(a.settledOn);
        if (d != 0) return d;
        return b.createdAt.compareTo(a.createdAt);
      });

    final balances = BalanceCalculator.compute(
      members: allMembers,
      expenses: liveExpenses,
      settlements: liveSettlements,
    );
    final plan = SettlementPlanner.buildPlan(balances.members);

    final invites = _db.groupInvites
        .where((i) => i.groupId == groupId && !i.isRevoked)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final activities = _db.groupActivities
        .where((a) => a.groupId == groupId)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return GroupDetailData(
      group: access.group,
      callerMember: _db.mapMemberForViewer(access.member, actorId),
      members: allMembers,
      expenses: liveExpenses,
      settlements: liveSettlements,
      balances: balances,
      settlementPlan: plan,
      invites: invites,
      activities: activities,
    );
  }

  @override
  Expense getExpenseDetail(String groupId, String expenseId) {
    _db.requireActiveGroupMember(groupId, allowDeleted: true);
    for (final e in _db.expenses) {
      if (e.id == expenseId && e.groupId == groupId && !e.isDeleted) {
        return e;
      }
    }
    throw AppException(AppErrorCode.notFound, 'Expense not found.');
  }

  static String _maskPhone(String e164) {
    final clean = e164.trim();
    if (clean.length < 6) return clean;
    final prefix = clean.startsWith('+91') ? clean.substring(3) : clean;
    if (prefix.length < 6) return clean;
    return '${prefix.substring(0, 2)}••••${prefix.substring(prefix.length - 4)}';
  }

  void _upsertUserContactAliasLocal({
    required String ownerUserId,
    String? targetPhone,
    String? targetGuestId,
    String? targetUserId,
    required String customName,
    required DateTime now,
  }) {
    final cleanName = customName.trim();
    bool matches(UserContact c) {
      if (c.ownerUserId != ownerUserId) return false;
      if (targetPhone != null && c.targetPhone == targetPhone) return true;
      if (targetUserId != null && c.targetUserId == targetUserId) return true;
      if (targetGuestId != null && c.targetGuestId == targetGuestId) return true;
      return false;
    }

    if (cleanName.isEmpty) {
      _db.userContacts.removeWhere(matches);
      return;
    }

    final existingIdx = _db.userContacts.indexWhere(matches);
    if (existingIdx >= 0) {
      _db.userContacts[existingIdx] = _db.userContacts[existingIdx].copyWith(
        customName: cleanName,
        targetPhone: targetPhone,
        targetGuestId: targetGuestId,
        targetUserId: targetUserId,
        updatedAt: now,
      );
      return;
    }

    _db.userContacts.add(
      UserContact(
        id: _db.newId('uct'),
        ownerUserId: ownerUserId,
        targetPhone: targetPhone,
        targetGuestId: targetGuestId,
        targetUserId: targetUserId,
        customName: cleanName,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  ({
    UserProfile? user,
    GuestUser? guest,
    String phone,
    String customName,
  }) _resolvePhoneParticipantLocal({
    required UserProfile actor,
    required String name,
    required String rawPhone,
    required DateTime now,
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 50) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Member name must be 1–50 characters.',
        field: 'name',
      );
    }
    final normalizedPhone = PhoneUtils.tryNormalize(rawPhone);
    if (normalizedPhone == null) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter a valid 10-digit mobile number.',
        field: 'phone',
      );
    }
    final actorPhone =
        actor.phone != null ? PhoneUtils.tryNormalize(actor.phone!) : null;
    if (actorPhone != null && actorPhone == normalizedPhone) {
      throw AppException(
        AppErrorCode.validationFailed,
        'You are already a member of this group.',
        field: 'phone',
      );
    }

    final regMatch = _db.users.cast<UserProfile?>().firstWhere(
          (u) => u != null && !u.isDeleted && u.phone == normalizedPhone,
          orElse: () => null,
        );
    if (regMatch != null) {
      return (
        user: regMatch,
        guest: null,
        phone: normalizedPhone,
        customName: cleanName,
      );
    }

    var guest = _db.guestUsers.cast<GuestUser?>().firstWhere(
          (g) => g != null && g.phone == normalizedPhone,
          orElse: () => null,
        );
    if (guest == null) {
      guest = GuestUser(
        id: _db.newId('gst'),
        phone: normalizedPhone,
        defaultName: cleanName,
        createdByUserId: actor.id,
        createdAt: now,
        updatedAt: now,
      );
      _db.guestUsers.add(guest);
    }

    if (guest.linkedUserId != null) {
      final linkedUser = _db.users.cast<UserProfile?>().firstWhere(
            (u) => u != null && !u.isDeleted && u.id == guest!.linkedUserId,
            orElse: () => null,
          );
      if (linkedUser != null) {
        return (
          user: linkedUser,
          guest: null,
          phone: normalizedPhone,
          customName: cleanName,
        );
      }
    }

    return (
      user: null,
      guest: guest,
      phone: normalizedPhone,
      customName: cleanName,
    );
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
    final actor = _db.requireUser();
    final uniqueMemberUserIds =
        memberUserIds.where((id) => id != actor.id).toSet().toList();
    final cleanedPlaceholders = placeholderMemberNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toList();
    final cleanName = name.trim();

    if (kind == GroupKind.direct) {
      if (cleanedPlaceholders.isNotEmpty ||
          uniqueMemberUserIds.length + guestMembers.length != 1) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Select 1 friend or enter their mobile number to start a 1-to-1 split.',
          field: 'memberUserIds',
        );
      }
    } else if (cleanName.isEmpty || cleanName.length > 60) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Group name must be 1–60 characters.',
        field: 'name',
      );
    }
    if (startsOn != null && startsOn.isNotEmpty) {
      CalendarDate.validate(startsOn, field: 'startsOn');
    }
    if (endsOn != null && endsOn.isNotEmpty) {
      CalendarDate.validate(endsOn, field: 'endsOn');
      if (startsOn != null &&
          startsOn.isNotEmpty &&
          endsOn.compareTo(startsOn) < 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          'End date cannot be before start date.',
          field: 'endsOn',
        );
      }
    }

    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final orderedRegistered = <UserProfile>[];
      final seenRegIds = <String>{};
      for (final uid in uniqueMemberUserIds) {
        final match = _db.users.cast<UserProfile?>().firstWhere(
              (u) => u != null && u.id == uid && !u.isDeleted,
              orElse: () => null,
            );
        if (match == null) {
          throw AppException(
            AppErrorCode.validationFailed,
            'Selected user not found.',
            field: 'memberUserIds',
          );
        }
        if (seenRegIds.add(match.id)) {
          orderedRegistered.add(match);
        }
      }

      final seenGuestIds = <String>{};
      final resolvedGuests = <({GuestUser guest, String phone, String customName})>[];
      final customAliases = <({
        String? phone,
        String? guestId,
        String? userId,
        String customName,
      })>[];

      for (final g in guestMembers) {
        final res = _resolvePhoneParticipantLocal(
          actor: actor,
          name: g.name,
          rawPhone: g.phone,
          now: now,
        );
        if (res.user != null) {
          if (seenRegIds.add(res.user!.id)) {
            orderedRegistered.add(res.user!);
          }
          if (res.customName.isNotEmpty && res.customName != res.user!.name) {
            customAliases.add((
              phone: res.phone,
              guestId: null,
              userId: res.user!.id,
              customName: res.customName,
            ));
          }
        } else {
          final guest = res.guest!;
          if (seenGuestIds.add(guest.id)) {
            resolvedGuests.add((
              guest: guest,
              phone: res.phone,
              customName: res.customName,
            ));
          }
          customAliases.add((
            phone: res.phone,
            guestId: guest.id,
            userId: null,
            customName: res.customName,
          ));
        }
      }

      if (kind == GroupKind.direct) {
        final friendUserId =
            orderedRegistered.length == 1 ? orderedRegistered.first.id : null;
        final friendGuestId =
            orderedRegistered.isEmpty && resolvedGuests.length == 1
                ? resolvedGuests.first.guest.id
                : null;
        for (var i = 0; i < _db.groups.length; i++) {
          final existing = _db.groups[i];
          if (existing.isDeleted || !existing.isDirect) continue;
          final hasActor = _db.groupMembers.any(
            (m) =>
                m.groupId == existing.id &&
                m.userId == actor.id &&
                m.isActive,
          );
          final hasPeer = friendUserId != null
              ? _db.groupMembers.any(
                  (m) =>
                      m.groupId == existing.id &&
                      m.userId == friendUserId &&
                      m.isActive,
                )
              : friendGuestId != null &&
                  _db.groupMembers.any(
                    (m) =>
                        m.groupId == existing.id &&
                        m.guestUserId == friendGuestId &&
                        m.isActive,
                  );
          if (hasActor && hasPeer) {
            for (final alias in customAliases) {
              _upsertUserContactAliasLocal(
                ownerUserId: actor.id,
                targetPhone: alias.phone,
                targetGuestId: alias.guestId,
                targetUserId: alias.userId,
                customName: alias.customName,
                now: now,
              );
            }
            if (existing.isArchived) {
              final reactivated = existing.copyWith(
                status: GroupStatus.active,
                updatedAt: now,
              );
              _db.groups[i] = reactivated;
              return reactivated;
            }
            return existing;
          }
        }
      }

      final groupId = _db.newId('grp');
      String peerDisplayName = 'Friend';
      if (orderedRegistered.isNotEmpty) {
        final firstReg = orderedRegistered.first;
        final alias = customAliases.cast<({
          String? phone,
          String? guestId,
          String? userId,
          String customName,
        })?>().firstWhere(
          (a) => a?.userId == firstReg.id,
          orElse: () => null,
        );
        peerDisplayName = alias?.customName ?? firstReg.name;
      } else if (resolvedGuests.isNotEmpty) {
        peerDisplayName = resolvedGuests.first.customName;
      }

      final effectiveType = kind == GroupKind.direct ? GroupType.friends : type;
      final resolvedName = kind == GroupKind.direct
          ? (cleanName.isNotEmpty ? cleanName : '${actor.name} & $peerDisplayName')
          : cleanName;

      final group = Group(
        id: groupId,
        kind: kind,
        name: resolvedName,
        type: effectiveType,
        emoji: kind == GroupKind.direct
            ? '💬'
            : (emoji.trim().isEmpty ? effectiveType.defaultEmoji : emoji.trim()),
        description: description.trim(),
        status: GroupStatus.active,
        startsOn: kind == GroupKind.direct || startsOn == null || startsOn.isEmpty
            ? null
            : startsOn,
        endsOn: kind == GroupKind.direct || endsOn == null || endsOn.isEmpty
            ? null
            : endsOn,
        createdById: actor.id,
        createdAt: now,
        updatedAt: now,
      );
      _db.groups.add(group);

      final ownerMember = GroupMember(
        id: _db.newId('gm'),
        groupId: groupId,
        userId: actor.id,
        displayNameSnapshot: actor.name,
        role: MemberRole.owner,
        status: MemberStatus.active,
        joinedAt: now,
      );
      _db.groupMembers.add(ownerMember);

      var offsetMs = 1;
      for (final userMatch in orderedRegistered) {
        final gm = GroupMember(
          id: _db.newId('gm'),
          groupId: groupId,
          userId: userMatch.id,
          displayNameSnapshot: userMatch.name,
          role: MemberRole.member,
          status: MemberStatus.active,
          joinedAt: now.add(Duration(milliseconds: offsetMs++)),
          addedByUserId: actor.id,
        );
        _db.groupMembers.add(gm);
        _db.notifications.add(
          NotificationItem(
            id: _db.newId('ntf'),
            userId: userMatch.id,
            type: NotificationType.memberJoined,
            title: kind == GroupKind.direct
                ? 'New 1-to-1 split'
                : 'Added to ${group.name}',
            body: kind == GroupKind.direct
                ? '${actor.name} started a 1-to-1 split with you.'
                : '${actor.name} added you to this group.',
            groupId: groupId,
            entityType: kind == GroupKind.direct ? 'balances' : 'members',
            entityId: kind == GroupKind.direct ? groupId : gm.id,
            createdAt: now,
          ),
        );
      }

      for (final g in resolvedGuests) {
        _db.groupMembers.add(
          GroupMember(
            id: _db.newId('gm'),
            groupId: groupId,
            userId: null,
            guestUserId: g.guest.id,
            guestPhone: g.phone,
            guestPhoneMasked: _maskPhone(g.phone),
            isGuestFlag: true,
            displayNameSnapshot: g.guest.defaultName,
            role: MemberRole.member,
            status: MemberStatus.active,
            joinedAt: now.add(Duration(milliseconds: offsetMs++)),
            addedByUserId: actor.id,
          ),
        );
      }

      for (final memberName in cleanedPlaceholders) {
        _db.groupMembers.add(
          GroupMember(
            id: _db.newId('gm'),
            groupId: groupId,
            userId: null,
            placeholderName: memberName,
            displayNameSnapshot: memberName,
            role: MemberRole.member,
            status: MemberStatus.active,
            joinedAt: now.add(Duration(milliseconds: offsetMs++)),
            addedByUserId: actor.id,
          ),
        );
      }

      for (final alias in customAliases) {
        _upsertUserContactAliasLocal(
          ownerUserId: actor.id,
          targetPhone: alias.phone,
          targetGuestId: alias.guestId,
          targetUserId: alias.userId,
          customName: alias.customName,
          now: now,
        );
      }

      _appendActivity(
        groupId: groupId,
        actorMemberId: ownerMember.id,
        action: GroupActivityAction.groupCreated,
        entityType: 'group',
        entityId: groupId,
        summary: kind == GroupKind.direct
            ? '${actor.name} started a 1-to-1 split with $peerDisplayName'
            : '${actor.name} created ${group.name}',
        now: now,
      );
      return group;
    });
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
    final access = _db.requireActiveGroupMember(groupId);
    _requireAdminOrOwner(access.member);
    _requireMultiPersonGroup(access.group);

    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 60) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Group name must be 1–60 characters.',
        field: 'name',
      );
    }
    if (startsOn != null && startsOn.isNotEmpty) {
      CalendarDate.validate(startsOn, field: 'startsOn');
    }
    if (endsOn != null && endsOn.isNotEmpty) {
      CalendarDate.validate(endsOn, field: 'endsOn');
      if (startsOn != null &&
          startsOn.isNotEmpty &&
          endsOn.compareTo(startsOn) < 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          'End date cannot be before start date.',
          field: 'endsOn',
        );
      }
    }

    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final idx = _db.groups.indexWhere((g) => g.id == groupId);
      final updated = access.group.copyWith(
        name: cleanName,
        type: type,
        emoji: emoji.trim().isEmpty ? type.defaultEmoji : emoji.trim(),
        description: description.trim(),
        startsOn: (startsOn == null || startsOn.isEmpty) ? null : startsOn,
        clearStartsOn: startsOn == null || startsOn.isEmpty,
        endsOn: (endsOn == null || endsOn.isEmpty) ? null : endsOn,
        clearEndsOn: endsOn == null || endsOn.isEmpty,
        updatedAt: now,
      );
      _db.groups[idx] = updated;
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.groupUpdated,
        entityType: 'group',
        entityId: groupId,
        summary: '${access.member.displayName} updated group details',
        now: now,
      );
      return updated;
    });
  }

  @override
  Future<Group> setArchived(String groupId, {required bool archived}) async {
    final access = _db.requireActiveGroupMember(groupId);
    _requireAdminOrOwner(access.member);

    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final idx = _db.groups.indexWhere((g) => g.id == groupId);
      final updated = access.group.copyWith(
        status: archived ? GroupStatus.archived : GroupStatus.active,
        updatedAt: now,
      );
      _db.groups[idx] = updated;
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: archived
            ? GroupActivityAction.groupArchived
            : GroupActivityAction.groupUnarchived,
        entityType: 'group',
        entityId: groupId,
        summary: archived
            ? '${access.member.displayName} archived the group'
            : '${access.member.displayName} unarchived the group',
        now: now,
      );
      return updated;
    });
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    final access = _db.requireActiveGroupMember(groupId);
    if (access.member.role != MemberRole.owner) {
      throw AppException(
        AppErrorCode.forbidden,
        'Only the group owner can delete this group.',
      );
    }

    await _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final idx = _db.groups.indexWhere((g) => g.id == groupId);
      _db.groups[idx] = access.group.copyWith(
        status: GroupStatus.deleted,
        deletedAt: now,
        deletedByName: access.member.displayNameSnapshot,
        updatedAt: now,
      );
      _rejectPendingSettlements(
        groupId: groupId,
        respondedByMemberId: access.member.id,
        now: now,
      );
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.groupDeleted,
        entityType: 'group',
        entityId: groupId,
        summary: access.group.isDirect
            ? '${access.member.displayNameSnapshot} deleted the 1-to-1 split'
            : '${access.member.displayNameSnapshot} deleted the group',
        now: now,
      );
      _db.notifications.removeWhere(
        (n) =>
            n.groupId == groupId ||
            n.metadata?['groupId'] == groupId ||
            n.metadata?['removedFromGroupId'] == groupId,
      );
    });
  }

  void _rejectPendingSettlements({
    required String groupId,
    required String respondedByMemberId,
    required DateTime now,
    String? memberId,
  }) {
    final rejectedIds = <String>{};
    for (var i = 0; i < _db.settlements.length; i++) {
      final s = _db.settlements[i];
      if (s.isDeleted || s.groupId != groupId || !s.isPending) continue;
      if (memberId != null &&
          s.fromMemberId != memberId &&
          s.toMemberId != memberId) {
        continue;
      }
      _db.settlements[i] = s.copyWith(
        status: SettlementStatus.rejected,
        respondedByMemberId: respondedByMemberId,
        respondedAt: now,
        updatedAt: now,
      );
      rejectedIds.add(s.id);
    }

    for (var i = 0; i < _db.notifications.length; i++) {
      final n = _db.notifications[i];
      if (n.type != NotificationType.settlementRequest) continue;
      final matchesGroup = memberId == null && n.groupId == groupId;
      final matchesSettlement =
          n.entityId != null && rejectedIds.contains(n.entityId);
      if (!matchesGroup && !matchesSettlement) continue;

      final nextMeta = Map<String, dynamic>.from(n.metadata ?? const {});
      nextMeta['status'] = SettlementStatus.rejected.name;
      nextMeta['respondedAt'] = now.toIso8601String();
      _db.notifications[i] = n.copyWith(
        readAt: n.readAt ?? now,
        metadata: nextMeta,
      );
    }
  }

  @override
  Future<PhoneLookupResult> lookupPhoneParticipant(String rawPhone) async {
    final actor = _db.requireUser();
    final normalized = PhoneUtils.normalize(rawPhone, field: 'phone');
    String? savedContactName;
    for (final c in _db.userContacts) {
      if (c.ownerUserId == actor.id &&
          c.targetPhone == normalized &&
          c.customName.trim().isNotEmpty) {
        savedContactName = c.customName.trim();
        break;
      }
    }
    for (final u in _db.users) {
      if (!u.isDeleted && u.phone == normalized) {
        for (final c in _db.userContacts) {
          if (c.ownerUserId == actor.id &&
              c.targetUserId == u.id &&
              c.customName.trim().isNotEmpty) {
            savedContactName = c.customName.trim();
            break;
          }
        }
        return PhoneLookupResult(
          user: FoundUserSummary(
            id: u.id,
            name: u.name,
            isSelf: u.id == actor.id,
            savedContactName: savedContactName,
          ),
          savedContactName: savedContactName,
        );
      }
    }
    for (final g in _db.guestUsers) {
      if (g.phone == normalized) {
        for (final c in _db.userContacts) {
          if (c.ownerUserId == actor.id &&
              c.targetGuestId == g.id &&
              c.customName.trim().isNotEmpty) {
            savedContactName = c.customName.trim();
            break;
          }
        }
        return PhoneLookupResult(
          guest: FoundGuestSummary(
            id: g.id,
            defaultName: g.defaultName,
            phoneMasked: _maskPhone(g.phone),
          ),
          savedContactName: savedContactName,
        );
      }
    }
    return PhoneLookupResult(savedContactName: savedContactName);
  }

  @override
  Future<FoundUserSummary?> searchUserByPhone(String rawPhone) async {
    final result = await lookupPhoneParticipant(rawPhone);
    return result.user;
  }

  GroupMember _attachRegisteredMemberLocal({
    required ({Group group, GroupMember member}) access,
    required UserProfile targetUser,
    String? customName,
  }) {
    final groupId = access.group.id;
    final actorId = access.member.userId!;
    final existingIdx = _db.groupMembers.indexWhere(
      (m) => m.groupId == groupId && m.userId == targetUser.id,
    );
    if (existingIdx >= 0 && _db.groupMembers[existingIdx].isActive) {
      throw AppException(
        AppErrorCode.badRequest,
        '${targetUser.name} is already an active member of this group.',
      );
    }

    final activeCount =
        _db.groupMembers.where((m) => m.groupId == groupId && m.isActive).length;
    if (activeCount >= 50) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Groups support up to 50 active members.',
      );
    }

    final now = DateTime.now().toUtc();
    late GroupMember added;
    if (existingIdx >= 0) {
      added = _db.groupMembers[existingIdx].copyWith(
        displayNameSnapshot: targetUser.name,
        status: MemberStatus.active,
        role: MemberRole.member,
        clearLeftAt: true,
      );
      _db.groupMembers[existingIdx] = added;
    } else {
      added = GroupMember(
        id: _db.newId('gm'),
        groupId: groupId,
        userId: targetUser.id,
        displayNameSnapshot: targetUser.name,
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now,
        addedByUserId: actorId,
      );
      _db.groupMembers.add(added);
    }

    final trimmedCustom = customName?.trim() ?? '';
    final normalizedPhone = targetUser.phone != null
        ? PhoneUtils.tryNormalize(targetUser.phone!)
        : null;
    if (trimmedCustom.isNotEmpty && trimmedCustom != targetUser.name) {
      _upsertUserContactAliasLocal(
        ownerUserId: actorId,
        targetPhone: normalizedPhone,
        targetUserId: targetUser.id,
        customName: trimmedCustom,
        now: now,
      );
    }

    _touchGroup(groupId, now);
    _appendActivity(
      groupId: groupId,
      actorMemberId: access.member.id,
      action: GroupActivityAction.memberAdded,
      entityType: 'member',
      entityId: added.id,
      summary: '${access.member.displayName} added ${targetUser.name}',
      now: now,
    );
    return _db.mapMemberForViewer(added, actorId);
  }

  @override
  Future<GroupMember> addRegisteredMember({
    required String groupId,
    required String userId,
    String? customName,
  }) async {
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    _requireAdminOrOwner(access.member);
    _requireMultiPersonGroup(access.group);

    final targetUser = _db.users.cast<UserProfile?>().firstWhere(
          (u) => u != null && u.id == userId && !u.isDeleted,
          orElse: () => null,
        );
    if (targetUser == null) {
      throw AppException(AppErrorCode.notFound, 'User not found.');
    }

    return _db.runTransaction(
      () => _attachRegisteredMemberLocal(
        access: access,
        targetUser: targetUser,
        customName: customName,
      ),
    );
  }

  @override
  Future<GroupMember> addGuestMember({
    required String groupId,
    required String name,
    required String phone,
  }) async {
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    _requireAdminOrOwner(access.member);
    _requireMultiPersonGroup(access.group);
    final actor = _db.requireUser();

    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final res = _resolvePhoneParticipantLocal(
        actor: actor,
        name: name,
        rawPhone: phone,
        now: now,
      );
      if (res.user != null) {
        return _attachRegisteredMemberLocal(
          access: access,
          targetUser: res.user!,
          customName: res.customName,
        );
      }

      final guest = res.guest!;
      final existingIdx = _db.groupMembers.indexWhere(
        (m) =>
            m.groupId == groupId &&
            (m.guestUserId == guest.id || m.guestPhone == res.phone),
      );
      if (existingIdx >= 0 && _db.groupMembers[existingIdx].isActive) {
        throw AppException(
          AppErrorCode.badRequest,
          '${res.customName} is already an active member of this group.',
        );
      }

      final activeCount = _db.groupMembers
          .where((m) => m.groupId == groupId && m.isActive)
          .length;
      if (activeCount >= 50) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Groups support up to 50 active members.',
        );
      }

      late GroupMember added;
      if (existingIdx >= 0) {
        added = _db.groupMembers[existingIdx].copyWith(
          displayNameSnapshot: guest.defaultName,
          guestUserId: guest.id,
          guestPhone: res.phone,
          guestPhoneMasked: _maskPhone(res.phone),
          isGuestFlag: true,
          status: MemberStatus.active,
          role: MemberRole.member,
          clearLeftAt: true,
        );
        _db.groupMembers[existingIdx] = added;
      } else {
        added = GroupMember(
          id: _db.newId('gm'),
          groupId: groupId,
          userId: null,
          guestUserId: guest.id,
          guestPhone: res.phone,
          guestPhoneMasked: _maskPhone(res.phone),
          isGuestFlag: true,
          displayNameSnapshot: guest.defaultName,
          role: MemberRole.member,
          status: MemberStatus.active,
          joinedAt: now,
          addedByUserId: actor.id,
        );
        _db.groupMembers.add(added);
      }

      _upsertUserContactAliasLocal(
        ownerUserId: actor.id,
        targetPhone: res.phone,
        targetGuestId: guest.id,
        targetUserId: null,
        customName: res.customName,
        now: now,
      );

      _touchGroup(groupId, now);
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.memberAdded,
        entityType: 'member',
        entityId: added.id,
        summary: '${access.member.displayName} added ${added.displayNameSnapshot} (guest)',
        now: now,
      );
      return _db.mapMemberForViewer(added, actor.id);
    });
  }

  @override
  Future<GroupMember> updateMemberContactName({
    required String groupId,
    required String memberId,
    required String name,
  }) async {
    _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    final actor = _db.requireUser();
    final cleanName = name.trim();
    if (cleanName.length > 50) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Custom name must be at most 50 characters.',
        field: 'name',
      );
    }

    return _db.runTransaction(() {
      final target = _db.groupMembers.firstWhere(
        (m) => m.id == memberId && m.groupId == groupId && m.isActive,
        orElse: () => throw AppException(AppErrorCode.notFound, 'Member not found.'),
      );
      if (target.userId == actor.id) {
        throw AppException(
          AppErrorCode.badRequest,
          'Update your own profile name in Account Settings instead.',
        );
      }
      String? targetPhone = target.guestPhone;
      if (targetPhone == null && target.userId != null) {
        final regUser = _db.users.cast<UserProfile?>().firstWhere(
              (u) => u != null && !u.isDeleted && u.id == target.userId,
              orElse: () => null,
            );
        targetPhone = regUser?.phone != null
            ? PhoneUtils.tryNormalize(regUser!.phone!)
            : null;
      }
      if (target.userId == null && target.guestUserId == null && targetPhone == null) {
        throw AppException(
          AppErrorCode.badRequest,
          'Custom contact names require a phone-backed or registered member.',
        );
      }

      _upsertUserContactAliasLocal(
        ownerUserId: actor.id,
        targetPhone: targetPhone,
        targetGuestId: target.guestUserId,
        targetUserId: target.userId,
        customName: cleanName,
        now: DateTime.now().toUtc(),
      );
      return _db.mapMemberForViewer(target, actor.id);
    });
  }

  @override
  Future<GroupMember> addPlaceholderMember({
    required String groupId,
    required String name,
  }) async {
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    _requireAdminOrOwner(access.member);
    _requireMultiPersonGroup(access.group);
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 50) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Member name must be 1–50 characters.',
        field: 'name',
      );
    }

    return _db.runTransaction(() {
      final activeCount = _db.groupMembers
          .where((m) => m.groupId == groupId && m.isActive)
          .length;
      if (activeCount >= 50) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Groups support up to 50 active members.',
        );
      }

      final now = DateTime.now().toUtc();
      final member = GroupMember(
        id: _db.newId('gm'),
        groupId: groupId,
        userId: null,
        placeholderName: cleanName,
        displayNameSnapshot: cleanName,
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now,
        addedByUserId: access.member.userId,
      );
      _db.groupMembers.add(member);
      _touchGroup(groupId, now);
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.memberAdded,
        entityType: 'member',
        entityId: member.id,
        summary: '${access.member.displayName} added $cleanName (name-only)',
        now: now,
      );
      return member;
    });
  }

  @override
  Future<GroupMember> changeMemberRole({
    required String groupId,
    required String memberId,
    required MemberRole newRole,
  }) async {
    final access = _db.requireActiveGroupMember(groupId);
    _requireMultiPersonGroup(access.group);
    if (access.member.role != MemberRole.owner) {
      throw AppException(
        AppErrorCode.forbidden,
        'Only the group owner can change roles.',
      );
    }
    if (newRole == MemberRole.owner) {
      throw AppException(
        AppErrorCode.badRequest,
        'Use Transfer Ownership to assign a new owner.',
      );
    }

    return _db.runTransaction(() {
      final idx = _db.groupMembers.indexWhere(
        (m) => m.id == memberId && m.groupId == groupId && m.isActive,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Member not found.');
      }
      final target = _db.groupMembers[idx];
      if (target.role == MemberRole.owner) {
        throw AppException(
          AppErrorCode.badRequest,
          'Transfer ownership before changing the owner role.',
        );
      }
      if (target.isPlaceholder && newRole == MemberRole.admin) {
        throw AppException(
          AppErrorCode.badRequest,
          'Name-only members cannot be promoted until they join with an account.',
        );
      }

      final now = DateTime.now().toUtc();
      final updated = target.copyWith(role: newRole);
      _db.groupMembers[idx] = updated;
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.memberRoleChanged,
        entityType: 'member',
        entityId: target.id,
        summary:
            '${access.member.displayName} changed ${target.displayName} to ${newRole.label}',
        now: now,
      );
      if (target.userId != null && target.userId != access.member.userId) {
        _db.notifications.add(
          NotificationItem(
            id: _db.newId('ntf'),
            userId: target.userId!,
            type: NotificationType.memberRoleChanged,
            title: 'Role updated in ${access.group.name}',
            body: 'You are now ${newRole.label}.',
            groupId: groupId,
            entityType: 'members',
            entityId: target.id,
            createdAt: now,
          ),
        );
      }
      return updated;
    });
  }

  @override
  Future<void> removeMember({
    required String groupId,
    required String memberId,
  }) async {
    final access = _db.requireActiveGroupMember(groupId);
    _requireAdminOrOwner(access.member);
    _requireMultiPersonGroup(access.group);

    await _db.runTransaction(() {
      final idx = _db.groupMembers.indexWhere(
        (m) => m.id == memberId && m.groupId == groupId && m.isActive,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Member not found.');
      }
      final target = _db.groupMembers[idx];
      if (target.id == access.member.id) {
        throw AppException(AppErrorCode.badRequest, 'Use Leave Group to leave.');
      }
      if (target.role == MemberRole.owner) {
        throw AppException(
          AppErrorCode.forbidden,
          'The group owner cannot be removed.',
        );
      }
      if (access.member.role == MemberRole.admin &&
          target.role != MemberRole.member) {
        throw AppException(
          AppErrorCode.forbidden,
          'Admins can only remove regular members.',
        );
      }

      final detail = getGroupDetail(groupId);
      final targetBal = detail.balances.byMemberId(target.id);
      final targetNetPaise = targetBal?.netPaise ?? 0;
      if (access.member.role != MemberRole.owner && targetNetPaise != 0) {
        throw AppException(
          AppErrorCode.memberHasBalance,
          '${target.displayName} has an unsettled balance of ${Money.formatInr(targetNetPaise)}. Settle to ₹0.00 before removing.',
        );
      }

      final now = DateTime.now().toUtc();
      _db.groupMembers[idx] = target.copyWith(
        status: MemberStatus.removed,
        leftAt: now,
      );
      _touchGroup(groupId, now);
      _rejectPendingSettlements(
        groupId: groupId,
        memberId: target.id,
        respondedByMemberId: access.member.id,
        now: now,
      );
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.memberRemoved,
        entityType: 'member',
        entityId: target.id,
        summary: targetNetPaise == 0
            ? '${access.member.displayName} removed ${target.displayName}'
            : '${access.member.displayName} removed ${target.displayName} (unsettled balance ${Money.formatInr(targetNetPaise)})',
        now: now,
      );
      if (target.userId != null) {
        _db.notifications.add(
          NotificationItem(
            id: _db.newId('ntf'),
            userId: target.userId!,
            type: NotificationType.memberRemoved,
            title: 'Removed from ${access.group.name}',
            body: '${access.member.displayName} removed you from this group.',
            metadata: {'removedFromGroupId': groupId},
            createdAt: now,
          ),
        );
      }
    });
  }

  @override
  Future<void> leaveGroup(String groupId) async {
    final access = _db.requireActiveGroupMember(groupId, allowDeleted: true);
    final isDeleted = access.group.isDeleted;
    if (access.member.role == MemberRole.owner) {
      throw AppException(
        AppErrorCode.forbidden,
        isDeleted
            ? 'Owners cannot leave a deleted group.'
            : 'Transfer ownership to another active member before leaving this group.',
      );
    }

    await _db.runTransaction(() {
      if (!isDeleted) {
        _requireMultiPersonGroup(access.group);
        final detail = getGroupDetail(groupId);
        final myBal = detail.balances.byMemberId(access.member.id);
        if ((myBal?.netPaise ?? 0) != 0) {
          throw AppException(
            AppErrorCode.memberHasBalance,
            'Settle your balance (${Money.formatInr(myBal!.netPaise)}) to ₹0.00 before leaving.',
          );
        }
      }

      final now = DateTime.now().toUtc();
      final idx = _db.groupMembers.indexWhere((m) => m.id == access.member.id);
      _db.groupMembers[idx] = access.member.copyWith(
        status: MemberStatus.left,
        leftAt: now,
      );
      if (!isDeleted) {
        _appendActivity(
          groupId: groupId,
          actorMemberId: access.member.id,
          action: GroupActivityAction.memberLeft,
          entityType: 'member',
          entityId: access.member.id,
          summary: '${access.member.displayName} left the group',
          now: now,
        );
      }
    });
  }

  @override
  Future<void> transferOwnership({
    required String groupId,
    required String toMemberId,
  }) async {
    final access = _db.requireActiveGroupMember(groupId);
    _requireMultiPersonGroup(access.group);
    if (access.member.role != MemberRole.owner) {
      throw AppException(
        AppErrorCode.forbidden,
        'Only the current owner can transfer ownership.',
      );
    }

    await _db.runTransaction(() {
      final targetIdx = _db.groupMembers.indexWhere(
        (m) => m.id == toMemberId && m.groupId == groupId && m.isActive,
      );
      if (targetIdx < 0) {
        throw AppException(AppErrorCode.notFound, 'Target member not found.');
      }
      final target = _db.groupMembers[targetIdx];
      if (target.isPlaceholder) {
        throw AppException(
          AppErrorCode.badRequest,
          'Ownership can only be transferred to a registered member.',
        );
      }
      if (target.id == access.member.id) return;

      final ownerIdx = _db.groupMembers.indexWhere((m) => m.id == access.member.id);
      final now = DateTime.now().toUtc();

      // Maintain exactly one active OWNER atomically.
      _db.groupMembers[ownerIdx] = access.member.copyWith(role: MemberRole.admin);
      _db.groupMembers[targetIdx] = target.copyWith(role: MemberRole.owner);

      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.ownershipTransferred,
        entityType: 'member',
        entityId: target.id,
        summary:
            '${access.member.displayName} transferred ownership to ${target.displayName}',
        now: now,
      );
      if (target.userId != null) {
        _db.notifications.add(
          NotificationItem(
            id: _db.newId('ntf'),
            userId: target.userId!,
            type: NotificationType.ownershipTransferred,
            title: 'You are now the owner of ${access.group.name}',
            body: '${access.member.displayName} transferred group ownership to you.',
            groupId: groupId,
            entityType: 'members',
            entityId: target.id,
            createdAt: now,
          ),
        );
      }
    });
  }

  @override
  Future<CreatedInviteResult> createInvite({
    required String groupId,
    required int expiryDays,
    bool singleUse = false,
    String? claimMemberId,
  }) async {
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    _requireAdminOrOwner(access.member);
    _requireMultiPersonGroup(access.group);

    if (expiryDays < 1 || expiryDays > 30) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Invite expiry must be 1–30 days.',
      );
    }

    return _db.runTransaction(() {
      if (claimMemberId != null) {
        final placeholder = _db.groupMembers.any(
          (m) =>
              m.id == claimMemberId &&
              m.groupId == groupId &&
              m.isActive &&
              m.isPlaceholder,
        );
        if (!placeholder) {
          throw AppException(
            AppErrorCode.validationFailed,
            'Selected placeholder member is no longer unclaimed.',
          );
        }
      }

      // Generate 256-bit random token and store only its SHA-256 hash.
      final bytes = List<int>.generate(24, (_) => _rng.nextInt(256));
      final rawToken = bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      final tokenHash = PasswordPolicy.sha256Hex(rawToken);
      final now = DateTime.now().toUtc();

      final invite = GroupInvite(
        id: _db.newId('inv'),
        groupId: groupId,
        tokenHash: tokenHash,
        createdById: access.member.userId!,
        claimMemberId: claimMemberId,
        expiresAt: now.add(Duration(days: expiryDays)),
        maxUses: singleUse || claimMemberId != null ? 1 : null,
        useCount: 0,
        createdAt: now,
      );
      _db.groupInvites.add(invite);
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.inviteCreated,
        entityType: 'invite',
        entityId: invite.id,
        summary: '${access.member.displayName} created an invite link',
        now: now,
      );

      return CreatedInviteResult(invite: invite, rawToken: rawToken);
    });
  }

  @override
  Future<void> revokeInvite({
    required String groupId,
    required String inviteId,
  }) async {
    final access = _db.requireActiveGroupMember(groupId);
    _requireAdminOrOwner(access.member);

    await _db.runTransaction(() {
      final idx = _db.groupInvites.indexWhere(
        (i) => i.id == inviteId && i.groupId == groupId && !i.isRevoked,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Invite not found.');
      }
      final now = DateTime.now().toUtc();
      _db.groupInvites[idx] = _db.groupInvites[idx].copyWith(revokedAt: now);
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.inviteRevoked,
        entityType: 'invite',
        entityId: inviteId,
        summary: '${access.member.displayName} revoked an invite link',
        now: now,
      );
    });
  }

  @override
  Future<void> refresh() async {}

  @override
  Future<void> refreshGroup(String groupId) async {}

  @override
  Future<InvitePreview> fetchInvitePreview(String rawToken) async {
    return previewInvite(rawToken);
  }

  @override
  InvitePreview previewInvite(String rawToken) {
    final hash = PasswordPolicy.sha256Hex(rawToken.trim());
    GroupInvite? invite;
    for (final i in _db.groupInvites) {
      if (i.tokenHash == hash) {
        invite = i;
        break;
      }
    }
    if (invite == null) {
      throw AppException(AppErrorCode.notFound, 'Invitation link not found.');
    }

    Group? group;
    for (final g in _db.groups) {
      if (g.id == invite.groupId && !g.isDeleted) {
        group = g;
        break;
      }
    }
    if (group == null) {
      throw AppException(AppErrorCode.notFound, 'Group no longer exists.');
    }

    String inviterName = 'Group admin';
    for (final u in _db.users) {
      if (u.id == invite.createdById) {
        inviterName = u.name;
        break;
      }
    }

    final activeMembers = _db.groupMembers
        .where((m) => m.groupId == group!.id && m.isActive)
        .toList();
    final actor = _db.activeUser;
    final alreadyMember = actor != null &&
        activeMembers.any((m) => m.userId == actor.id);

    String? claimName;
    if (invite.claimMemberId != null) {
      for (final m in activeMembers) {
        if (m.id == invite.claimMemberId && m.isPlaceholder) {
          claimName = m.displayName;
          break;
        }
      }
    }

    final unclaimed = activeMembers.where((m) => m.isPlaceholder).toList();
    final now = DateTime.now().toUtc();

    return InvitePreview(
      inviteId: invite.id,
      groupId: group.id,
      groupName: group.name,
      groupEmoji: group.emoji,
      inviterName: inviterName,
      activeMemberCount: activeMembers.length,
      expiresAt: invite.expiresAt,
      isExpired: invite.isExpiredAt(now),
      isRevoked: invite.isRevoked,
      isUsedUp: invite.isUsedUp,
      isAlreadyMember: alreadyMember,
      claimMemberName: claimName,
      unclaimedPlaceholders: unclaimed,
    );
  }

  @override
  Future<String> acceptInvite({
    required String rawToken,
    String? claimMemberId,
  }) async {
    final actor = _db.requireUser();
    final hash = PasswordPolicy.sha256Hex(rawToken.trim());

    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final invIdx = _db.groupInvites.indexWhere((i) => i.tokenHash == hash);
      if (invIdx < 0) {
        throw AppException(AppErrorCode.notFound, 'Invitation link not found.');
      }
      final invite = _db.groupInvites[invIdx];

      final groupExists = _db.groups.any(
        (g) => g.id == invite.groupId && !g.isDeleted,
      );
      if (!groupExists) {
        throw AppException(AppErrorCode.notFound, 'Group no longer exists.');
      }

      // Existing member is simply taken to the group (Section B M6).
      final existingIdx = _db.groupMembers.indexWhere(
        (m) => m.groupId == invite.groupId && m.userId == actor.id,
      );
      if (existingIdx >= 0 && _db.groupMembers[existingIdx].isActive) {
        _db.pendingInviteToken = null;
        return invite.groupId;
      }

      if (!invite.isUsableAt(now)) {
        throw AppException(
          AppErrorCode.inviteUnusable,
          invite.isRevoked
              ? 'This invitation link has been revoked.'
              : invite.isExpiredAt(now)
                  ? 'This invitation link has expired.'
                  : 'This invitation link has reached its usage limit.',
        );
      }

      final activeCount = _db.groupMembers
          .where((m) => m.groupId == invite.groupId && m.isActive)
          .length;
      final resolvedClaimId = claimMemberId ?? invite.claimMemberId;

      if (resolvedClaimId == null && activeCount >= 50) {
        throw AppException(
          AppErrorCode.inviteUnusable,
          'This group has reached the 50-member limit.',
        );
      }

      // Increment useCount atomically.
      _db.groupInvites[invIdx] = invite.copyWith(useCount: invite.useCount + 1);

      late GroupMember joinedMember;
      if (resolvedClaimId != null) {
        final claimIdx = _db.groupMembers.indexWhere(
          (m) =>
              m.id == resolvedClaimId &&
              m.groupId == invite.groupId &&
              m.isActive &&
              m.isPlaceholder,
        );
        if (claimIdx < 0) {
          throw AppException(
            AppErrorCode.inviteUnusable,
            'That placeholder member has already been claimed.',
          );
        }
        joinedMember = _db.groupMembers[claimIdx].copyWith(
          userId: actor.id,
          clearPlaceholderName: true,
          displayNameSnapshot: actor.name,
          joinedViaInviteId: invite.id,
        );
        _db.groupMembers[claimIdx] = joinedMember;
      } else if (existingIdx >= 0) {
        // Reactivate former member preserving historical expense references (D4).
        joinedMember = _db.groupMembers[existingIdx].copyWith(
          displayNameSnapshot: actor.name,
          status: MemberStatus.active,
          role: MemberRole.member,
          clearLeftAt: true,
          joinedViaInviteId: invite.id,
        );
        _db.groupMembers[existingIdx] = joinedMember;
      } else {
        joinedMember = GroupMember(
          id: _db.newId('gm'),
          groupId: invite.groupId,
          userId: actor.id,
          displayNameSnapshot: actor.name,
          role: MemberRole.member,
          status: MemberStatus.active,
          joinedAt: now,
          joinedViaInviteId: invite.id,
        );
        _db.groupMembers.add(joinedMember);
      }

      _db.pendingInviteToken = null;
      _touchGroup(invite.groupId, now);
      _appendActivity(
        groupId: invite.groupId,
        actorMemberId: joinedMember.id,
        action: GroupActivityAction.memberJoined,
        entityType: 'member',
        entityId: joinedMember.id,
        summary: '${actor.name} joined the group via invite',
        now: now,
      );

      final groupName = _db.groups.firstWhere((g) => g.id == invite.groupId).name;
      _notifyAffectedMembers(
        groupId: invite.groupId,
        actorUserId: actor.id,
        type: NotificationType.memberJoined,
        title: 'New member in $groupName',
        body: '${actor.name} joined the group.',
        entityType: 'members',
        entityId: joinedMember.id,
        now: now,
      );

      return invite.groupId;
    });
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
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 80) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Title must be 1–80 characters.',
        field: 'title',
      );
    }
    CalendarDate.validate(expenseDate, field: 'expenseDate');

    final activeMembers = SplitCalculator.orderMembers(
      _db.groupMembers.where((m) => m.groupId == groupId && m.isActive),
    );
    final validMemberIds = activeMembers.map((m) => m.id).toSet();

    final validatedPayers = SplitCalculator.validatePayers(
      totalPaise: totalPaise,
      payers: payers,
      validMemberIds: validMemberIds,
    );
    final computedSplits = SplitCalculator.computeSplits(
      totalPaise: totalPaise,
      splitType: splitType,
      inputs: splitInputs,
      orderedGroupMembers: activeMembers,
    );

    final scope = 'group_expense:$groupId';
    final payload = {
      'title': cleanTitle,
      'totalPaise': totalPaise,
      'splitType': splitType.name,
      'categoryId': categoryId,
      'expenseDate': expenseDate,
      'payers': validatedPayers.map((p) => p.toJson()).toList(),
      'splits': computedSplits.map((s) => s.toJson()).toList(),
    };

    return _db.runTransaction(() {
      final replayId = _db.findIdempotentResource(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
      );
      if (replayId != null) {
        return _db.expenses.firstWhere((e) => e.id == replayId);
      }

      final now = DateTime.now().toUtc();
      final expense = Expense(
        id: _db.newId('exp'),
        groupId: groupId,
        title: cleanTitle,
        totalPaise: totalPaise,
        splitType: splitType,
        categoryId: categoryId,
        expenseDate: expenseDate,
        note: note.trim(),
        createdById: access.member.id,
        version: 1,
        idempotencyKey: idempotencyKey,
        payers: validatedPayers,
        splits: computedSplits,
        createdAt: now,
        updatedAt: now,
      );
      _db.expenses.add(expense);
      _db.saveIdempotency(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
        resourceId: expense.id,
      );
      _touchGroup(groupId, now);
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.expenseAdded,
        entityType: 'expense',
        entityId: expense.id,
        summary:
            '${access.member.displayName} added $cleanTitle · ${Money.formatInr(totalPaise)}',
        metadata: {
          'type': 'expense',
          'status': 'completed',
          'title': cleanTitle,
          'amountPaise': totalPaise,
          'groupId': groupId,
          'groupName': access.group.name,
        },
        now: now,
      );
      _notifyAffectedMembers(
        groupId: groupId,
        actorUserId: access.member.userId!,
        type: NotificationType.expenseAdded,
        title: access.group.isDirect
            ? '1-to-1 expense from ${access.member.displayName}'
            : 'New expense in ${access.group.name}',
        body:
            '${access.member.displayName} added "$cleanTitle" (${Money.formatInr(totalPaise)})',
        entityType: 'expense',
        entityId: expense.id,
        now: now,
      );
      return expense;
    });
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
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 80) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Title must be 1–80 characters.',
        field: 'title',
      );
    }
    CalendarDate.validate(expenseDate, field: 'expenseDate');

    return _db.runTransaction(() {
      final idx = _db.expenses.indexWhere(
        (e) => e.id == expenseId && e.groupId == groupId && !e.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Expense not found.');
      }
      final existing = _db.expenses[idx];
      final groupMembersAll = _db.groupMembers
          .where((m) => m.groupId == groupId)
          .toList();
      final activeMembers = SplitCalculator.orderMembers(
        groupMembersAll.where((m) => m.isActive),
      );
      final isOneToOne = access.group.isDirect || activeMembers.length == 2;

      if (existing.createdById != access.member.id) {
        throw AppException(
          AppErrorCode.forbidden,
          'You can only edit the expense you added.',
        );
      }

      if (existing.version != expectedVersion) {
        throw AppException(
          AppErrorCode.versionConflict,
          'Someone else edited this expense. Reload the latest version before saving.',
        );
      }

      final validMemberIds = activeMembers.map((m) => m.id).toSet();

      final validatedPayers = SplitCalculator.validatePayers(
        totalPaise: totalPaise,
        payers: payers,
        validMemberIds: validMemberIds,
      );
      final computedSplits = SplitCalculator.computeSplits(
        totalPaise: totalPaise,
        splitType: splitType,
        inputs: splitInputs,
        orderedGroupMembers: activeMembers,
      );

      final cleanNote = note.trim();
      final memberNames = {
        for (final m in groupMembersAll) m.id: m.displayName,
      };
      String catName(String catId) =>
          _db.categories
              .where((c) => c.id == catId)
              .map((c) => c.name)
              .firstOrNull ??
          catId;
      String formatPayers(List<ExpensePayer> list) {
        final sorted = List<ExpensePayer>.from(list)
          ..sort((a, b) => a.memberId.compareTo(b.memberId));
        return sorted
            .map(
              (p) =>
                  '${memberNames[p.memberId] ?? 'Member'} ${Money.formatInr(p.paidPaise)}',
            )
            .join(', ');
      }

      String formatSplits(List<ExpenseSplit> list) {
        final sorted = List<ExpenseSplit>.from(list)
          ..sort((a, b) => a.memberId.compareTo(b.memberId));
        return sorted
            .map(
              (s) =>
                  '${memberNames[s.memberId] ?? 'Member'} ${Money.formatInr(s.owedPaise)}',
            )
            .join(', ');
      }

      final changes = <ExpenseFieldChange>[];
      if (existing.title != cleanTitle) {
        changes.add(
          ExpenseFieldChange(
            field: 'title',
            label: 'Title',
            fromValue: existing.title,
            toValue: cleanTitle,
          ),
        );
      }
      if (existing.totalPaise != totalPaise) {
        changes.add(
          ExpenseFieldChange(
            field: 'totalPaise',
            label: 'Amount',
            fromValue: Money.formatInr(existing.totalPaise),
            toValue: Money.formatInr(totalPaise),
          ),
        );
      }
      if (existing.splitType != splitType) {
        changes.add(
          ExpenseFieldChange(
            field: 'splitType',
            label: 'Split mode',
            fromValue: existing.splitType.label,
            toValue: splitType.label,
          ),
        );
      }
      if (existing.categoryId != categoryId) {
        changes.add(
          ExpenseFieldChange(
            field: 'categoryId',
            label: 'Category',
            fromValue: catName(existing.categoryId),
            toValue: catName(categoryId),
          ),
        );
      }
      if (existing.expenseDate != expenseDate) {
        changes.add(
          ExpenseFieldChange(
            field: 'expenseDate',
            label: 'Date',
            fromValue: existing.expenseDate,
            toValue: expenseDate,
          ),
        );
      }
      if (existing.note != cleanNote) {
        changes.add(
          ExpenseFieldChange(
            field: 'note',
            label: 'Note',
            fromValue: existing.note.isNotEmpty ? existing.note : 'None',
            toValue: cleanNote.isNotEmpty ? cleanNote : 'None',
          ),
        );
      }
      final prevPayersStr = formatPayers(existing.payers);
      final nextPayersStr = formatPayers(validatedPayers);
      if (prevPayersStr != nextPayersStr) {
        changes.add(
          ExpenseFieldChange(
            field: 'payers',
            label: 'Paid by',
            fromValue: prevPayersStr,
            toValue: nextPayersStr,
          ),
        );
      }
      final prevSplitsStr = formatSplits(existing.splits);
      final nextSplitsStr = formatSplits(computedSplits);
      if (prevSplitsStr != nextSplitsStr) {
        changes.add(
          ExpenseFieldChange(
            field: 'splits',
            label: 'Split breakdown',
            fromValue: prevSplitsStr,
            toValue: nextSplitsStr,
          ),
        );
      }

      final now = DateTime.now().toUtc();
      final nextHistory = List<ExpenseEditEntry>.from(existing.editHistory);
      if (changes.isNotEmpty) {
        nextHistory.add(
          ExpenseEditEntry(
            version: existing.version + 1,
            editedByMemberId: access.member.id,
            editedByName: access.member.displayName,
            editedAt: now,
            changes: changes,
          ),
        );
      }
      final updated = existing.copyWith(
        title: cleanTitle,
        totalPaise: totalPaise,
        splitType: splitType,
        categoryId: categoryId,
        expenseDate: expenseDate,
        note: cleanNote,
        updatedById: access.member.id,
        version: existing.version + 1,
        payers: validatedPayers,
        splits: computedSplits,
        editHistory: nextHistory,
        updatedAt: now,
      );
      _db.expenses[idx] = updated;
      _touchGroup(groupId, now);
      final changesText = changes
          .take(3)
          .map((c) => '${c.label}: ${c.fromValue} → ${c.toValue}')
          .join(', ');
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.expenseUpdated,
        entityType: 'expense',
        entityId: updated.id,
        summary: changesText.isNotEmpty
            ? '${access.member.displayName} updated $cleanTitle · $changesText'
            : '${access.member.displayName} updated $cleanTitle · ${Money.formatInr(totalPaise)}',
        now: now,
      );
      _notifyAffectedMembers(
        groupId: groupId,
        actorUserId: access.member.userId!,
        type: NotificationType.expenseUpdated,
        title: isOneToOne
            ? '1-to-1 expense updated by ${access.member.displayName}'
            : 'Expense updated in ${access.group.name}',
        body: changesText.isNotEmpty
            ? '${access.member.displayName} edited "$cleanTitle" (${nextHistory.length}×): $changesText'
            : '${access.member.displayName} updated "$cleanTitle" (${Money.formatInr(totalPaise)})',
        entityType: 'expense',
        entityId: updated.id,
        now: now,
      );
      return updated;
    });
  }

  @override
  Future<void> softDeleteExpense({
    required String groupId,
    required String expenseId,
  }) async {
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );

    await _db.runTransaction(() {
      final idx = _db.expenses.indexWhere(
        (e) => e.id == expenseId && e.groupId == groupId && !e.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Expense not found.');
      }
      final existing = _db.expenses[idx];
      if (access.member.role == MemberRole.member &&
          existing.createdById != access.member.id) {
        throw AppException(
          AppErrorCode.forbidden,
          'You can only delete expenses you created.',
        );
      }
      final now = DateTime.now().toUtc();
      _db.expenses[idx] = existing.copyWith(deletedAt: now, updatedAt: now);
      _touchGroup(groupId, now);
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.expenseDeleted,
        entityType: 'expense',
        entityId: existing.id,
        summary:
            '${access.member.displayName} deleted ${existing.title} · ${Money.formatInr(existing.totalPaise)}',
        now: now,
      );
      _notifyAffectedMembers(
        groupId: groupId,
        actorUserId: access.member.userId!,
        type: NotificationType.expenseDeleted,
        title: 'Expense removed in ${access.group.name}',
        body:
            '${access.member.displayName} deleted "${existing.title}" (${Money.formatInr(existing.totalPaise)})',
        entityType: 'balances',
        entityId: existing.id,
        now: now,
      );
    });
  }

  @override
  Future<void> restoreExpense({
    required String groupId,
    required String expenseId,
  }) async {
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    await _db.runTransaction(() {
      final idx = _db.expenses.indexWhere(
        (e) => e.id == expenseId && e.groupId == groupId && e.isDeleted,
      );
      if (idx < 0) return;
      final existing = _db.expenses[idx];
      final now = DateTime.now().toUtc();
      _db.expenses[idx] = existing.copyWith(
        clearDeletedAt: true,
        updatedAt: now,
      );
      _touchGroup(groupId, now);
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.expenseAdded,
        entityType: 'expense',
        entityId: existing.id,
        summary: '${access.member.displayName} restored ${existing.title}',
        now: now,
      );
    });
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
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    if (fromMemberId == toMemberId) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Sender and receiver must be different members.',
        field: 'toMemberId',
      );
    }
    if (amountPaise < Money.minPaise || amountPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount must be positive.',
        field: 'amountPaise',
      );
    }
    CalendarDate.validate(settledOn, field: 'settledOn');

    if (fromMemberId != access.member.id) {
      throw AppException(
        AppErrorCode.forbidden,
        'Only the member paying can send a settlement request from their own account.',
      );
    }

    final fromMember = _db.groupMembers.firstWhere(
      (m) => m.id == fromMemberId && m.groupId == groupId && m.isActive,
      orElse: () => throw AppException(
        AppErrorCode.validationFailed,
        'Sender must be an active member of this group.',
      ),
    );
    final toMember = _db.groupMembers.firstWhere(
      (m) => m.id == toMemberId && m.groupId == groupId && m.isActive,
      orElse: () => throw AppException(
        AppErrorCode.validationFailed,
        'Receiver must be an active member of this group.',
      ),
    );

    final scope = 'settlement:$groupId';
    final payload = {
      'fromMemberId': fromMemberId,
      'toMemberId': toMemberId,
      'amountPaise': amountPaise,
      'settledOn': settledOn,
      'note': note.trim(),
    };

    return _db.runTransaction(() {
      final replayId = _db.findIdempotentResource(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
      );
      if (replayId != null) {
        return _db.settlements.firstWhere((s) => s.id == replayId);
      }

      if (toMember.userId == null) {
        throw AppException(
          AppErrorCode.validationFailed,
          'The recipient must join with a registered account before receiving settlement requests.',
          field: 'toMemberId',
        );
      }

      final hasDuplicatePending = _db.settlements.any(
        (s) =>
            !s.isDeleted &&
            s.groupId == groupId &&
            s.fromMemberId == fromMemberId &&
            s.toMemberId == toMemberId &&
            s.isPending,
      );
      if (hasDuplicatePending) {
        throw AppException(
          AppErrorCode.conflict,
          'A pending settlement request already exists between these members.',
        );
      }

      final groupMembers =
          _db.groupMembers.where((m) => m.groupId == groupId).toList();
      final groupExpenses = _db.expenses
          .where((e) => e.groupId == groupId && !e.isDeleted)
          .toList();
      final groupSettlements = _db.settlements
          .where((s) => s.groupId == groupId && !s.isDeleted)
          .toList();
      final balances = BalanceCalculator.compute(
        members: groupMembers,
        expenses: groupExpenses,
        settlements: groupSettlements,
      );
      final fromNet = balances.byMemberId(fromMemberId)?.netPaise ?? 0;
      final toNet = balances.byMemberId(toMemberId)?.netPaise ?? 0;
      final fromOwedPaise = fromNet < 0 ? -fromNet : 0;
      final toOwedPaise = toNet > 0 ? toNet : 0;

      if (fromOwedPaise <= 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          'You do not have an outstanding balance to settle in this group.',
          field: 'amountPaise',
        );
      }
      if (toOwedPaise <= 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          '${toMember.displayName} is not owed any balance in this group.',
          field: 'toMemberId',
        );
      }

      var pendingOutgoing = 0;
      var pendingIncoming = 0;
      for (final st in groupSettlements) {
        if (!st.isPending) continue;
        if (st.fromMemberId == fromMemberId) {
          pendingOutgoing += st.amountPaise;
        }
        if (st.toMemberId == toMemberId) {
          pendingIncoming += st.amountPaise;
        }
      }
      final remainingCapacity = [
        fromOwedPaise - pendingOutgoing,
        toOwedPaise - pendingIncoming,
      ].reduce((a, b) => a < b ? a : b);
      if (amountPaise > (remainingCapacity < 0 ? 0 : remainingCapacity)) {
        final safeMax = remainingCapacity < 0 ? 0 : remainingCapacity;
        throw AppException(
          AppErrorCode.validationFailed,
          safeMax > 0
              ? 'Settlement amount exceeds your remaining outstanding balance (${Money.formatInr(safeMax)}).'
              : 'Your full outstanding balance is already committed to pending settlement requests.',
          field: 'amountPaise',
        );
      }

      final recentGroupExpenses = _db.expenses
          .where((e) => e.groupId == groupId && !e.isDeleted)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final relatedExpenses = recentGroupExpenses
          .take(3)
          .map((e) => '${e.title} (${Money.formatInr(e.totalPaise)})')
          .toList();

      final now = DateTime.now().toUtc();
      final settlement = Settlement(
        id: _db.newId('stl'),
        groupId: groupId,
        fromMemberId: fromMemberId,
        toMemberId: toMemberId,
        fromUserId: access.member.userId,
        toUserId: toMember.userId,
        amountPaise: amountPaise,
        note: note.trim(),
        settledOn: settledOn,
        status: SettlementStatus.pending,
        requestedByMemberId: access.member.id,
        createdById: access.member.id,
        idempotencyKey: idempotencyKey,
        createdAt: now,
        updatedAt: now,
      );
      _db.settlements.add(settlement);
      _db.saveIdempotency(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
        resourceId: settlement.id,
      );
      _touchGroup(groupId, now);

      final meta = <String, dynamic>{
        'settlementId': settlement.id,
        'groupId': groupId,
        'groupName': access.group.name,
        'type': 'settlement',
        'status': 'pending',
        'amountPaise': amountPaise,
        'requestedByMemberId': access.member.id,
        'requestedByName': access.member.displayName,
        'fromMemberId': fromMember.id,
        'fromUserId': access.member.userId,
        'fromName': fromMember.displayName,
        'payerName': fromMember.displayName,
        'toMemberId': toMember.id,
        'toUserId': toMember.userId,
        'toName': toMember.displayName,
        'receiverName': toMember.displayName,
        'settledOn': settledOn,
        'note': note.trim(),
        'relatedExpenses': relatedExpenses,
      };

      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.settlementRequested,
        entityType: 'settlement',
        entityId: settlement.id,
        summary:
            '${fromMember.displayName} sent settlement request of ${Money.formatInr(amountPaise)} to ${toMember.displayName}',
        metadata: meta,
        now: now,
      );

      if (toMember.userId != null && toMember.userId != access.member.userId) {
        final contextText = access.group.isDirect
            ? 'in your 1-to-1 split'
            : 'in ${access.group.name}';
        final relatedSuffix = relatedExpenses.isEmpty
            ? ''
            : ' · Expenses: ${relatedExpenses.take(2).join(', ')}';
        final noteSuffix =
            note.trim().isEmpty ? '' : ' · Note: ${note.trim()}';
        _db.notifications.add(
          NotificationItem(
            id: _db.newId('ntf'),
            userId: toMember.userId!,
            type: NotificationType.settlementRequest,
            title: access.group.isDirect
                ? 'Settlement request from ${fromMember.displayName}'
                : 'Settlement request in ${access.group.name}',
            body:
                '${fromMember.displayName} has sent you a settlement request of ${Money.formatInr(amountPaise)} $contextText. Please verify whether you have received the payment.$relatedSuffix$noteSuffix',
            groupId: groupId,
            entityType: 'settlement',
            entityId: settlement.id,
            metadata: meta,
            createdAt: now,
          ),
        );
      }
      return settlement;
    });
  }

  @override
  Future<Settlement> confirmSettlement({
    required String groupId,
    required String settlementId,
  }) async {
    return _respondToSettlement(
      groupId: groupId,
      settlementId: settlementId,
      nextStatus: SettlementStatus.completed,
    );
  }

  @override
  Future<Settlement> rejectSettlement({
    required String groupId,
    required String settlementId,
    String? note,
  }) async {
    return _respondToSettlement(
      groupId: groupId,
      settlementId: settlementId,
      nextStatus: SettlementStatus.rejected,
      note: note,
    );
  }

  Future<Settlement> _respondToSettlement({
    required String groupId,
    required String settlementId,
    required SettlementStatus nextStatus,
    String? note,
  }) async {
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );
    return _db.runTransaction(() {
      final idx = _db.settlements.indexWhere(
        (s) => s.id == settlementId && s.groupId == groupId && !s.isDeleted,
      );
      if (idx < 0) {
        throw AppException(
          AppErrorCode.notFound,
          'Settlement request not found.',
        );
      }
      final existing = _db.settlements[idx];

      final fromMember = _db.groupMembers.firstWhere(
        (m) => m.id == existing.fromMemberId && m.groupId == groupId,
        orElse: () => throw AppException(
          AppErrorCode.notFound,
          'Payer member not found.',
        ),
      );
      final toMember = _db.groupMembers.firstWhere(
        (m) => m.id == existing.toMemberId && m.groupId == groupId,
        orElse: () => throw AppException(
          AppErrorCode.notFound,
          'Receiver member not found.',
        ),
      );

      final senderUserId = existing.fromUserId ?? fromMember.userId;
      final isSenderOrRequester =
          (senderUserId != null && senderUserId == access.member.userId) ||
              existing.fromMemberId == access.member.id ||
              existing.createdById == access.member.id ||
              existing.effectiveRequestedByMemberId == access.member.id;
      if (isSenderOrRequester) {
        throw AppException(
          AppErrorCode.forbidden,
          'You cannot confirm or reject your own settlement request.',
        );
      }

      final recipientUserId = existing.toUserId ?? toMember.userId;
      if (recipientUserId == null || recipientUserId != access.member.userId) {
        throw AppException(
          AppErrorCode.forbidden,
          'Only the designated recipient can confirm or reject this settlement request.',
        );
      }

      if (existing.status == SettlementStatus.completed) {
        throw AppException(
          AppErrorCode.conflict,
          nextStatus == SettlementStatus.completed
              ? 'This settlement has already been confirmed.'
              : 'Completed settlements cannot be rejected.',
        );
      }
      if (existing.status == SettlementStatus.rejected) {
        throw AppException(
          AppErrorCode.validationFailed,
          nextStatus == SettlementStatus.completed
              ? 'Rejected settlement requests cannot be confirmed.'
              : 'This settlement request was already rejected.',
        );
      }

      final now = DateTime.now().toUtc();
      final isCompleted = nextStatus == SettlementStatus.completed;
      final cleanNote = note?.trim() ?? '';
      final updated = existing.copyWith(
        status: nextStatus,
        rejectionReason: !isCompleted && cleanNote.isNotEmpty ? cleanNote : null,
        respondedByMemberId: access.member.id,
        respondedAt: now,
        updatedAt: now,
      );
      _db.settlements[idx] = updated;
      _touchGroup(groupId, now);

      final meta = <String, dynamic>{
        'settlementId': updated.id,
        'groupId': groupId,
        'groupName': access.group.name,
        'type': 'settlement',
        'status': nextStatus.name,
        'amountPaise': updated.amountPaise,
        'requestedByMemberId': updated.effectiveRequestedByMemberId,
        'fromMemberId': updated.fromMemberId,
        'fromUserId': senderUserId,
        'fromName': fromMember.displayName,
        'payerName': fromMember.displayName,
        'toMemberId': updated.toMemberId,
        'toUserId': recipientUserId,
        'toName': toMember.displayName,
        'receiverName': toMember.displayName,
        'respondedByMemberId': access.member.id,
        'respondedByName': access.member.displayName,
        'settledOn': updated.settledOn,
        'rejectionReason':
            !isCompleted && cleanNote.isNotEmpty ? cleanNote : null,
        'note': !isCompleted && cleanNote.isNotEmpty ? cleanNote : updated.note,
      };

      for (var i = 0; i < _db.notifications.length; i++) {
        final n = _db.notifications[i];
        if (n.entityId == updated.id && n.type == NotificationType.settlementRequest) {
          _db.notifications[i] = n.copyWith(
            readAt: n.readAt ?? now,
            metadata: meta,
          );
        }
      }

      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: isCompleted
            ? GroupActivityAction.settlementConfirmed
            : GroupActivityAction.settlementRejected,
        entityType: 'settlement',
        entityId: updated.id,
        summary: isCompleted
            ? '${fromMember.displayName} paid ${Money.formatInr(updated.amountPaise)} to ${toMember.displayName} (Confirmed)'
            : '${toMember.displayName} rejected ${fromMember.displayName}\'s ${Money.formatInr(updated.amountPaise)} settlement request${cleanNote.isNotEmpty ? ' · Reason: $cleanNote' : ''}',
        metadata: meta,
        now: now,
      );

      if (senderUserId != null && senderUserId != access.member.userId) {
        final contextText = access.group.isDirect
            ? 'in your 1-to-1 split'
            : 'in ${access.group.name}';
        _db.notifications.add(
          NotificationItem(
            id: _db.newId('ntf'),
            userId: senderUserId,
            type: isCompleted
                ? NotificationType.settlementConfirmed
                : NotificationType.settlementRejected,
            title: isCompleted
                ? access.group.isDirect
                    ? 'Settlement confirmed by ${toMember.displayName}'
                    : 'Settlement confirmed in ${access.group.name}'
                : access.group.isDirect
                    ? 'Settlement rejected by ${toMember.displayName}'
                    : 'Settlement rejected in ${access.group.name}',
            body: isCompleted
                ? '${toMember.displayName} confirmed your settlement request of ${Money.formatInr(updated.amountPaise)} $contextText.'
                : '${toMember.displayName} rejected your settlement request of ${Money.formatInr(updated.amountPaise)} $contextText.${cleanNote.isNotEmpty ? ' Reason: $cleanNote' : ''}',
            groupId: groupId,
            entityType: 'settlement',
            entityId: updated.id,
            metadata: meta,
            createdAt: now,
          ),
        );
      }

      return updated;
    });
  }

  @override
  Future<void> deleteSettlement({
    required String groupId,
    required String settlementId,
  }) async {
    final access = _db.requireActiveGroupMember(
      groupId,
      requireNotArchived: true,
    );

    await _db.runTransaction(() {
      final idx = _db.settlements.indexWhere(
        (s) => s.id == settlementId && s.groupId == groupId && !s.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Settlement not found.');
      }
      final existing = _db.settlements[idx];
      if (access.member.role == MemberRole.member &&
          existing.createdById != access.member.id) {
        throw AppException(
          AppErrorCode.forbidden,
          'You can only delete settlements you recorded.',
        );
      }

      final now = DateTime.now().toUtc();
      _db.settlements[idx] = existing.copyWith(deletedAt: now);
      _touchGroup(groupId, now);
      _appendActivity(
        groupId: groupId,
        actorMemberId: access.member.id,
        action: GroupActivityAction.settlementDeleted,
        entityType: 'settlement',
        entityId: existing.id,
        summary:
            '${access.member.displayName} deleted a settlement of ${Money.formatInr(existing.amountPaise)}',
        now: now,
      );
    });
  }

  @override
  Future<void> sendPaymentReminder({
    required String groupId,
    required String debtorMemberId,
    required int amountPaise,
  }) async {
    final access = _db.requireActiveGroupMember(groupId);
    await _db.runTransaction(() {
      final target = _db.groupMembers.firstWhere(
        (m) => m.id == debtorMemberId && m.groupId == groupId && m.isActive,
        orElse: () => throw AppException(AppErrorCode.notFound, 'Member not found.'),
      );
      if (target.userId == null) {
        if (target.isGuest) {
          throw AppException(
            AppErrorCode.badRequest,
            '${target.displayName} is a guest member who hasn\'t joined Hisaab yet. Share an invite link so they can sign up with their mobile number and receive reminders.',
          );
        }
        throw AppException(
          AppErrorCode.badRequest,
          '${target.displayName} is a name-only member without an account yet. Invite them to send reminders.',
        );
      }
      if (target.userId == access.member.userId) return;

      _db.notifications.add(
        NotificationItem(
          id: _db.newId('ntf'),
          userId: target.userId!,
          type: NotificationType.paymentReminder,
          title: 'Balance reminder · ${access.group.name}',
          body:
              '${access.member.displayName} sent a gentle reminder for ${Money.formatInr(amountPaise)}',
          groupId: groupId,
          entityType: 'balances',
          entityId: groupId,
          createdAt: DateTime.now().toUtc(),
        ),
      );
    });
  }

  void _requireAdminOrOwner(GroupMember member) {
    if (member.role == MemberRole.member) {
      throw AppException(
        AppErrorCode.forbidden,
        'Only group admins or the owner can perform this action.',
      );
    }
  }

  void _requireMultiPersonGroup(Group group) {
    if (group.isDirect) {
      throw AppException(
        AppErrorCode.badRequest,
        'This action is only available for multi-person groups.',
      );
    }
  }

  void _touchGroup(String groupId, DateTime now) {
    final idx = _db.groups.indexWhere((g) => g.id == groupId);
    if (idx >= 0) {
      _db.groups[idx] = _db.groups[idx].copyWith(updatedAt: now);
    }
  }

  void _appendActivity({
    required String groupId,
    required String actorMemberId,
    required GroupActivityAction action,
    required String entityType,
    required String entityId,
    required String summary,
    Map<String, dynamic>? metadata,
    required DateTime now,
  }) {
    _db.groupActivities.add(
      GroupActivity(
        id: _db.newId('act'),
        groupId: groupId,
        actorMemberId: actorMemberId,
        action: action,
        entityType: entityType,
        entityId: entityId,
        summary: summary,
        metadata: metadata,
        createdAt: now,
      ),
    );
  }

  void _notifyAffectedMembers({
    required String groupId,
    required String actorUserId,
    required NotificationType type,
    required String title,
    required String body,
    required String entityType,
    required String entityId,
    required DateTime now,
  }) {
    for (final m in _db.groupMembers) {
      if (m.groupId == groupId &&
          m.isActive &&
          m.userId != null &&
          m.userId != actorUserId) {
        _db.notifications.add(
          NotificationItem(
            id: _db.newId('ntf'),
            userId: m.userId!,
            type: type,
            title: title,
            body: body,
            groupId: groupId,
            entityType: entityType,
            entityId: entityId,
            createdAt: now,
          ),
        );
      }
    }
  }
}
