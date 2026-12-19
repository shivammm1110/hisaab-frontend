import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../state/providers.dart';
import '../ui/screens/auth/forgot_password_screen.dart';
import '../ui/screens/auth/login_screen.dart';
import '../ui/screens/auth/register_screen.dart';
import '../ui/screens/auth/reset_password_screen.dart';
import '../ui/screens/auth/verify_screen.dart';
import '../ui/screens/dashboard/dashboard_screen.dart';
import '../ui/screens/groups/direct_split_create_screen.dart';
import '../ui/screens/groups/group_activity_screen.dart';
import '../ui/screens/groups/group_balances_screen.dart';
import '../ui/screens/groups/group_create_screen.dart';
import '../ui/screens/groups/group_expense_detail_screen.dart';
import '../ui/screens/groups/group_expense_form_screen.dart';
import '../ui/screens/groups/group_expenses_screen.dart';
import '../ui/screens/groups/group_invite_screen.dart';
import '../ui/screens/groups/group_members_screen.dart';
import '../ui/screens/groups/group_reports_screen.dart';
import '../ui/screens/groups/group_settings_screen.dart';
import '../ui/screens/groups/group_settle_screen.dart';
import '../ui/screens/groups/groups_list_screen.dart';
import '../ui/screens/personal/categories_screen.dart';
import '../ui/screens/personal/personal_form_screen.dart';
import '../ui/screens/personal/personal_list_screen.dart';
import '../ui/screens/public/invite_preview_screen.dart';
import '../ui/screens/public/landing_screen.dart';
import '../ui/screens/public/onboarding_screen.dart';
import '../ui/screens/public/splash_screen.dart';
import '../ui/screens/secondary/data_settings_screen.dart';
import '../ui/screens/secondary/notifications_screen.dart';
import '../ui/screens/secondary/personal_reports_screen.dart';
import '../ui/screens/secondary/preferences_screen.dart';
import '../ui/screens/secondary/profile_settings_screen.dart';
import '../ui/screens/secondary/security_settings_screen.dart';
import '../ui/screens/secondary/settings_hub_screen.dart';
import '../ui/widgets/hisaab_shell.dart';

CustomTransitionPage<void> _smoothTransitionPage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: const Duration(milliseconds: 650),
    reverseTransitionDuration: const Duration(milliseconds: 400),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeInOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _RouterRefreshNotifier extends ChangeNotifier {
  void trigger() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<int>(dataRevisionProvider, (_, _) => refreshNotifier.trigger());
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final user = ref.read(authRepoProvider).currentUser;
      final loc = state.matchedLocation;

      final isInvite = loc.startsWith('/invite/');
      final isSplash = loc == '/splash';
      final isPublicOrAuth = loc == '/' ||
          loc == '/onboarding' ||
          loc == '/login' ||
          loc == '/register' ||
          loc == '/verify' ||
          loc == '/forgot-password' ||
          loc == '/reset-password';

      if (isInvite || isSplash) return null;
      if (user == null && !isPublicOrAuth) return '/login';
      if (user != null && isPublicOrAuth) return '/dashboard';
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        pageBuilder: (_, state) => _smoothTransitionPage(
          key: state.pageKey,
          child: const OnboardingScreen(),
        ),
      ),
      GoRoute(
        path: '/',
        pageBuilder: (_, state) => _smoothTransitionPage(
          key: state.pageKey,
          child: const LandingScreen(),
        ),
      ),
      GoRoute(
        path: '/invite/:token',
        builder: (_, state) => InvitePreviewScreen(
          token: state.pathParameters['token']!,
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/verify',
        builder: (_, state) => VerifyScreen(
          email: state.uri.queryParameters['email'] ?? '',
          initialCode: state.uri.queryParameters['code'],
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, state) => ResetPasswordScreen(
          email: state.uri.queryParameters['identifier'] ??
              state.uri.queryParameters['email'] ??
              '',
          initialCode: state.uri.queryParameters['code'],
        ),
      ),
      ShellRoute(
        builder: (context, state, child) => HisaabShell(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (_, state) => _smoothTransitionPage(
              key: state.pageKey,
              child: const DashboardScreen(),
            ),
          ),
          GoRoute(
            path: '/personal',
            builder: (_, state) => PersonalListScreen(
              initialCategoryId: state.uri.queryParameters['categoryId'],
            ),
          ),
          GoRoute(
            path: '/personal/new',
            builder: (_, _) => const PersonalFormScreen(),
          ),
          GoRoute(
            path: '/personal/categories',
            builder: (_, _) => const CategoriesScreen(),
          ),
          GoRoute(
            path: '/personal/:id',
            builder: (_, state) => PersonalFormScreen(
              transactionId: state.pathParameters['id'],
            ),
          ),
          GoRoute(
            path: '/shared',
            redirect: (_, _) => '/groups',
          ),
          GoRoute(
            path: '/groups',
            builder: (_, _) => const GroupsListScreen(),
          ),
          GoRoute(
            path: '/groups/new',
            builder: (_, _) => const GroupCreateScreen(),
          ),
          GoRoute(
            path: '/groups/new-direct',
            builder: (_, _) => const DirectSplitCreateScreen(),
          ),
          GoRoute(
            path: '/groups/:groupId',
            builder: (_, state) => GroupExpensesScreen(
              groupId: state.pathParameters['groupId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/expenses/new',
            builder: (_, state) => GroupExpenseFormScreen(
              groupId: state.pathParameters['groupId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/expenses/:expenseId',
            builder: (_, state) => GroupExpenseDetailScreen(
              groupId: state.pathParameters['groupId']!,
              expenseId: state.pathParameters['expenseId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/expenses/:expenseId/edit',
            builder: (_, state) => GroupExpenseFormScreen(
              groupId: state.pathParameters['groupId']!,
              expenseId: state.pathParameters['expenseId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/balances',
            builder: (_, state) => GroupBalancesScreen(
              groupId: state.pathParameters['groupId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/settle',
            builder: (_, state) {
              final amtStr = state.uri.queryParameters['amount'];
              return GroupSettleScreen(
                groupId: state.pathParameters['groupId']!,
                initialFromMemberId: state.uri.queryParameters['from'],
                initialToMemberId: state.uri.queryParameters['to'],
                initialAmountPaise: amtStr != null ? int.tryParse(amtStr) : null,
              );
            },
          ),
          GoRoute(
            path: '/groups/:groupId/members',
            builder: (_, state) => GroupMembersScreen(
              groupId: state.pathParameters['groupId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/invite',
            builder: (_, state) => GroupInviteScreen(
              groupId: state.pathParameters['groupId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/activity',
            builder: (_, state) => GroupActivityScreen(
              groupId: state.pathParameters['groupId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/reports',
            builder: (_, state) => GroupReportsScreen(
              groupId: state.pathParameters['groupId']!,
            ),
          ),
          GoRoute(
            path: '/groups/:groupId/settings',
            builder: (_, state) => GroupSettingsScreen(
              groupId: state.pathParameters['groupId']!,
            ),
          ),
          GoRoute(
            path: '/notifications',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/reports',
            builder: (_, _) => const PersonalReportsScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (_, _) => const SettingsHubScreen(),
          ),
          GoRoute(
            path: '/settings/profile',
            builder: (_, _) => const ProfileSettingsScreen(),
          ),
          GoRoute(
            path: '/settings/security',
            builder: (_, _) => const SecuritySettingsScreen(),
          ),
          GoRoute(
            path: '/settings/preferences',
            builder: (_, _) => const PreferencesScreen(),
          ),
          GoRoute(
            path: '/settings/data',
            builder: (_, _) => const DataSettingsScreen(),
          ),
        ],
      ),
    ],
  );
});
