import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/local_auth_repository.dart';
import 'package:hisaab/data/local_database.dart';
import 'package:hisaab/data/local_group_repository.dart';
import 'package:hisaab/data/local_loan_repository.dart';
import 'package:hisaab/data/local_notification_repository.dart';
import 'package:hisaab/data/local_personal_repository.dart';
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

    test('Optimistic version conflict rejects stale expense edits', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final groupRepo = LocalGroupRepository(db);
      final detail = groupRepo.getGroupDetail('grp_goa');
      final exp = detail.expenses.first;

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

    test('Member with non-zero net balance cannot be removed or leave', () async {
      final db = LocalHisaabDatabase.inMemory(seedDemo: true);
      final groupRepo = LocalGroupRepository(db);

      expect(
        () => groupRepo.removeMember(
          groupId: 'grp_goa',
          memberId: 'gm_goa_bilal',
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.memberHasBalance,
          ),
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
  });
}
