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
import 'package:hisaab/ui/screens/groups/group_balances_screen.dart';
import 'package:hisaab/ui/screens/groups/group_settle_screen.dart';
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
    test('enforces sender-initiated requests, recipient-only confirmation/rejection, partial/over-limit checks, and Home income/expense rules', () async {
      final ctx = await setupTwoUserGroupScenario();
      const password = 'StrongPassword#2026';
      final monthKey = CalendarDate.currentMonthKey();

      // Receiver (Person B) or unauthorized user CANNOT send settlement on Person A's behalf (403)
      expect(
        () => ctx.groupRepo.recordSettlement(
          groupId: ctx.groupId,
          fromMemberId: ctx.memberAId,
          toMemberId: ctx.memberBId,
          amountPaise: 100000,
          settledOn: CalendarDate.today(),
          idempotencyKey: 'stl-spoof-b',
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.forbidden),
        ),
      );

      // Login as Person A (the payer who owes ₹1,000 to Person B)
      await ctx.authRepo.login(email: ctx.personAEmail, password: password);

      // Over-settlement (> ₹1,000 outstanding) is blocked cleanly
      expect(
        () => ctx.groupRepo.recordSettlement(
          groupId: ctx.groupId,
          fromMemberId: ctx.memberAId,
          toMemberId: ctx.memberBId,
          amountPaise: 150000,
          settledOn: CalendarDate.today(),
          idempotencyKey: 'stl-over-1',
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.validationFailed),
        ),
      );

      // Scenario 1: Person A initiates a ₹1,000 settlement request to Person B -> stays pending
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
      expect(stl1.fromUserId, isNotNull);
      expect(stl1.toUserId, isNotNull);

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

      // Person A (sender) did NOT receive a settlement_request notification and CANNOT confirm/reject own request
      expect(
        ctx.notifRepo.listNotifications().any(
              (n) => n.type == NotificationType.settlementRequest && n.entityId == stl1.id,
            ),
        isFalse,
      );
      expect(
        () => ctx.groupRepo.confirmSettlement(
          groupId: ctx.groupId,
          settlementId: stl1.id,
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.forbidden),
        ),
      );
      expect(
        () => ctx.groupRepo.rejectSettlement(
          groupId: ctx.groupId,
          settlementId: stl1.id,
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.forbidden),
        ),
      );

      // Switch to Person B (designated recipient)
      await ctx.authRepo.login(email: ctx.personBEmail, password: password);

      // While pending, balances and Home income/expenses remain unaffected
      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 100000);
      final dashBPending = ctx.reportRepo.getDashboard(monthKey);
      expect(dashBPending.monthSummary.incomePaise, 0);
      expect(dashBPending.monthSummary.expensePaise, 200000);

      // Person B received the confirmation notification with sender, amount, group & expense details
      final bNotifs = ctx.notifRepo.listNotifications();
      final reqNotif = bNotifs.firstWhere(
        (n) => n.type == NotificationType.settlementRequest && n.entityId == stl1.id,
      );
      expect(reqNotif.body, contains('Person A'));
      expect(reqNotif.body, contains('₹1,000.00'));
      expect(reqNotif.body, contains('Trip Split'));

      // Scenario 3: Person B rejects request -> outstanding stays ₹1,000, cannot confirm a rejected request
      final rejected = await ctx.groupRepo.rejectSettlement(
        groupId: ctx.groupId,
        settlementId: stl1.id,
        note: 'Not received yet',
      );
      expect(rejected.status, SettlementStatus.rejected);
      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 100000);
      expect(
        () => ctx.groupRepo.confirmSettlement(
          groupId: ctx.groupId,
          settlementId: stl1.id,
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.validationFailed),
        ),
      );

      // Switch to Person A: received rejection notification; sends partial ₹400 then ₹600
      await ctx.authRepo.login(email: ctx.personAEmail, password: password);
      expect(
        ctx.notifRepo.listNotifications().any(
              (n) => n.type == NotificationType.settlementRejected && n.entityId == stl1.id,
            ),
        isTrue,
      );

      final partial = await ctx.groupRepo.recordSettlement(
        groupId: ctx.groupId,
        fromMemberId: ctx.memberAId,
        toMemberId: ctx.memberBId,
        amountPaise: 40000,
        settledOn: CalendarDate.today(),
        note: 'Part 1',
        idempotencyKey: 'stl-partial-1',
      );
      await ctx.authRepo.login(email: ctx.personBEmail, password: password);
      await ctx.groupRepo.confirmSettlement(
        groupId: ctx.groupId,
        settlementId: partial.id,
      );
      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 60000);

      // Person A sends remaining ₹600 -> trying ₹700 fails
      await ctx.authRepo.login(email: ctx.personAEmail, password: password);
      expect(
        () => ctx.groupRepo.recordSettlement(
          groupId: ctx.groupId,
          fromMemberId: ctx.memberAId,
          toMemberId: ctx.memberBId,
          amountPaise: 70000,
          settledOn: CalendarDate.today(),
          idempotencyKey: 'stl-over-2',
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', AppErrorCode.validationFailed),
        ),
      );
      final stl2 = await ctx.groupRepo.recordSettlement(
        groupId: ctx.groupId,
        fromMemberId: ctx.memberAId,
        toMemberId: ctx.memberBId,
        amountPaise: 60000,
        settledOn: CalendarDate.today(),
        note: 'Final settle',
        idempotencyKey: 'stl-req-2',
      );

      // Person B confirms remaining ₹600 -> re-confirm fails with CONFLICT -> balances 0
      await ctx.authRepo.login(email: ctx.personBEmail, password: password);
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

      // Switch to Person A -> confirmation notification present, expense remains ₹0
      await ctx.authRepo.login(email: ctx.personAEmail, password: password);
      expect(
        ctx.notifRepo.listNotifications().any(
              (n) => n.type == NotificationType.settlementConfirmed && n.entityId == stl2.id,
            ),
        isTrue,
      );
      final dashAAfter = ctx.reportRepo.getDashboard(monthKey);
      expect(dashAAfter.monthSummary.incomePaise, 0);
      expect(dashAAfter.monthSummary.expensePaise, 0);
    });

    testWidgets('UI shows Confirm/Reject ONLY to recipient (User B), never sender (User A), across Notifications, Balances, and Settle screens',
        (WidgetTester tester) async {
      final ctx = await setupTwoUserGroupScenario();
      const password = 'StrongPassword#2026';

      // Person A (sender) submits ₹1,000 settlement request
      await ctx.authRepo.login(email: ctx.personAEmail, password: password);
      await ctx.groupRepo.recordSettlement(
        groupId: ctx.groupId,
        fromMemberId: ctx.memberAId,
        toMemberId: ctx.memberBId,
        amountPaise: 100000,
        settledOn: CalendarDate.today(),
        idempotencyKey: 'widget-stl-1',
      );

      // 1. Verify Person A (sender) sees NO Accept/Reject actions on Balances or Settle screens
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(ctx.db)],
          child: MaterialApp(
            theme: HisaabTheme.light(),
            home: GroupBalancesScreen(groupId: ctx.groupId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Accept'), findsNothing);
      expect(find.text('Reject'), findsNothing);
      expect(find.byKey(const Key('balances_tab_red_dot')), findsNothing);
      expect(find.text('Confirmation requests for you'), findsNothing);
      expect(find.textContaining('Pending Person B'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(ctx.db)],
          child: MaterialApp(
            theme: HisaabTheme.light(),
            home: GroupSettleScreen(groupId: ctx.groupId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Accept'), findsNothing);
      expect(find.text('Reject'), findsNothing);
      await tester.scrollUntilVisible(
        find.textContaining('Waiting for Person B to confirm'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Waiting for Person B to confirm'),
        findsOneWidget,
      );

      // 2. Sign in as Person B (recipient) -> check red dot in Balances tab + Accept/Reject with reason
      await ctx.authRepo.login(email: ctx.personBEmail, password: password);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(ctx.db)],
          child: MaterialApp(
            theme: HisaabTheme.light(),
            home: GroupBalancesScreen(groupId: ctx.groupId),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Red dot stays visible on Balances tab while pending and shows request in Balances
      expect(find.byKey(const Key('balances_tab_red_dot')), findsOneWidget);
      expect(find.text('Confirmation requests for you'), findsOneWidget);
      expect(find.text('Accept'), findsWidgets);
      expect(find.text('Reject'), findsWidgets);
      expect(find.text('Reason for rejection'), findsNothing);

      await tester.tap(find.text('Reject').first);
      await tester.pumpAndSettle();
      expect(find.text('Reason for rejection'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField).first,
        'UPI ID did not match',
      );
      await tester.tap(find.text('Confirm reject').first);
      await tester.pumpAndSettle();

      // Red dot disappears as soon as receiver rejects
      expect(find.byKey(const Key('balances_tab_red_dot')), findsNothing);
      final rejectedStl = ctx.groupRepo.getGroupDetail(ctx.groupId).settlements.first;
      expect(rejectedStl.status, SettlementStatus.rejected);
      expect(rejectedStl.rejectionReason, 'UPI ID did not match');
      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 100000);

      // Person A sees the rejection notification with the exact rejection reason, then resends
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
      expect(find.textContaining('UPI ID did not match'), findsWidgets);

      await ctx.groupRepo.recordSettlement(
        groupId: ctx.groupId,
        fromMemberId: ctx.memberAId,
        toMemberId: ctx.memberBId,
        amountPaise: 100000,
        settledOn: CalendarDate.today(),
        idempotencyKey: 'widget-stl-2',
      );

      // Person B sees Accept/Reject on NotificationsScreen AND red dot on Balances tab -> Accept clears it
      await ctx.authRepo.login(email: ctx.personBEmail, password: password);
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
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(ctx.db)],
          child: MaterialApp(
            theme: HisaabTheme.light(),
            home: GroupBalancesScreen(groupId: ctx.groupId),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('balances_tab_red_dot')), findsOneWidget);
      await tester.tap(find.text('Accept').first);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('balances_tab_red_dot')), findsNothing);
      expect(find.text('Accept'), findsNothing);
      expect(ctx.groupRepo.getGroupDetail(ctx.groupId).balances.outstandingPaise, 0);

      // 3. Pump DashboardScreen for Person B -> reflects ₹1,000 Total Income & ₹2,000 Total Expenses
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
