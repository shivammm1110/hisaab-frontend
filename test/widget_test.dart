import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hisaab/app/app.dart';
import 'package:hisaab/app/theme.dart';
import 'package:hisaab/data/local_auth_repository.dart';
import 'package:hisaab/data/local_database.dart';
import 'package:hisaab/data/local_group_repository.dart';
import 'package:hisaab/data/local_notification_repository.dart';
import 'package:hisaab/data/local_personal_repository.dart';
import 'package:hisaab/data/repositories.dart';
import 'package:hisaab/data/seed_data.dart';
import 'package:hisaab/domain/models.dart';
import 'package:hisaab/domain/split_calculator.dart';
import 'package:hisaab/state/providers.dart';
import 'package:hisaab/ui/screens/auth/forgot_password_screen.dart';
import 'package:hisaab/ui/screens/dashboard/dashboard_screen.dart';
import 'package:hisaab/ui/screens/groups/group_expense_detail_screen.dart';
import 'package:hisaab/ui/screens/groups/group_expense_form_screen.dart';
import 'package:hisaab/ui/screens/groups/group_expenses_screen.dart';
import 'package:hisaab/ui/widgets/common_widgets.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Mobile 360px: theme, demo login, tabs, quick add & group balances',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory(seedDemo: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const HisaabApp(),
      ),
    );
    await tester.pump();
    expect(find.text('Hisaab'), findsOneWidget);

    await tester.pumpAndSettle();
    // Fresh launch finishes Splash -> shows Onboarding; Skip opens LandingScreen
    expect(find.text('All Your Cashflow in One Clear View'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    // Verify exact brand theme tokens
    final theme = Theme.of(tester.element(find.byType(Scaffold).first));
    expect(theme.colorScheme.primary, HisaabColors.primary);
    expect(theme.colorScheme.secondary, HisaabColors.secondary);
    expect(theme.scaffoldBackgroundColor, HisaabColors.background);
    expect(theme.colorScheme.onSurface, HisaabColors.textPrimary);

    // Enter Demo Account
    await tester.tap(find.text('Continue with Demo Data'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Aarav'), findsOneWidget);

    // Navigate to Personal
    await tester.tap(find.text('Personal'));
    await tester.pumpAndSettle();
    expect(find.text('Add entry'), findsOneWidget);

    // Navigate to Shared -> scroll to Goa Beach Trip -> Balances tab
    await tester.tap(find.text('Shared'));
    await tester.pumpAndSettle();
    expect(find.text('One-to-One'), findsNWidgets(2));
    expect(find.text('Asha Patel'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Goa Beach Trip'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Goa Beach Trip'), findsOneWidget);

    await tester.tap(find.text('Goa Beach Trip'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Anjuna Beach Villa'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Anjuna Beach Villa'), findsOneWidget);

    await tester.ensureVisible(find.text('Balances'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Balances'));
    await tester.pumpAndSettle();
    expect(find.text('Suggested settlement plan'), findsOneWidget);

    await tester.ensureVisible(find.text('Members'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    expect(find.text('Active members (4)'), findsOneWidget);

    // Back to groups list -> Reports tab
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reports').first);
    await tester.pumpAndSettle();
    expect(find.text('Personal analytics'), findsOneWidget);

    // Quick Add sheet
    await tester.tap(find.byKey(const Key('quick_add_button')));
    await tester.pumpAndSettle();
    expect(find.text('Quick add'), findsOneWidget);
    expect(find.text('Add personal entry'), findsOneWidget);
    expect(find.text('Add 1-to-1 expense'), findsOneWidget);
    expect(find.text('Add group expense'), findsOneWidget);
    expect(find.text('Add borrowed / lent entry'), findsNothing);
  });

  testWidgets('Desktop 1280px: sidebar navigation, reports & settings',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({'hisaab_onboarding_completed': true});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory(seedDemo: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const HisaabApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Demo Data'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Aarav'), findsOneWidget);

    // Navigate to Shared via desktop sidebar
    await tester.tap(find.text('Shared').first);
    await tester.pumpAndSettle();
    expect(find.text('One-to-One'), findsNWidgets(2));
    expect(find.text('New split'), findsOneWidget);

    // Navigate to Reports via desktop sidebar
    await tester.tap(find.text('Reports').first);
    await tester.pumpAndSettle();
    expect(find.text('Personal analytics'), findsOneWidget);

    // Navigate to Notifications via desktop sidebar
    await tester.tap(find.text('Notifications').first);
    await tester.pumpAndSettle();
    expect(find.text('Mark all read'), findsOneWidget);

    // Navigate to Settings via desktop sidebar
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    expect(find.text('Data & Privacy'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets(
      'Sign-up confirm password validation, removed Add by name, and immediate API sync per tab',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = LocalHisaabDatabase.inMemory(seedDemo: false);
    final spyAuth = _SpyAuthRepository(LocalAuthRepository(db));
    final spyPersonal = _SpyPersonalRepository(LocalPersonalRepository(db));
    final spyGroup = _SpyGroupRepository(LocalGroupRepository(db));
    final spyNotifications =
        _SpyNotificationRepository(LocalNotificationRepository(db));
    SharedPreferences.setMockInitialValues({'hisaab_onboarding_completed': true});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          authRepoProvider.overrideWithValue(spyAuth),
          personalRepoProvider.overrideWithValue(spyPersonal),
          groupRepoProvider.overrideWithValue(spyGroup),
          notificationRepoProvider.overrideWithValue(spyNotifications),
        ],
        child: const HisaabApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Confirm password field & mismatch error on Sign Up
    await tester.tap(find.text('Create free account'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Confirm password'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Full name'),
      'Priya Verma',
    );
    // Invalid non-10-digit phone displays exact error; valid 10 digits clears it
    await tester.enterText(
      find.widgetWithText(TextField, 'Phone number (10 digits)'),
      '98765',
    );
    await tester.pumpAndSettle();
    expect(find.text('Phone number must be exactly 10 digits.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Phone number (10 digits)'),
      '9876543210',
    );
    await tester.pumpAndSettle();
    expect(find.text('Phone number must be exactly 10 digits.'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, 'Email address'),
      'priya@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password (min 10 characters)'),
      'StrongPass#2026',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'MismatchPass#2026',
    );
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match.'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create account'));
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);

    // Matching confirm password clears mismatch error
    await tester.ensureVisible(find.widgetWithText(TextField, 'Confirm password'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'StrongPass#2026',
    );
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match.'), findsNothing);

    // Go back to landing, verify phone login works on LoginScreen, then enter demo workspace
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(TextField, 'Email or 10-digit phone number'),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue with Demo Data'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Aarav'), findsOneWidget);

    // Clear initial mount counts before verifying explicit tab clicks
    spyAuth.refreshCalls = 0;
    spyPersonal.refreshCalls = 0;
    spyGroup.refreshCalls = 0;
    spyGroup.refreshGroupIds.clear();
    spyNotifications.refreshCalls = 0;

    // 2. Click Personal, Groups, Reports, Notifications, Settings & Home tabs
    await tester.tap(find.text('Personal'));
    await tester.pumpAndSettle();
    expect(spyPersonal.refreshCalls, 1);

    await tester.tap(find.text('Shared'));
    await tester.pumpAndSettle();
    expect(spyGroup.refreshCalls, 1);

    // Verify "Add people by name" is removed from Create Group (via + New split sheet)
    await tester.tap(find.byKey(const Key('new_split_fab')));
    await tester.pumpAndSettle();
    expect(find.text('New 1-to-1 split'), findsOneWidget);
    expect(find.text('New group'), findsOneWidget);
    await tester.tap(find.text('New group'));
    await tester.pumpAndSettle();
    expect(find.text('Find friends by phone number'), findsOneWidget);
    expect(find.text('Add people by name (optional)'), findsNothing);
    expect(find.widgetWithText(TextField, 'Friend name (e.g. Priya)'), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();

    // Verify Group section tabs trigger refreshGroup and "Add by name" is absent in Members
    await tester.scrollUntilVisible(
      find.text('Flat 402 · Indiranagar'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flat 402 · Indiranagar'));
    await tester.pumpAndSettle();
    expect(spyGroup.refreshGroupIds, isNotEmpty);

    await tester.tap(find.text('Balances'));
    await tester.pumpAndSettle();
    expect(spyGroup.refreshGroupIds.length, greaterThanOrEqualTo(2));

    // Open Send settlement from Balances, submit pending request, and verify zero RenderFlex overflow
    await tester.tap(find.text('Send settlement').first);
    await tester.pumpAndSettle();
    expect(find.text('Settlements'), findsOneWidget);
    final sendRequestBtn =
        find.widgetWithText(FilledButton, 'Send settlement request');
    expect(sendRequestBtn, findsOneWidget);
    await tester.ensureVisible(sendRequestBtn);
    await tester.tap(sendRequestBtn);
    await tester.pumpAndSettle();
    expect(find.text('Suggested settlement plan'), findsOneWidget);

    await tester.ensureVisible(find.text('Members'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    expect(find.text('Add by phone'), findsOneWidget);
    expect(find.text('Add by name'), findsNothing);

    // Back to Groups -> Reports -> Notifications -> Settings -> Home
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reports').first);
    await tester.pumpAndSettle();
    expect(spyPersonal.refreshCalls, 2);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(spyNotifications.refreshCalls, 1);

    await tester.tap(find.byTooltip('Profile & Settings'));
    await tester.pumpAndSettle();
    expect(spyAuth.refreshCalls, 1);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(spyAuth.refreshCalls, 2);
    expect(spyPersonal.refreshCalls, 3);
    expect(spyGroup.refreshCalls, greaterThanOrEqualTo(3));
    expect(spyNotifications.refreshCalls, 2);

    // 3. Categories: error handling in modal sheet & toggle archive without crashing
    await tester.tap(find.text('Personal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();

    // Open New category and trigger validation error + arbitrary failure
    await tester.tap(find.text('New category'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Create category'));
    await tester.tap(find.text('Create category'));
    await tester.pumpAndSettle();
    expect(find.text('Category name must be 1–32 characters.'), findsOneWidget);

    spyPersonal.nextCategoryError = Exception('Duplicate category on server');
    await tester.enterText(
      find.widgetWithText(TextField, 'Category name'),
      'Pet Care',
    );
    await tester.ensureVisible(find.text('Create category'));
    await tester.tap(find.text('Create category'));
    await tester.pumpAndSettle();
    expect(find.text('Duplicate category on server'), findsOneWidget);

    // Now create valid category and close sheet without disposal crash
    spyPersonal.nextCategoryError = null;
    await tester.ensureVisible(find.text('Create category'));
    await tester.tap(find.text('Create category'));
    await tester.pumpAndSettle();
    expect(find.text('Pet Care'), findsOneWidget);

    // Archive error should display cleanly instead of crashing
    spyPersonal.nextArchiveError = Exception('Could not update archive status');
    await tester.tap(find.byTooltip('Archive').first);
    await tester.pumpAndSettle();
    expect(find.text('Could not update archive status'), findsOneWidget);
  });

  testWidgets(
      'Animated splash transitions to 4-page onboarding, persists completion, and skips on next launch',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory(seedDemo: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const HisaabApp(),
      ),
    );

    // 1. Starts on animated SplashScreen showing brand logo & remains visible through 4s (5s total)
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.text('Track every rupee. Split fairly, settle calmly.'),
      findsOneWidget,
    );
    expect(find.byType(Image), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Preparing your smart ledger...'), findsOneWidget);
    expect(find.text('All Your Cashflow in One Clear View'), findsNothing);

    // 2. Completing 5s splash animation transitions smoothly to Onboarding page 1
    await tester.pumpAndSettle();
    expect(find.text('All Your Cashflow in One Clear View'), findsOneWidget);
    expect(find.text('3-Tap Personal Tracking'), findsOneWidget);

    // 3. Advance through all 4 informative slides
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Split Bills Fair to the Exact Paisa'), findsOneWidget);
    expect(find.text('Find Friends by Phone or Invite Link'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(
      find.text('Settle Calmly—Only After Payer Confirms'),
      findsOneWidget,
    );
    expect(find.text('Confirm or Reject Requests'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Fast Startup. Atomic Financial Safety.'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);

    // 4. Get Started persists onboarding completion and enters LandingScreen
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('hisaab_onboarding_completed'), isTrue);
    expect(find.text('Continue with Demo Data'), findsOneWidget);

    // 5. Re-launching with persisted preference skips Onboarding directly to LandingScreen
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const HisaabApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continue with Demo Data'), findsOneWidget);
    expect(find.text('All Your Cashflow in One Clear View'), findsNothing);
  });

  testWidgets(
      'Split between segmented selector renders single-line cleanly on 320px narrow phones and high text scale',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    SharedPreferences.setMockInitialValues({'hisaab_onboarding_completed': true});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory();
    final authRepo = LocalAuthRepository(db);
    await authRepo.loginDemoAccount();
    final groupRepo = LocalGroupRepository(db);
    final groups = groupRepo.listGroups();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: HisaabTheme.light(),
          home: GroupExpenseFormScreen(groupId: groups.first.group.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Split between'), findsOneWidget);
    for (final label in const ['Equal', 'Exact', '%', 'Shares']) {
      final finder = find.text(label);
      expect(finder, findsOneWidget);
      final textWidget = tester.widget<Text>(finder);
      expect(textWidget.maxLines, 1);
      expect(textWidget.softWrap, isFalse);
      // Single-line text height stays compact (~18-24px), never wrapping to 2-3 lines (36px+).
      expect(tester.getSize(finder).height, lessThanOrEqualTo(28));
    }

    // Switching across split modes at narrow width renders cleanly without overflow
    for (final label in const ['Exact', '%', 'Shares', 'Equal']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Owner can remove unsettled members and delete groups from UI',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({'hisaab_onboarding_completed': true});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory(seedDemo: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const HisaabApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Demo Data'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shared'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Flat 402 · Indiranagar'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Flat 402 · Indiranagar'), findsOneWidget);
    expect(find.byTooltip('Owner actions'), findsWidgets);

    await tester.tap(find.text('Flat 402 · Indiranagar'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Members'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();

    final bilalTile = find.widgetWithText(ListTile, 'Bilal Khan');
    expect(bilalTile, findsOneWidget);
    await tester.tap(
      find.descendant(
        of: bilalTile,
        matching: find.byType(PopupMenuButton<String>),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remove member'));
    await tester.pumpAndSettle();
    expect(find.textContaining('currently owed'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Bilal Khan removed from the group.'), findsOneWidget);
    expect(find.text('Former members'), findsOneWidget);
    expect(find.text('Removed'), findsOneWidget);

    // Owner deletes the group directly from the header Owner options menu
    await tester.tap(find.byTooltip('Owner options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete group'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete group'));
    await tester.pumpAndSettle();

    expect(find.text('Group deleted.'), findsOneWidget);
    expect(find.text('Flat 402 · Indiranagar'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Shows red dot when unread notifications exist and deletes particular notification when opened',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({'hisaab_onboarding_completed': true});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory(seedDemo: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const HisaabApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Demo Data'));
    await tester.pumpAndSettle();

    // Seed data starts with unread notifications -> red dot appears on bell icon immediately
    expect(find.byKey(const Key('notification_red_dot')), findsOneWidget);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('New expense in Flat 402 · Indiranagar'), findsOneWidget);

    // Opening that particular notification deletes it immediately & navigates to target
    await tester.tap(find.text('New expense in Flat 402 · Indiranagar'));
    await tester.pumpAndSettle();

    expect(
      db.notifications.any((n) => n.title == 'New expense in Flat 402 · Indiranagar'),
      isFalse,
    );
    expect(find.text('Fiber Internet & Power'), findsOneWidget);

    // Pop back to Notifications -> deleted notification is gone; clear remaining unread -> red dot disappears
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('New expense in Flat 402 · Indiranagar'), findsNothing);

    final markAllBtn = find.text('Mark all read');
    if (markAllBtn.evaluate().isNotEmpty) {
      await tester.tap(markAllBtn);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notification_red_dot')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Shared screen supports All / One-to-One / Groups tabs, Archive filter, phone-based 1-to-1 split creation & detail view',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({'hisaab_onboarding_completed': true});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory(seedDemo: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const HisaabApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Demo Data'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shared'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after opening Shared');

    // Verify top Shared bar, segmented tabs, search placeholder, and FAB
    expect(find.text('Search chats & groups...'), findsOneWidget);
    expect(find.text('New split'), findsOneWidget);
    expect(find.byKey(const Key('shared_filter_all')), findsOneWidget);
    expect(find.byKey(const Key('shared_filter_direct')), findsOneWidget);
    expect(find.byKey(const Key('shared_filter_groups')), findsOneWidget);
    expect(find.text('One-to-One'), findsNWidgets(2));
    expect(find.text('Asha Patel'), findsOneWidget);
    expect(
      find.text('Dinner at Spice Route · Total ₹1,200.00'),
      findsOneWidget,
    );

    // Filter to One-to-One only -> includes direct splits AND 2-member groups; 3+ groups hidden
    await tester.tap(find.byKey(const Key('shared_filter_direct')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after filter direct');
    expect(find.text('Asha Patel'), findsOneWidget);
    expect(find.text('Flat 402 · Indiranagar'), findsOneWidget);
    expect(find.text('Goa Beach Trip'), findsNothing);

    // Filter to Groups only -> 1-to-1 splits & 2-member groups hidden; 3+ groups shown
    await tester.tap(find.byKey(const Key('shared_filter_groups')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after filter groups');
    expect(find.text('Asha Patel'), findsNothing);
    expect(find.text('Flat 402 · Indiranagar'), findsNothing);
    expect(find.text('Goa Beach Trip'), findsOneWidget);

    // Back to All + search by expense title & friend name
    await tester.tap(find.byKey(const Key('shared_filter_all')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Search chats & groups...'),
      'Spice Route',
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after search');
    expect(find.text('Asha Patel'), findsOneWidget);
    expect(find.text('Bilal Khan'), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // Archive toggle reveals archived groups & restores active view
    await tester.tap(find.byKey(const Key('toggle_archived_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after toggle archived');
    expect(find.text('Archived view'), findsOneWidget);
    expect(find.text('Diwali Potluck'), findsOneWidget);
    await tester.tap(find.text('Back to active'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after back to active');
    expect(find.text('Diwali Potluck'), findsNothing);

    // Start / open 1-to-1 split by searching phone number -> opens dedicated 1-to-1 detail view
    await tester.tap(find.byKey(const Key('new_split_fab')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after tap new_split_fab');
    await tester.tap(find.text('New 1-to-1 split'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after tap New 1-to-1 split');
    expect(find.text('Find friend by phone number'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Mobile number (e.g. 9876543210)'),
      '9876500010',
    );
    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after Find');
    expect(find.text('Registered Hisaab user'), findsOneWidget);

    await tester.ensureVisible(find.text('Open 1-to-1 split'));
    await tester.tap(find.text('Open 1-to-1 split'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after Open 1-to-1 split');
    expect(find.text('1-to-1 split'), findsOneWidget);
    expect(find.text('Dinner at Spice Route'), findsOneWidget);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Balances'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Members'), findsNothing);
    expect(find.text('Invite'), findsNothing);
    expect(find.text('Settings'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1-to-1 expense edit by non-creator tracks who, what changed, and edit count',
      (WidgetTester tester) async {
    final db = LocalHisaabDatabase.inMemory(seedDemo: true);
    final authRepo = LocalAuthRepository(db);
    final groupRepo = LocalGroupRepository(db);

    // Sign in as Asha (non-creator member of 1-to-1 split grp_direct_asha)
    await authRepo.login(
      email: 'asha@hisaab.in',
      password: SeedData.demoPassword,
    );
    final detail = groupRepo.getGroupDetail('grp_direct_asha');
    final original = detail.expenses.first;
    expect(original.title, 'Dinner at Spice Route');

    final editedOnce = await groupRepo.updateExpense(
      groupId: 'grp_direct_asha',
      expenseId: original.id,
      expectedVersion: original.version,
      title: 'Dinner & Coffee',
      totalPaise: 140000,
      splitType: original.splitType,
      categoryId: original.categoryId,
      expenseDate: original.expenseDate,
      note: original.note,
      payers: [ExpensePayer(memberId: original.payers.first.memberId, paidPaise: 140000)],
      splitInputs: original.splits
          .map((s) => SplitParticipantInput(memberId: s.memberId))
          .toList(),
    );

    await groupRepo.updateExpense(
      groupId: 'grp_direct_asha',
      expenseId: original.id,
      expectedVersion: editedOnce.version,
      title: editedOnce.title,
      totalPaise: editedOnce.totalPaise,
      splitType: editedOnce.splitType,
      categoryId: editedOnce.categoryId,
      expenseDate: editedOnce.expenseDate,
      note: 'Updated after coffee',
      payers: editedOnce.payers,
      splitInputs: editedOnce.splits
          .map((s) => SplitParticipantInput(memberId: s.memberId))
          .toList(),
    );

    final updatedDetail = groupRepo.getGroupDetail('grp_direct_asha');
    final refreshedExpense = updatedDetail.expenses.firstWhere((e) => e.id == original.id);
    expect(refreshedExpense.editCount, 2);
    expect(refreshedExpense.editorEditCounts.first.name, 'Asha Patel');
    expect(refreshedExpense.editorEditCounts.first.count, 2);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: HisaabTheme.light(),
          home: GroupExpenseDetailScreen(
            groupId: 'grp_direct_asha',
            expenseId: original.id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Edit expense'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Edit history'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit history'), findsOneWidget);
    expect(find.text('2 edits'), findsOneWidget);
    expect(find.text('Asha Patel · 2 times'), findsOneWidget);
    expect(find.text('Edited by Asha Patel'), findsNWidgets(2));
    expect(find.text('Edited 2×'), findsOneWidget);
    expect(find.textContaining('Last edited by Asha Patel'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Updated after coffee', findRichText: true),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining('Updated after coffee', findRichText: true),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.textContaining('Dinner & Coffee', findRichText: true),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining('Dinner & Coffee', findRichText: true),
      findsOneWidget,
    );

    // Other participant (Aarav) cannot edit Asha's 1-to-1 expense
    await authRepo.login(
      email: SeedData.demoEmail,
      password: SeedData.demoPassword,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: HisaabTheme.light(),
          home: GroupExpenseDetailScreen(
            groupId: 'grp_direct_asha',
            expenseId: original.id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit expense'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Expense list shows distinct Edited badge and deleted groups show read-only banner + Leave CTA', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = LocalHisaabDatabase.inMemory(seedDemo: true);
    final authRepo = LocalAuthRepository(db);
    final groupRepo = LocalGroupRepository(db);

    await authRepo.login(
      email: 'asha@hisaab.in',
      password: SeedData.demoPassword,
    );
    final directDetail = groupRepo.getGroupDetail('grp_direct_asha');
    final ashaMember = directDetail.callerMember;
    final aaravMember = directDetail.members.firstWhere((m) => m.id != ashaMember.id);

    final exp = await groupRepo.createExpense(
      groupId: 'grp_direct_asha',
      title: 'Concert Tickets',
      totalPaise: 200000,
      splitType: SplitType.equal,
      categoryId: 'cat_travel',
      expenseDate: '2026-12-17',
      payers: [ExpensePayer(memberId: ashaMember.id, paidPaise: 200000)],
      splitInputs: [
        SplitParticipantInput(memberId: ashaMember.id),
        SplitParticipantInput(memberId: aaravMember.id),
      ],
      idempotencyKey: 'ui-edit-badge-1',
    );
    await groupRepo.updateExpense(
      groupId: 'grp_direct_asha',
      expenseId: exp.id,
      expectedVersion: 1,
      title: 'Concert + Parking',
      totalPaise: 220000,
      splitType: SplitType.equal,
      categoryId: 'cat_travel',
      expenseDate: '2026-12-17',
      payers: [ExpensePayer(memberId: ashaMember.id, paidPaise: 220000)],
      splitInputs: [
        SplitParticipantInput(memberId: ashaMember.id),
        SplitParticipantInput(memberId: aaravMember.id),
      ],
    );

    // Log in as Aarav (owner of grp_direct_asha? wait check List row badge for Concert + Parking)
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: HisaabTheme.light(),
          home: const GroupExpensesScreen(groupId: 'grp_direct_asha'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Concert + Parking'), findsOneWidget);
    expect(find.text('Edited'), findsWidgets);
    expect(find.textContaining('Last edited by Asha Patel'), findsOneWidget);

    // Create a group owned by Asha with Aarav, then delete it so Aarav sees read-only + Leave button
    final trip = await groupRepo.createGroup(
      name: 'Owner Deleted Crew',
      type: GroupType.trip,
      emoji: '🏔️',
      memberUserIds: [aaravMember.userId!],
    );
    await groupRepo.deleteGroup(trip.id);

    await authRepo.login(
      email: SeedData.demoEmail,
      password: SeedData.demoPassword,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: HisaabTheme.light(),
          home: GroupExpensesScreen(groupId: trip.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Deleted by Asha Patel'), findsOneWidget);
    expect(find.byKey(const Key('leave_deleted_group_button')), findsOneWidget);
    expect(find.text('Add expense'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Forgot password supports 10-digit phone number and 000000 OTP reset flow',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'hisaab_onboarding_completed': true});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory();
    final authRepo = LocalAuthRepository(db);
    await authRepo.register(
      name: 'Rohan Mehta',
      email: 'rohan.reset@example.com',
      password: 'OldStrongPassword#2026',
      phone: '9876543219',
    );
    await authRepo.verifyEmail(
      email: 'rohan.reset@example.com',
      code: '000000',
    );
    await authRepo.logout();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: HisaabTheme.light(),
          home: const ForgotPasswordScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Email or 10-digit phone number'), findsOneWidget);
    final code = await authRepo.requestPasswordReset('9876543219');
    expect(code, isNotNull);

    await authRepo.resetPassword(
      email: '9876543219',
      code: '000000',
      newPassword: 'BrandNewStrongPassword#2026',
    );
    final loginRes = await authRepo.login(
      email: '9876543219',
      password: 'BrandNewStrongPassword#2026',
    );
    expect(loginRes.user.email, 'rohan.reset@example.com');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard shows loading skeleton while initial sync runs on empty ledger',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'hisaab_onboarding_completed': true});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalHisaabDatabase.inMemory(seedDemo: false);
    final authRepo = LocalAuthRepository(db);
    await authRepo.register(
      name: 'Meera Nair',
      email: 'meera@example.com',
      password: 'StrongPassword#2026',
      phone: '9876543211',
    );
    await authRepo.verifyEmail(email: 'meera@example.com', code: '000000');

    final syncGate = Completer<void>();
    final spyPersonal = _SpyPersonalRepository(LocalPersonalRepository(db))
      ..onRefreshHook = () => syncGate.future;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          authRepoProvider.overrideWithValue(authRepo),
          personalRepoProvider.overrideWithValue(spyPersonal),
        ],
        child: MaterialApp(
          theme: HisaabTheme.light(),
          home: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(DashboardLoadingSkeleton), findsOneWidget);
    expect(find.text('Start your Hisaab'), findsNothing);

    syncGate.complete();
    await tester.pumpAndSettle();

    expect(find.byType(DashboardLoadingSkeleton), findsNothing);
    expect(find.text('Start your Hisaab'), findsOneWidget);
  });
}

class _SpyAuthRepository implements AuthRepository {
  _SpyAuthRepository(this._inner);
  final AuthRepository _inner;
  int refreshCalls = 0;

  @override
  UserProfile? get currentUser => _inner.currentUser;
  @override
  String? get pendingInviteToken => _inner.pendingInviteToken;
  @override
  void setPendingInviteToken(String? token) => _inner.setPendingInviteToken(token);
  @override
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) =>
      _inner.register(name: name, email: email, password: password, phone: phone);
  @override
  Future<AuthResult> verifyEmail({required String email, required String code}) =>
      _inner.verifyEmail(email: email, code: code);
  @override
  Future<String?> resendVerificationCode(String email) =>
      _inner.resendVerificationCode(email);
  @override
  Future<AuthResult> login({required String email, required String password}) =>
      _inner.login(email: email, password: password);
  @override
  Future<UserProfile> loginDemoAccount() => _inner.loginDemoAccount();
  @override
  Future<String?> requestPasswordReset(String email) =>
      _inner.requestPasswordReset(email);
  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) =>
      _inner.resetPassword(email: email, code: code, newPassword: newPassword);
  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      _inner.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
  @override
  Future<UserProfile> updateProfile({required String name, String? phone}) =>
      _inner.updateProfile(name: name, phone: phone);
  @override
  Future<UserProfile> updatePreferences({
    AppThemePreference? theme,
    String? timezone,
  }) =>
      _inner.updatePreferences(theme: theme, timezone: timezone);
  @override
  List<AuthSessionInfo> listSessions() => _inner.listSessions();
  @override
  Future<void> refresh() {
    refreshCalls++;
    return _inner.refresh();
  }
  @override
  Future<void> revokeOtherSessions() => _inner.revokeOtherSessions();
  @override
  Future<void> logout() => _inner.logout();
  @override
  Future<void> deleteAccount({required String password}) =>
      _inner.deleteAccount(password: password);
}

class _SpyPersonalRepository implements PersonalRepository {
  _SpyPersonalRepository(this._inner);
  final PersonalRepository _inner;
  int refreshCalls = 0;
  Future<void> Function()? onRefreshHook;
  Object? nextCategoryError;
  Object? nextArchiveError;

  @override
  List<Category> listCategories({
    TransactionKind? kind,
    bool includeArchived = false,
  }) =>
      _inner.listCategories(kind: kind, includeArchived: includeArchived);
  @override
  Future<Category> createCategory({
    required TransactionKind kind,
    required String name,
    required String iconKey,
    required int colorValue,
  }) async {
    final err = nextCategoryError;
    if (err != null) {
      nextCategoryError = null;
      throw err;
    }
    return _inner.createCategory(
      kind: kind,
      name: name,
      iconKey: iconKey,
      colorValue: colorValue,
    );
  }
  @override
  Future<Category> updateCategory({
    required String categoryId,
    required String name,
    required String iconKey,
    required int colorValue,
  }) =>
      _inner.updateCategory(
        categoryId: categoryId,
        name: name,
        iconKey: iconKey,
        colorValue: colorValue,
      );
  @override
  Future<Category> toggleArchiveCategory(String categoryId, {required bool archive}) async {
    final err = nextArchiveError;
    if (err != null) {
      nextArchiveError = null;
      throw err;
    }
    return _inner.toggleArchiveCategory(categoryId, archive: archive);
  }
  @override
  List<PersonalTransaction> listTransactions({
    String? monthKey,
    String? search,
    TransactionKind? kind,
    String? categoryId,
    String? startYmd,
    String? endYmd,
  }) =>
      _inner.listTransactions(
        monthKey: monthKey,
        search: search,
        kind: kind,
        categoryId: categoryId,
        startYmd: startYmd,
        endYmd: endYmd,
      );
  @override
  PersonalTransaction? getTransaction(String id) => _inner.getTransaction(id);
  @override
  PersonalMonthSummary getMonthSummary(String monthKey) =>
      _inner.getMonthSummary(monthKey);
  @override
  Future<PersonalTransaction> createTransaction({
    required TransactionKind kind,
    required int amountPaise,
    required String categoryId,
    required String txnDate,
    required String note,
    required String idempotencyKey,
  }) =>
      _inner.createTransaction(
        kind: kind,
        amountPaise: amountPaise,
        categoryId: categoryId,
        txnDate: txnDate,
        note: note,
        idempotencyKey: idempotencyKey,
      );
  @override
  Future<PersonalTransaction> updateTransaction({
    required String id,
    required TransactionKind kind,
    required int amountPaise,
    required String categoryId,
    required String txnDate,
    required String note,
  }) =>
      _inner.updateTransaction(
        id: id,
        kind: kind,
        amountPaise: amountPaise,
        categoryId: categoryId,
        txnDate: txnDate,
        note: note,
      );
  @override
  Future<void> softDeleteTransaction(String id) =>
      _inner.softDeleteTransaction(id);
  @override
  Future<void> restoreTransaction(String id) => _inner.restoreTransaction(id);
  @override
  Future<void> refresh() async {
    refreshCalls++;
    if (onRefreshHook != null) {
      await onRefreshHook!();
    }
    return _inner.refresh();
  }
}

class _SpyGroupRepository implements GroupRepository {
  _SpyGroupRepository(this._inner);
  final GroupRepository _inner;
  int refreshCalls = 0;
  final List<String> refreshGroupIds = [];

  @override
  List<GroupListItem> listGroups({
    GroupStatus? status,
    GroupKind? kind,
    String? search,
  }) =>
      _inner.listGroups(status: status, kind: kind, search: search);
  @override
  GroupDetailData getGroupDetail(String groupId) =>
      _inner.getGroupDetail(groupId);
  @override
  Expense getExpenseDetail(String groupId, String expenseId) =>
      _inner.getExpenseDetail(groupId, expenseId);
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
  }) =>
      _inner.createGroup(
        name: name,
        type: type,
        emoji: emoji,
        kind: kind,
        description: description,
        startsOn: startsOn,
        endsOn: endsOn,
        memberUserIds: memberUserIds,
        guestMembers: guestMembers,
        placeholderMemberNames: placeholderMemberNames,
      );
  @override
  Future<FoundUserSummary?> searchUserByPhone(String rawPhone) =>
      _inner.searchUserByPhone(rawPhone);
  @override
  Future<PhoneLookupResult> lookupPhoneParticipant(String rawPhone) =>
      _inner.lookupPhoneParticipant(rawPhone);
  @override
  Future<GroupMember> addRegisteredMember({
    required String groupId,
    required String userId,
    String? customName,
  }) =>
      _inner.addRegisteredMember(
        groupId: groupId,
        userId: userId,
        customName: customName,
      );
  @override
  Future<GroupMember> addGuestMember({
    required String groupId,
    required String name,
    required String phone,
  }) =>
      _inner.addGuestMember(groupId: groupId, name: name, phone: phone);
  @override
  Future<GroupMember> updateMemberContactName({
    required String groupId,
    required String memberId,
    required String name,
  }) =>
      _inner.updateMemberContactName(
        groupId: groupId,
        memberId: memberId,
        name: name,
      );
  @override
  Future<Group> updateGroup({
    required String groupId,
    required String name,
    required GroupType type,
    required String emoji,
    String description = '',
    String? startsOn,
    String? endsOn,
  }) =>
      _inner.updateGroup(
        groupId: groupId,
        name: name,
        type: type,
        emoji: emoji,
        description: description,
        startsOn: startsOn,
        endsOn: endsOn,
      );
  @override
  Future<Group> setArchived(String groupId, {required bool archived}) =>
      _inner.setArchived(groupId, archived: archived);
  @override
  Future<void> deleteGroup(String groupId) => _inner.deleteGroup(groupId);
  @override
  Future<GroupMember> addPlaceholderMember({
    required String groupId,
    required String name,
  }) =>
      _inner.addPlaceholderMember(groupId: groupId, name: name);
  @override
  Future<GroupMember> changeMemberRole({
    required String groupId,
    required String memberId,
    required MemberRole newRole,
  }) =>
      _inner.changeMemberRole(
        groupId: groupId,
        memberId: memberId,
        newRole: newRole,
      );
  @override
  Future<void> removeMember({
    required String groupId,
    required String memberId,
  }) =>
      _inner.removeMember(groupId: groupId, memberId: memberId);
  @override
  Future<void> leaveGroup(String groupId) => _inner.leaveGroup(groupId);
  @override
  Future<void> transferOwnership({
    required String groupId,
    required String toMemberId,
  }) =>
      _inner.transferOwnership(groupId: groupId, toMemberId: toMemberId);
  @override
  Future<CreatedInviteResult> createInvite({
    required String groupId,
    required int expiryDays,
    bool singleUse = false,
    String? claimMemberId,
  }) =>
      _inner.createInvite(
        groupId: groupId,
        expiryDays: expiryDays,
        singleUse: singleUse,
        claimMemberId: claimMemberId,
      );
  @override
  Future<void> revokeInvite({
    required String groupId,
    required String inviteId,
  }) =>
      _inner.revokeInvite(groupId: groupId, inviteId: inviteId);
  @override
  InvitePreview previewInvite(String rawToken) => _inner.previewInvite(rawToken);
  @override
  Future<InvitePreview> fetchInvitePreview(String rawToken) =>
      _inner.fetchInvitePreview(rawToken);
  @override
  Future<String> acceptInvite({
    required String rawToken,
    String? claimMemberId,
  }) =>
      _inner.acceptInvite(rawToken: rawToken, claimMemberId: claimMemberId);
  @override
  Future<void> refresh() {
    refreshCalls++;
    return _inner.refresh();
  }
  @override
  Future<void> refreshGroup(String groupId) {
    refreshGroupIds.add(groupId);
    return _inner.refreshGroup(groupId);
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
  }) =>
      _inner.createExpense(
        groupId: groupId,
        title: title,
        totalPaise: totalPaise,
        splitType: splitType,
        categoryId: categoryId,
        expenseDate: expenseDate,
        note: note,
        payers: payers,
        splitInputs: splitInputs,
        idempotencyKey: idempotencyKey,
      );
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
  }) =>
      _inner.updateExpense(
        groupId: groupId,
        expenseId: expenseId,
        expectedVersion: expectedVersion,
        title: title,
        totalPaise: totalPaise,
        splitType: splitType,
        categoryId: categoryId,
        expenseDate: expenseDate,
        note: note,
        payers: payers,
        splitInputs: splitInputs,
      );
  @override
  Future<void> softDeleteExpense({
    required String groupId,
    required String expenseId,
  }) =>
      _inner.softDeleteExpense(groupId: groupId, expenseId: expenseId);
  @override
  Future<void> restoreExpense({
    required String groupId,
    required String expenseId,
  }) =>
      _inner.restoreExpense(groupId: groupId, expenseId: expenseId);
  @override
  Future<Settlement> recordSettlement({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required int amountPaise,
    required String settledOn,
    String note = '',
    required String idempotencyKey,
  }) =>
      _inner.recordSettlement(
        groupId: groupId,
        fromMemberId: fromMemberId,
        toMemberId: toMemberId,
        amountPaise: amountPaise,
        settledOn: settledOn,
        note: note,
        idempotencyKey: idempotencyKey,
      );
  @override
  Future<Settlement> confirmSettlement({
    required String groupId,
    required String settlementId,
  }) =>
      _inner.confirmSettlement(
        groupId: groupId,
        settlementId: settlementId,
      );
  @override
  Future<Settlement> rejectSettlement({
    required String groupId,
    required String settlementId,
    String? note,
  }) =>
      _inner.rejectSettlement(
        groupId: groupId,
        settlementId: settlementId,
        note: note,
      );
  @override
  Future<void> deleteSettlement({
    required String groupId,
    required String settlementId,
  }) =>
      _inner.deleteSettlement(groupId: groupId, settlementId: settlementId);
  @override
  Future<void> sendPaymentReminder({
    required String groupId,
    required String debtorMemberId,
    required int amountPaise,
  }) =>
      _inner.sendPaymentReminder(
        groupId: groupId,
        debtorMemberId: debtorMemberId,
        amountPaise: amountPaise,
      );
}

class _SpyNotificationRepository implements NotificationRepository {
  _SpyNotificationRepository(this._inner);
  final NotificationRepository _inner;
  int refreshCalls = 0;

  @override
  List<NotificationItem> listNotifications() => _inner.listNotifications();
  @override
  int unreadCount() => _inner.unreadCount();
  @override
  Future<void> markRead(String notificationId) =>
      _inner.markRead(notificationId);
  @override
  Future<void> markAllRead() => _inner.markAllRead();
  @override
  Future<void> deleteNotification(String notificationId) =>
      _inner.deleteNotification(notificationId);
  @override
  Future<void> refresh() {
    refreshCalls++;
    return _inner.refresh();
  }
}
