import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/local_auth_repository.dart';
import 'package:hisaab/data/local_database.dart';
import 'package:hisaab/data/local_group_repository.dart';
import 'package:hisaab/data/local_loan_repository.dart';
import 'package:hisaab/data/local_notification_repository.dart';
import 'package:hisaab/data/local_personal_repository.dart';
import 'package:hisaab/data/repositories.dart';
import 'package:hisaab/data/seed_data.dart';
import 'package:hisaab/domain/errors.dart';
import 'package:hisaab/domain/models.dart';
import 'package:hisaab/domain/split_calculator.dart';

void main() {
  group('Repository & Policy Invariants', () {
    test('Idempotency key prevents duplicate personal and group writes', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final personalRepo = LocalPersonalRepository(db);
      final groupRepo = LocalGroupRepository(db);

      final t1 = await personalRepo.createTransaction(
        kind: TransactionKind.expense,
        amountPaise: 50000,
        categoryId: 'cat_food',
        txnDate: '2026-12-10',
        note: 'Coffee',
        idempotencyKey: 'idem-ptx-1',
      );
      final t2 = await personalRepo.createTransaction(
        kind: TransactionKind.expense,
        amountPaise: 50000,
        categoryId: 'cat_food',
        txnDate: '2026-12-10',
        note: 'Coffee',
        idempotencyKey: 'idem-ptx-1',
      );
      expect(t1.id, t2.id);

      final detail = groupRepo.getGroupDetail('grp_goa');
      final activeIds = detail.members.where((m) => m.isActive).map((m) => m.id).toList();
      final e1 = await groupRepo.createExpense(
        groupId: 'grp_goa',
        title: 'Ice cream',
        totalPaise: 40000,
        splitType: SplitType.equal,
        categoryId: 'cat_food',
        expenseDate: '2026-12-11',
        payers: [ExpensePayer(memberId: detail.callerMember.id, paidPaise: 40000)],
        splitInputs: [for (final id in activeIds) SplitParticipantInput(memberId: id)],
        idempotencyKey: 'idem-exp-1',
      );
      final e2 = await groupRepo.createExpense(
        groupId: 'grp_goa',
        title: 'Ice cream',
        totalPaise: 40000,
        splitType: SplitType.equal,
        categoryId: 'cat_food',
        expenseDate: '2026-12-11',
        payers: [ExpensePayer(memberId: detail.callerMember.id, paidPaise: 40000)],
        splitInputs: [for (final id in activeIds) SplitParticipantInput(memberId: id)],
        idempotencyKey: 'idem-exp-1',
      );
      expect(e1.id, e2.id);
    });

    test('Optimistic version conflict rejects stale expense edits and restricts edits to creator', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final groupRepo = LocalGroupRepository(db);
      final detail = groupRepo.getGroupDetail('grp_goa');
      final exp = detail.expenses.firstWhere(
        (e) => e.createdById == detail.callerMember.id,
      );
      final otherExp = detail.expenses.firstWhere(
        (e) => e.createdById != detail.callerMember.id,
      );

      // Even Owner cannot edit an expense created by another member
      expect(
        () => groupRepo.updateExpense(
          groupId: 'grp_goa',
          expenseId: otherExp.id,
          expectedVersion: otherExp.version,
          title: 'Unauthorized edit by owner',
          totalPaise: otherExp.totalPaise,
          splitType: otherExp.splitType,
          categoryId: otherExp.categoryId,
          expenseDate: otherExp.expenseDate,
          payers: otherExp.payers,
          splitInputs: otherExp.splits
              .map(
                (s) => SplitParticipantInput(
                  memberId: s.memberId,
                  exactPaise: s.owedPaise,
                  percentBp: s.percentBp,
                  shares: s.shares,
                ),
              )
              .toList(),
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.forbidden),
        ),
      );

      await groupRepo.updateExpense(
        groupId: 'grp_goa',
        expenseId: exp.id,
        expectedVersion: exp.version,
        title: 'Updated Villa',
        totalPaise: exp.totalPaise,
        splitType: exp.splitType,
        categoryId: exp.categoryId,
        expenseDate: exp.expenseDate,
        payers: exp.payers,
        splitInputs: exp.splits
            .map(
              (s) => SplitParticipantInput(
                memberId: s.memberId,
                exactPaise: s.owedPaise,
                percentBp: s.percentBp,
                shares: s.shares,
              ),
            )
            .toList(),
      );

      expect(
        () => groupRepo.updateExpense(
          groupId: 'grp_goa',
          expenseId: exp.id,
          expectedVersion: exp.version, // stale version 1!
          title: 'Overwrite attempt',
          totalPaise: exp.totalPaise,
          splitType: exp.splitType,
          categoryId: exp.categoryId,
          expenseDate: exp.expenseDate,
          payers: exp.payers,
          splitInputs: exp.splits
              .map(
                (s) => SplitParticipantInput(
                  memberId: s.memberId,
                  exactPaise: s.owedPaise,
                  percentBp: s.percentBp,
                  shares: s.shares,
                ),
              )
              .toList(),
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.versionConflict,
          ),
        ),
      );
    });

    test('Non-member gets 404 NOT_FOUND and cannot leak group existence', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final authRepo = LocalAuthRepository(db);
      final groupRepo = LocalGroupRepository(db);

      final reg = await authRepo.register(
        name: 'Outsider',
        email: 'outsider@example.com',
        password: 'VeryStrongPassword#99',
        phone: '9876500111',
      );
      await authRepo.verifyEmail(
        email: 'outsider@example.com',
        code: reg.simulatedOtpCode!,
      );

      expect(
        () => groupRepo.getGroupDetail('grp_goa'),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.notFound),
        ),
      );
    });

    test('Admin cannot remove unsettled member, while Owner can remove anyone and delete group', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final authRepo = LocalAuthRepository(db);
      final groupRepo = LocalGroupRepository(db);
      final notifRepo = LocalNotificationRepository(db);

      const pwd = 'StrongPassword#2026';
      final ownerReg = await authRepo.register(
        name: 'Owner User',
        email: 'owner.inv@example.com',
        password: pwd,
        phone: '9111111111',
      );
      await authRepo.verifyEmail(
        email: 'owner.inv@example.com',
        code: ownerReg.simulatedOtpCode!,
      );
      final ownerId = authRepo.currentUser!.id;

      final adminReg = await authRepo.register(
        name: 'Admin User',
        email: 'admin.inv@example.com',
        password: pwd,
        phone: '9222222222',
      );
      await authRepo.verifyEmail(
        email: 'admin.inv@example.com',
        code: adminReg.simulatedOtpCode!,
      );
      final adminId = authRepo.currentUser!.id;

      final debtorReg = await authRepo.register(
        name: 'Debtor User',
        email: 'debtor.inv@example.com',
        password: pwd,
        phone: '9333333333',
      );
      await authRepo.verifyEmail(
        email: 'debtor.inv@example.com',
        code: debtorReg.simulatedOtpCode!,
      );
      final debtorId = authRepo.currentUser!.id;

      // Owner creates group with Admin & Debtor
      await authRepo.login(email: 'owner.inv@example.com', password: pwd);
      final group = await groupRepo.createGroup(
        name: 'Owner Powers Trip',
        type: GroupType.trip,
        emoji: '✈️',
        memberUserIds: [adminId, debtorId],
      );
      final initial = groupRepo.getGroupDetail(group.id);
      final ownerMember = initial.members.firstWhere((m) => m.userId == ownerId);
      final adminMember = initial.members.firstWhere((m) => m.userId == adminId);
      final debtorMember = initial.members.firstWhere((m) => m.userId == debtorId);

      await groupRepo.changeMemberRole(
        groupId: group.id,
        memberId: adminMember.id,
        newRole: MemberRole.admin,
      );

      // Owner pays ₹1,000 split between Owner & Debtor -> Debtor owes ₹500
      await groupRepo.createExpense(
        groupId: group.id,
        title: 'Cab',
        totalPaise: 100000,
        splitType: SplitType.equal,
        categoryId: 'cat_transport',
        expenseDate: '2026-12-14',
        payers: [ExpensePayer(memberId: ownerMember.id, paidPaise: 100000)],
        splitInputs: [
          SplitParticipantInput(memberId: ownerMember.id),
          SplitParticipantInput(memberId: debtorMember.id),
        ],
        idempotencyKey: 'inv-owner-exp-1',
      );

      // Debtor requests ₹500 settlement from Owner
      await authRepo.login(email: 'debtor.inv@example.com', password: pwd);
      final pendingStl = await groupRepo.recordSettlement(
        groupId: group.id,
        fromMemberId: debtorMember.id,
        toMemberId: ownerMember.id,
        amountPaise: 50000,
        settledOn: '2026-12-14',
        idempotencyKey: 'inv-owner-stl-1',
      );

      // Debtor cannot leave while unsettled
      expect(
        () => groupRepo.leaveGroup(group.id),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.memberHasBalance,
          ),
        ),
      );

      // Admin cannot remove Debtor while unsettled
      await authRepo.login(email: 'admin.inv@example.com', password: pwd);
      expect(
        () => groupRepo.removeMember(
          groupId: group.id,
          memberId: debtorMember.id,
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.memberHasBalance,
          ),
        ),
      );

      // Admin cannot delete group
      expect(
        () => groupRepo.deleteGroup(group.id),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.forbidden),
        ),
      );

      // Owner CAN remove unsettled Debtor AND cancel pending settlement/notifications
      await authRepo.login(email: 'owner.inv@example.com', password: pwd);
      await groupRepo.removeMember(
        groupId: group.id,
        memberId: debtorMember.id,
      );
      final afterRemoveDebtor = groupRepo.getGroupDetail(group.id);
      expect(
        afterRemoveDebtor.members
            .firstWhere((m) => m.id == debtorMember.id)
            .status,
        MemberStatus.removed,
      );
      expect(
        afterRemoveDebtor.settlements
            .firstWhere((s) => s.id == pendingStl.id)
            .status,
        SettlementStatus.rejected,
      );
      final ownerNotifs = notifRepo.listNotifications();
      expect(
        ownerNotifs
            .firstWhere((n) => n.entityId == pendingStl.id)
            .metadata?['status'],
        'rejected',
      );

      // Owner CAN remove Admin directly
      await groupRepo.removeMember(
        groupId: group.id,
        memberId: adminMember.id,
      );
      expect(
        groupRepo
            .getGroupDetail(group.id)
            .members
            .firstWhere((m) => m.id == adminMember.id)
            .status,
        MemberStatus.removed,
      );

      // Owner CAN delete the group directly even with unsettled ledger
      await groupRepo.deleteGroup(group.id);
      expect(
        groupRepo.listGroups().any((g) => g.group.id == group.id),
        isFalse,
      );
      expect(
        () => groupRepo.getGroupDetail(group.id),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.notFound),
        ),
      );
    });

    test('Invite link claim binds placeholder member while preserving splits', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final authRepo = LocalAuthRepository(db);
      final groupRepo = LocalGroupRepository(db);

      final preview = groupRepo.previewInvite(SeedData.demoInviteRawToken);
      expect(preview.claimMemberName, 'Chen Wei');
      expect(preview.isUsable, isTrue);

      final reg = await authRepo.register(
        name: 'Chen Wei Account',
        email: 'chen@example.com',
        password: 'StrongPassword#2026',
        phone: '9876500222',
      );
      await authRepo.verifyEmail(
        email: 'chen@example.com',
        code: reg.simulatedOtpCode!,
      );

      final joinedGroupId = await groupRepo.acceptInvite(
        rawToken: SeedData.demoInviteRawToken,
      );
      expect(joinedGroupId, 'grp_goa');

      final detail = groupRepo.getGroupDetail('grp_goa');
      expect(detail.callerMember.id, 'gm_goa_chen');
      expect(detail.callerMember.isPlaceholder, isFalse);
      expect(detail.balances.byMemberId('gm_goa_chen')!.owedPaise, greaterThan(0));
    });

    test('Loan overpayment throws OVERPAYMENT and full payment closes loan', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final loanRepo = LocalLoanRepository(db);

      final detail = loanRepo.getLoanDetail('loan_1');
      expect(detail.outstandingPaise, 300000);

      expect(
        () => loanRepo.recordRepayment(
          loanId: 'loan_1',
          amountPaise: 300001,
          paidOn: '2026-12-11',
          idempotencyKey: 'lp-over',
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.overpayment),
        ),
      );

      await loanRepo.recordRepayment(
        loanId: 'loan_1',
        amountPaise: 300000,
        paidOn: '2026-12-11',
        idempotencyKey: 'lp-exact',
      );

      final closed = loanRepo.getLoanDetail('loan_1');
      expect(closed.outstandingPaise, 0);
      expect(closed.isClosed, isTrue);
    });

    test('Notifications never go to the actor who triggered the event', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final groupRepo = LocalGroupRepository(db);
      final notifRepo = LocalNotificationRepository(db);

      final beforeCount = notifRepo.listNotifications().length;
      final detail = groupRepo.getGroupDetail('grp_flat');
      await groupRepo.createExpense(
        groupId: 'grp_flat',
        title: 'Cleaning supplies',
        totalPaise: 60000,
        splitType: SplitType.equal,
        categoryId: 'cat_home',
        expenseDate: '2026-12-11',
        payers: [ExpensePayer(memberId: detail.callerMember.id, paidPaise: 60000)],
        splitInputs: detail.members
            .where((m) => m.isActive)
            .map((m) => SplitParticipantInput(memberId: m.id))
            .toList(),
        idempotencyKey: 'ntf-check-1',
      );

      expect(notifRepo.listNotifications().length, beforeCount);
      final bilalNotifs = db.notifications
          .where((n) => n.userId == 'usr_demo_bilal' && n.title.contains('Flat 402'))
          .toList();
      expect(bilalNotifs.length, 1);
    });

    test('Deleting account anonymises user while keeping group balances intact', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final authRepo = LocalAuthRepository(db);
      final groupRepo = LocalGroupRepository(db);

      final beforeDetail = groupRepo.getGroupDetail('grp_goa');
      final beforeTotal = beforeDetail.balances.groupTotalPaise;

      await authRepo.deleteAccount(password: SeedData.demoPassword);
      expect(authRepo.currentUser, isNull);

      // Sign in as Asha and confirm group ledger math still sums cleanly to 0.
      await authRepo.login(
        email: 'asha@hisaab.in',
        password: SeedData.demoPassword,
      );
      final afterDetail = groupRepo.getGroupDetail('grp_goa');
      expect(afterDetail.balances.groupTotalPaise, beforeTotal);
      final deletedMember = afterDetail.members.firstWhere((m) => m.id == 'gm_goa_aarav');
      expect(deletedMember.displayName, 'Deleted user');
    });

    test('Rejects duplicate email or duplicate phone on registration with clear message', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: false);
      final authRepo = LocalAuthRepository(db);
      const pw = 'StrongPassword#2026';

      final first = await authRepo.register(
        name: 'Priya',
        email: 'priya@example.com',
        password: pw,
        phone: '9876543210',
      );
      await authRepo.verifyEmail(
        email: 'priya@example.com',
        code: first.simulatedOtpCode!,
      );
      await authRepo.logout();

      // Mandatory & exact 10-digit phone validation at registration
      await expectLater(
        authRepo.register(
          name: 'Bad',
          email: 'bad@example.com',
          password: pw,
          phone: '',
        ),
        throwsA(
          isA<AppException>().having((e) => e.message, 'message', contains('required')),
        ),
      );
      for (final invalidPhone in ['98765', '09876543210', '+919876543210']) {
        await expectLater(
          authRepo.register(
            name: 'Bad',
            email: 'bad@example.com',
            password: pw,
            phone: invalidPhone,
          ),
          throwsA(
            isA<AppException>().having((e) => e.message, 'message', contains('10 digits')),
          ),
        );
      }

      // Duplicate phone rejected
      await expectLater(
        authRepo.register(
          name: 'Other',
          email: 'other@example.com',
          password: pw,
          phone: '9876543210',
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('phone number already exists'),
          ),
        ),
      );

      // Login works with BOTH 10-digit phone number AND email address
      final byPhone = await authRepo.login(email: '9876543210', password: pw);
      expect(byPhone.user.email, 'priya@example.com');
      await authRepo.logout();

      final byEmail = await authRepo.login(email: 'priya@example.com', password: pw);
      expect(byEmail.user.email, 'priya@example.com');
      await authRepo.logout();

      await expectLater(
        authRepo.register(
          name: 'Other',
          email: 'priya@example.com',
          password: pw,
          phone: '9123456789',
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('email already exists'),
          ),
        ),
      );

      await expectLater(
        authRepo.register(
          name: 'Other',
          email: 'priya@example.com',
          password: pw,
          phone: '9876543210',
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('email and phone number already exists'),
          ),
        ),
      );
    });

    test('Opening a notification deletes it immediately and deleting a group deletes all group notifications', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: false);
      final authRepo = LocalAuthRepository(db);
      final groupRepo = LocalGroupRepository(db);
      final notifRepo = LocalNotificationRepository(db);
      const pw = 'StrongPassword#2026';

      final ownerReg = await authRepo.register(
        name: 'Owner',
        email: 'owner.ntfdel@example.com',
        password: pw,
        phone: '9444444441',
      );
      await authRepo.verifyEmail(
        email: 'owner.ntfdel@example.com',
        code: ownerReg.simulatedOtpCode!,
      );
      final ownerId = authRepo.currentUser!.id;

      final friendReg = await authRepo.register(
        name: 'Friend',
        email: 'friend.ntfdel@example.com',
        password: pw,
        phone: '9444444442',
      );
      await authRepo.verifyEmail(
        email: 'friend.ntfdel@example.com',
        code: friendReg.simulatedOtpCode!,
      );
      final friendId = authRepo.currentUser!.id;

      await authRepo.login(email: 'owner.ntfdel@example.com', password: pw);
      final grp = await groupRepo.createGroup(
        name: 'Delete Notifs Trip',
        type: GroupType.trip,
        emoji: '🏝️',
        memberUserIds: [friendId],
      );
      final detail = groupRepo.getGroupDetail(grp.id);
      final ownerMember = detail.members.firstWhere((m) => m.userId == ownerId);
      final friendMember = detail.members.firstWhere((m) => m.userId == friendId);

      // Add 2 expenses -> creates 2 unread notifications for Friend
      await groupRepo.createExpense(
        groupId: grp.id,
        title: 'Snacks',
        totalPaise: 20000,
        splitType: SplitType.equal,
        categoryId: 'cat_food',
        expenseDate: '2026-12-17',
        payers: [ExpensePayer(memberId: ownerMember.id, paidPaise: 20000)],
        splitInputs: [
          SplitParticipantInput(memberId: ownerMember.id),
          SplitParticipantInput(memberId: friendMember.id),
        ],
        idempotencyKey: 'ntfdel-exp-1',
      );
      await groupRepo.createExpense(
        groupId: grp.id,
        title: 'Taxi',
        totalPaise: 30000,
        splitType: SplitType.equal,
        categoryId: 'cat_transport',
        expenseDate: '2026-12-17',
        payers: [ExpensePayer(memberId: ownerMember.id, paidPaise: 30000)],
        splitInputs: [
          SplitParticipantInput(memberId: ownerMember.id),
          SplitParticipantInput(memberId: friendMember.id),
        ],
        idempotencyKey: 'ntfdel-exp-2',
      );

      await authRepo.login(email: 'friend.ntfdel@example.com', password: pw);
      final friendBefore = notifRepo.listNotifications();
      expect(friendBefore.where((n) => n.groupId == grp.id).length, greaterThanOrEqualTo(2));
      final opened = friendBefore.first;

      // Deleting (opening) a single notification removes ONLY that notification immediately
      await notifRepo.deleteNotification(opened.id);
      final friendAfterOpen = notifRepo.listNotifications();
      expect(friendAfterOpen.any((n) => n.id == opened.id), isFalse);
      expect(friendAfterOpen.any((n) => n.groupId == grp.id), isTrue);

      // Deleting the group wipes ALL remaining notifications related to that group for all users
      await authRepo.login(email: 'owner.ntfdel@example.com', password: pw);
      await groupRepo.deleteGroup(grp.id);

      await authRepo.login(email: 'friend.ntfdel@example.com', password: pw);
      expect(
        notifRepo.listNotifications().where((n) => n.groupId == grp.id),
        isEmpty,
      );
      expect(notifRepo.unreadCount(), 0);
    });

    test('Direct 1-to-1 split reuses existing thread across participants and enforces multi-person guards', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: false);
      final authRepo = LocalAuthRepository(db);
      final groupRepo = LocalGroupRepository(db);
      const pw = 'StrongPassword#2026';

      final u1Reg = await authRepo.register(
        name: 'Shivam Singh',
        email: 'shivam1.direct@example.com',
        password: pw,
        phone: '9555555501',
      );
      await authRepo.verifyEmail(
        email: 'shivam1.direct@example.com',
        code: u1Reg.simulatedOtpCode!,
      );
      final u1Id = authRepo.currentUser!.id;

      final u2Reg = await authRepo.register(
        name: 'Shivam Verma',
        email: 'shivam2.direct@example.com',
        password: pw,
        phone: '9555555502',
      );
      await authRepo.verifyEmail(
        email: 'shivam2.direct@example.com',
        code: u2Reg.simulatedOtpCode!,
      );
      final u2Id = authRepo.currentUser!.id;

      await authRepo.login(email: 'shivam1.direct@example.com', password: pw);
      final d1 = await groupRepo.createGroup(
        kind: GroupKind.direct,
        name: '',
        type: GroupType.friends,
        emoji: '💬',
        memberUserIds: [u2Id],
      );
      expect(d1.isDirect, isTrue);

      // Creating a direct split from the other user's side reuses the same thread ID
      await authRepo.login(email: 'shivam2.direct@example.com', password: pw);
      final d2 = await groupRepo.createGroup(
        kind: GroupKind.direct,
        name: '',
        type: GroupType.friends,
        emoji: '💬',
        memberUserIds: [u1Id],
      );
      expect(d2.id, d1.id);

      final directItem = groupRepo.listGroups(kind: GroupKind.direct).single;
      expect(directItem.displayTitle, 'Shivam Singh');
      expect(groupRepo.listGroups(kind: GroupKind.group), isEmpty);

      // Multi-person actions throw badRequest on 1-to-1 splits even for the creator/owner
      await authRepo.login(email: 'shivam1.direct@example.com', password: pw);
      await expectLater(
        () => groupRepo.addPlaceholderMember(groupId: d1.id, name: 'Third'),
        throwsA(
          isA<AppException>()
              .having((e) => e.code, 'code', AppErrorCode.badRequest),
        ),
      );
      await expectLater(
        () => groupRepo.createInvite(groupId: d1.id, expiryDays: 7),
        throwsA(
          isA<AppException>()
              .having((e) => e.code, 'code', AppErrorCode.badRequest),
        ),
      );
    });

    test(
      'Group & 1-to-1 owner delete makes group read-only for members and supports leave without disturbing history',
      () async {
        final db = LocalHisaabDatabase.inMemory(seedDemo: false);
        final authRepo = LocalAuthRepository(db);
        final groupRepo = LocalGroupRepository(db);
        const pw = 'StrongPassword#2026';

        final ownerReg = await authRepo.register(
          name: 'Shivam Owner',
          email: 'shivam.ownerdel@example.com',
          password: pw,
          phone: '9666660001',
        );
        await authRepo.verifyEmail(
          email: 'shivam.ownerdel@example.com',
          code: ownerReg.simulatedOtpCode!,
        );
        final ownerId = authRepo.currentUser!.id;

        final mem1Reg = await authRepo.register(
          name: 'Amit Member',
          email: 'amit.memdel@example.com',
          password: pw,
          phone: '9666660002',
        );
        await authRepo.verifyEmail(
          email: 'amit.memdel@example.com',
          code: mem1Reg.simulatedOtpCode!,
        );
        final mem1Id = authRepo.currentUser!.id;

        final mem2Reg = await authRepo.register(
          name: 'Neha Member',
          email: 'neha.memdel@example.com',
          password: pw,
          phone: '9666660003',
        );
        await authRepo.verifyEmail(
          email: 'neha.memdel@example.com',
          code: mem2Reg.simulatedOtpCode!,
        );
        final mem2Id = authRepo.currentUser!.id;

        await authRepo.login(
          email: 'shivam.ownerdel@example.com',
          password: pw,
        );
        final grp = await groupRepo.createGroup(
          name: 'Read Only Trip',
          type: GroupType.trip,
          emoji: '🏝️',
          memberUserIds: [mem1Id, mem2Id],
        );
        final detail = groupRepo.getGroupDetail(grp.id);
        final ownerMem = detail.members.firstWhere((m) => m.userId == ownerId);
        final m1Mem = detail.members.firstWhere((m) => m.userId == mem1Id);
        final m2Mem = detail.members.firstWhere((m) => m.userId == mem2Id);

        final exp = await groupRepo.createExpense(
          groupId: grp.id,
          title: 'Hotel',
          totalPaise: 300000,
          splitType: SplitType.equal,
          categoryId: 'cat_travel',
          expenseDate: '2026-12-17',
          payers: [ExpensePayer(memberId: ownerMem.id, paidPaise: 300000)],
          splitInputs: [
            SplitParticipantInput(memberId: ownerMem.id),
            SplitParticipantInput(memberId: m1Mem.id),
            SplitParticipantInput(memberId: m2Mem.id),
          ],
          idempotencyKey: 'del-ro-exp-1',
        );

        // Non-owner cannot delete
        await authRepo.login(email: 'amit.memdel@example.com', password: pw);
        await expectLater(
          () => groupRepo.deleteGroup(grp.id),
          throwsA(
            isA<AppException>()
                .having((e) => e.code, 'code', AppErrorCode.forbidden),
          ),
        );

        // Owner deletes group
        await authRepo.login(
          email: 'shivam.ownerdel@example.com',
          password: pw,
        );
        await groupRepo.deleteGroup(grp.id);
        expect(groupRepo.listGroups(), isEmpty);

        // Non-owner sees read-only deleted state + history, and mutations throw groupDeleted
        await authRepo.login(email: 'amit.memdel@example.com', password: pw);
        final visibleItems = groupRepo.listGroups();
        expect(visibleItems, hasLength(1));
        expect(visibleItems.first.group.status, GroupStatus.deleted);
        expect(visibleItems.first.group.deletedByName, 'Shivam Owner');
        expect(groupRepo.listGroups(status: GroupStatus.active), isEmpty);

        final deletedDetail = groupRepo.getGroupDetail(grp.id);
        expect(deletedDetail.expenses.single.id, exp.id);

        await expectLater(
          () => groupRepo.createExpense(
            groupId: grp.id,
            title: 'Blocked',
            totalPaise: 10000,
            splitType: SplitType.equal,
            categoryId: 'cat_food',
            expenseDate: '2026-12-17',
            payers: [ExpensePayer(memberId: m1Mem.id, paidPaise: 10000)],
            splitInputs: [
              SplitParticipantInput(memberId: m1Mem.id),
              SplitParticipantInput(memberId: m2Mem.id),
            ],
            idempotencyKey: 'del-ro-exp-2',
          ),
          throwsA(
            isA<AppException>()
                .having((e) => e.code, 'code', AppErrorCode.groupDeleted),
          ),
        );
        await expectLater(
          () => groupRepo.addPlaceholderMember(groupId: grp.id, name: 'Ghost'),
          throwsA(
            isA<AppException>()
                .having((e) => e.code, 'code', AppErrorCode.groupDeleted),
          ),
        );

        // Leave deleted group succeeds despite non-zero balance, while Neha still keeps her history
        await groupRepo.leaveGroup(grp.id);
        expect(groupRepo.listGroups(), isEmpty);

        await authRepo.login(email: 'neha.memdel@example.com', password: pw);
        expect(groupRepo.listGroups(), hasLength(1));
        expect(groupRepo.getGroupDetail(grp.id).expenses.single.totalPaise, 300000);

        // 1-to-1 deletion follows same rules
        await authRepo.login(
          email: 'shivam.ownerdel@example.com',
          password: pw,
        );
        final direct = await groupRepo.createGroup(
          kind: GroupKind.direct,
          name: '',
          type: GroupType.friends,
          emoji: '💬',
          memberUserIds: [mem1Id],
        );
        await authRepo.login(email: 'amit.memdel@example.com', password: pw);
        await expectLater(
          () => groupRepo.deleteGroup(direct.id),
          throwsA(
            isA<AppException>()
                .having((e) => e.code, 'code', AppErrorCode.forbidden),
          ),
        );
        await authRepo.login(
          email: 'shivam.ownerdel@example.com',
          password: pw,
        );
        await groupRepo.deleteGroup(direct.id);
        await authRepo.login(email: 'amit.memdel@example.com', password: pw);
        expect(groupRepo.getGroupDetail(direct.id).group.isDeleted, isTrue);
        await groupRepo.leaveGroup(direct.id);
        expect(groupRepo.listGroups().where((g) => g.group.id == direct.id), isEmpty);
      },
    );

    test(
      'Guest members support user-specific custom names, zero duplicate GuestUser rows, and OTP-only account linking',
      () async {
        final db = LocalHisaabDatabase.inMemory(seedDemo: false);
        final authRepo = LocalAuthRepository(db);
        final groupRepo = LocalGroupRepository(db);
        const pw = 'StrongPassword#2026';

        final shivamReg = await authRepo.register(
          name: 'Shivam',
          email: 'shivam.g@example.com',
          password: pw,
          phone: '9777770001',
        );
        await authRepo.verifyEmail(
          email: 'shivam.g@example.com',
          code: shivamReg.simulatedOtpCode!,
        );

        final amitReg = await authRepo.register(
          name: 'Amit',
          email: 'amit.g@example.com',
          password: pw,
          phone: '9777770002',
        );
        await authRepo.verifyEmail(
          email: 'amit.g@example.com',
          code: amitReg.simulatedOtpCode!,
        );
        final amitId = authRepo.currentUser!.id;

        await authRepo.login(email: 'shivam.g@example.com', password: pw);
        const rahulPhone = '9777770099';
        final grp = await groupRepo.createGroup(
          name: 'Guest Split Group',
          type: GroupType.home,
          emoji: '🏡',
          memberUserIds: [amitId],
          guestMembers: const [
            GuestMemberInput(name: 'Rahul Office', phone: rahulPhone),
          ],
        );
        var detail = groupRepo.getGroupDetail(grp.id);
        final shivamMem = detail.members.firstWhere((m) => m.displayName == 'Shivam');
        final amitMem = detail.members.firstWhere((m) => m.userId == amitId);
        final rahulGuestMem = detail.members.firstWhere((m) => m.isGuest);
        expect(rahulGuestMem.displayName, 'Rahul Office');

        // Amit sets his own user-specific custom name and creates a direct split using the same phone
        await authRepo.login(email: 'amit.g@example.com', password: pw);
        final renamed = await groupRepo.updateMemberContactName(
          groupId: grp.id,
          memberId: rahulGuestMem.id,
          name: 'Rahul Friend',
        );
        expect(renamed.displayName, 'Rahul Friend');
        final direct = await groupRepo.createGroup(
          kind: GroupKind.direct,
          name: '',
          type: GroupType.friends,
          emoji: '💬',
          guestMembers: const [
            GuestMemberInput(name: 'Rahul Friend', phone: rahulPhone),
          ],
        );
        expect(db.guestUsers.where((g) => g.phone == '+91$rahulPhone'), hasLength(1));

        // Shivam still sees Rahul Office
        await authRepo.login(email: 'shivam.g@example.com', password: pw);
        expect(
          groupRepo
              .getGroupDetail(grp.id)
              .members
              .firstWhere((m) => m.id == rahulGuestMem.id)
              .displayName,
          'Rahul Office',
        );

        // Add ₹3,000 equal expense -> Rahul owes ₹1,000
        await groupRepo.createExpense(
          groupId: grp.id,
          title: 'Electricity',
          totalPaise: 300000,
          splitType: SplitType.equal,
          categoryId: 'cat_bills',
          expenseDate: '2026-12-17',
          payers: [ExpensePayer(memberId: shivamMem.id, paidPaise: 300000)],
          splitInputs: [
            SplitParticipantInput(memberId: shivamMem.id),
            SplitParticipantInput(memberId: amitMem.id),
            SplitParticipantInput(memberId: rahulGuestMem.id),
          ],
          idempotencyKey: 'guest-local-exp-1',
        );

        // Unverified signup MUST NOT link guest account
        final rahulReg = await authRepo.register(
          name: 'Rahul Sharma',
          email: 'rahul.sharma@example.com',
          password: pw,
          phone: rahulPhone,
        );
        expect(db.guestUsers.single.linkedUserId, isNull);

        // OTP verification links guest -> Rahul automatically & idempotently
        await authRepo.verifyEmail(
          email: 'rahul.sharma@example.com',
          code: rahulReg.simulatedOtpCode!,
        );
        final rahulId = authRepo.currentUser!.id;
        expect(db.guestUsers.single.linkedUserId, rahulId);
        db.linkVerifiedUserAccountLocal(rahulId);
        expect(
          db.groupMembers.where((m) => m.groupId == grp.id && m.userId == rahulId),
          hasLength(1),
        );

        final rahulGroups = groupRepo.listGroups();
        expect(rahulGroups.map((g) => g.group.id), containsAll([grp.id, direct.id]));
        final rahulDetail = groupRepo.getGroupDetail(grp.id);
        expect(
          rahulDetail.members.firstWhere((m) => m.userId == rahulId).displayName,
          'Rahul Sharma',
        );
        expect(
          rahulDetail.balances.byMemberId(rahulGuestMem.id)?.netPaise,
          -100000,
        );

        // Shivam & Amit keep their separate custom contact names after linking
        await authRepo.login(email: 'shivam.g@example.com', password: pw);
        expect(
          groupRepo
              .getGroupDetail(grp.id)
              .members
              .firstWhere((m) => m.userId == rahulId)
              .displayName,
          'Rahul Office',
        );
        await authRepo.login(email: 'amit.g@example.com', password: pw);
        expect(
          groupRepo
              .getGroupDetail(grp.id)
              .members
              .firstWhere((m) => m.userId == rahulId)
              .displayName,
          'Rahul Friend',
        );
      },
    );
  });
}
