import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisaab/app/theme.dart';
import 'package:hisaab/data/local_auth_repository.dart';
import 'package:hisaab/data/local_database.dart';
import 'package:hisaab/data/local_group_repository.dart';
import 'package:hisaab/data/local_loan_repository.dart';
import 'package:hisaab/data/local_notification_repository.dart';
import 'package:hisaab/data/local_personal_repository.dart';
import 'package:hisaab/data/local_report_repository.dart';
import 'package:hisaab/domain/dates.dart';
import 'package:hisaab/domain/errors.dart';
import 'package:hisaab/domain/models.dart';
import 'package:hisaab/domain/split_calculator.dart';
import 'package:hisaab/state/providers.dart';
import 'package:hisaab/ui/screens/dashboard/dashboard_screen.dart';
import 'package:hisaab/ui/screens/secondary/notifications_screen.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Future<({
    LocalHisaabDatabase db,
    LocalAuthRepository authRepo,
    LocalPersonalRepository personalRepo,
    LocalGroupRepository groupRepo,
    LocalNotificationRepository notifRepo,
    LocalReportRepository reportRepo,
    String groupId,
    String memberAId,
    String memberBId,
    String personAEmail,
    String personBEmail,
  })> setupTwoUserGroupScenario() async {
    final db = LocalHisaabDatabase.inMemory(seedDemo: false);
    final authRepo = LocalAuthRepository(db);
    final personalRepo = LocalPersonalRepository(db);
    final loanRepo = LocalLoanRepository(db);
    final groupRepo = LocalGroupRepository(db);
    final notifRepo = LocalNotificationRepository(db);
    final reportRepo = LocalReportRepository(
      db,
      personalRepo,
      loanRepo,
      groupRepo,
      authRepo: authRepo,
    );

    const password = 'StrongPassword#2026';
    const personBEmail = 'personb@example.com';
    const personAEmail = 'persona@example.com';

    // Register & verify Person A
    final regA = await authRepo.register(
      name: 'Person A',
      email: personAEmail,
      password: password,
      phone: '9876500001',
    );
    await authRepo.verifyEmail(email: personAEmail, code: regA.simulatedOtpCode!);
    final personAUser = authRepo.currentUser!;
    await authRepo.logout();

    // Register & verify Person B
    final regB = await authRepo.register(
      name: 'Person B',
      email: personBEmail,
      password: password,
      phone: '9876500002',
    );
    await authRepo.verifyEmail(email: personBEmail, code: regB.simulatedOtpCode!);

    // Person B creates group with Person A directly via phone search
    final foundA = await groupRepo.searchUserByPhone('9876500001');
    expect(foundA, isNotNull);
    final group = await groupRepo.createGroup(
      name: 'Trip Split',
      type: GroupType.trip,
      emoji: '🧳',
      memberUserIds: [personAUser.id],
    );
    final detail = groupRepo.getGroupDetail(group.id);
    final memberBId = detail.callerMember.id;
    final memberAId =
        detail.members.firstWhere((m) => m.userId == personAUser.id).id;

    // Person B adds a ₹2,000 group expense split 50/50 -> Person A owes ₹1,000 to Person B
    final expCat = personalRepo
        .listCategories()
        .firstWhere((c) => c.kind == TransactionKind.expense);
    await groupRepo.createExpense(
      groupId: group.id,
      title: 'Hotel Stay',
      totalPaise: 200000,
      splitType: SplitType.equal,
      categoryId: expCat.id,
      expenseDate: CalendarDate.today(),
      payers: [ExpensePayer(memberId: memberBId, paidPaise: 200000)],
      splitInputs: [
        SplitParticipantInput(memberId: memberBId),
        SplitParticipantInput(memberId: memberAId),
      ],
      idempotencyKey: 'hotel-1',
    );

    return (
      db: db,
      authRepo: authRepo,
      personalRepo: personalRepo,
      groupRepo: groupRepo,
      notifRepo: notifRepo,
      reportRepo: reportRepo,
      groupId: group.id,
      memberAId: memberAId,
      memberBId: memberBId,
      personAEmail: personAEmail,
      personBEmail: personBEmail,
    );
  }

  group('Group Settlement Confirmation & Home Calculations', () {
    test('enforces confirmation workflow, rejection, duplicate prevention, and Home income/expense rules', () async {
      final ctx = await setupTwoUserGroupScenario();
      const password = 'StrongPassword#2026';
      final monthKey = CalendarDate.currentMonthKey();

      // Person B initiates a ₹1,000 settlement request -> stays pending
      final stl1 = await ctx.groupRepo.recordSettlement(
        groupId: ctx.groupId,
        fromMemberId: ctx.memberAId,
        toMemberId: ctx.memberBId,
        amountPaise: 100000,
        settledOn: CalendarDate.today(),
        note: 'Room share',
        idempotencyKey: 'stl-req-1',
      );
      expect(stl1.status, SettlementStatus.pending);

      // Duplicate pending request fails cleanly with CONFLICT
      expect(
        () => ctx.groupRepo.recordSettlement(
          groupId: ctx.groupId,
          fromMemberId: ctx.memberAId,
          toMemberId: ctx.memberBId,
          amountPaise: 100000,
          settledOn: CalendarDate.today(),
          idempotencyKey: 'stl-req-dup',
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.conflict),
        ),
      );

      // Scenario 4: While pending, balances and Home income/expenses remain unaffected
      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 100000);
      final dashBPending = ctx.reportRepo.getDashboard(monthKey);
      expect(dashBPending.monthSummary.incomePaise, 0);
      expect(dashBPending.monthSummary.expensePaise, 200000);

      // Non-payer (Person B) cannot confirm or reject
      expect(
        () => ctx.groupRepo.confirmSettlement(
          groupId: ctx.groupId,
          settlementId: stl1.id,
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.forbidden),
        ),
      );

      // Switch to Person A (the payer)
      await ctx.authRepo.login(email: ctx.personAEmail, password: password);
      final aNotifs = ctx.notifRepo.listNotifications();
      final reqNotif = aNotifs.firstWhere(
        (n) => n.type == NotificationType.settlementRequest && n.entityId == stl1.id,
      );
      expect(reqNotif.body, contains('Person B'));
      expect(reqNotif.body, contains('Person A'));
      expect(reqNotif.body, contains('Trip Split'));
      expect(reqNotif.body, contains('Hotel Stay'));

      // Scenario 3: Person A rejects request -> outstanding stays ₹1,000, no balance/income/expense change
      final rejected = await ctx.groupRepo.rejectSettlement(
        groupId: ctx.groupId,
        settlementId: stl1.id,
        note: 'Need split check',
      );
      expect(rejected.status, SettlementStatus.rejected);
      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 100000);

      // Switch back to Person B and send new request
      await ctx.authRepo.login(email: ctx.personBEmail, password: password);
      final stl2 = await ctx.groupRepo.recordSettlement(
        groupId: ctx.groupId,
        fromMemberId: ctx.memberAId,
        toMemberId: ctx.memberBId,
        amountPaise: 100000,
        settledOn: CalendarDate.today(),
        note: 'Final settle',
        idempotencyKey: 'stl-req-2',
      );

      // Scenario 2, 5, 6: Person A confirms -> cannot re-confirm -> balances 0, A expense unchanged
      await ctx.authRepo.login(email: ctx.personAEmail, password: password);
      final confirmed = await ctx.groupRepo.confirmSettlement(
        groupId: ctx.groupId,
        settlementId: stl2.id,
      );
      expect(confirmed.status, SettlementStatus.completed);

      expect(
        () => ctx.groupRepo.confirmSettlement(
          groupId: ctx.groupId,
          settlementId: stl2.id,
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.conflict),
        ),
      );

      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 0);
      final dashAAfter = ctx.reportRepo.getDashboard(monthKey);
      expect(dashAAfter.monthSummary.incomePaise, 0);
      expect(dashAAfter.monthSummary.expensePaise, 0);

      // Scenario 5 & 7 for Person B: Income +₹1,000, Expense remains ₹2,000 (not double-counted)
      await ctx.authRepo.login(email: ctx.personBEmail, password: password);
      final dashBAfter = ctx.reportRepo.getDashboard(monthKey);
      expect(dashBAfter.monthSummary.incomePaise, 100000);
      expect(dashBAfter.monthSummary.expensePaise, 200000);
      expect(dashBAfter.youAreOwedGroupsPaise, 0);
      expect(dashBAfter.youOweGroupsPaise, 0);
      expect(
        dashBAfter.recentGroupActivities.map((a) => a.action),
        containsAll([
          GroupActivityAction.expenseAdded,
          GroupActivityAction.settlementRequested,
          GroupActivityAction.settlementRejected,
          GroupActivityAction.settlementConfirmed,
        ]),
      );
    });

    testWidgets('Notifications screen confirms settlement & Dashboard displays Total Income, Total Expenses, and Group Activities',
        (WidgetTester tester) async {
      final ctx = await setupTwoUserGroupScenario();
      const password = 'StrongPassword#2026';

      // Person B initiates ₹1,000 request
      await ctx.groupRepo.recordSettlement(
        groupId: ctx.groupId,
        fromMemberId: ctx.memberAId,
        toMemberId: ctx.memberBId,
        amountPaise: 100000,
        settledOn: CalendarDate.today(),
        idempotencyKey: 'widget-stl-1',
      );

      // Sign in as Person A & pump NotificationsScreen
      await ctx.authRepo.login(email: ctx.personAEmail, password: password);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(ctx.db)],
          child: MaterialApp(
            theme: HisaabTheme.light(),
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Confirm Settlement'), findsOneWidget);
      expect(find.text('Reject Settlement'), findsOneWidget);

      await tester.tap(find.text('Confirm Settlement'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Settlement'), findsNothing);
      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 0);

      // Switch to Person B & pump DashboardScreen
      await ctx.authRepo.login(email: ctx.personBEmail, password: password);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(ctx.db)],
          child: MaterialApp(
            theme: HisaabTheme.light(),
            home: const Scaffold(body: DashboardScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total Income'), findsOneWidget);
      expect(find.text('Total Expenses'), findsOneWidget);
      expect(find.text('Group Activities'), findsOneWidget);
      expect(find.text('₹1,000.00'), findsWidgets);
      expect(find.text('₹2,000.00'), findsWidgets);
    });
  });
}
