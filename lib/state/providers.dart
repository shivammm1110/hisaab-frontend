import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api_client.dart';
import '../data/local_auth_repository.dart';
import '../data/local_database.dart';
import '../data/local_group_repository.dart';
import '../data/local_loan_repository.dart';
import '../data/local_notification_repository.dart';
import '../data/local_personal_repository.dart';
import '../data/local_report_repository.dart';
import '../data/repositories.dart';
import '../domain/dates.dart';
import '../domain/models.dart';

final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

class OnboardingCompletedNotifier extends Notifier<bool> {
  static const _storageKey = 'hisaab_onboarding_completed';

  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs?.getBool(_storageKey) ?? false;
  }

  Future<void> markCompleted() async {
    state = true;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(_storageKey, true);
  }

  Future<void> reset() async {
    state = false;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.remove(_storageKey);
  }
}

final onboardingCompletedProvider =
    NotifierProvider<OnboardingCompletedNotifier, bool>(
  OnboardingCompletedNotifier.new,
);

final databaseProvider = Provider<LocalHisaabDatabase>((ref) {
  throw UnimplementedError('databaseProvider must be overridden at startup');
});

final apiClientProvider = Provider<HisaabApiClient?>((ref) => null);

final authRepoProvider = Provider<AuthRepository>((ref) {
  return LocalAuthRepository(ref.watch(databaseProvider));
});

final personalRepoProvider = Provider<PersonalRepository>((ref) {
  return LocalPersonalRepository(ref.watch(databaseProvider));
});

final loanRepoProvider = Provider<LoanRepository>((ref) {
  return LocalLoanRepository(ref.watch(databaseProvider));
});

final groupRepoProvider = Provider<GroupRepository>((ref) {
  return LocalGroupRepository(ref.watch(databaseProvider));
});

final notificationRepoProvider = Provider<NotificationRepository>((ref) {
  return LocalNotificationRepository(ref.watch(databaseProvider));
});

final reportRepoProvider = Provider<ReportRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final auth = ref.watch(authRepoProvider);
  final personal = ref.watch(personalRepoProvider);
  final loan = ref.watch(loanRepoProvider);
  final group = ref.watch(groupRepoProvider);
  return LocalReportRepository(db, personal, loan, group, authRepo: auth);
});

class RevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataRevisionProvider = NotifierProvider<RevisionNotifier, int>(
  RevisionNotifier.new,
);

class MonthKeyNotifier extends Notifier<String> {
  @override
  String build() => CalendarDate.currentMonthKey();

  void setMonth(String monthKey) => state = monthKey;
  void shift(int delta) => state = CalendarDate.shiftMonth(state, delta);
}

final selectedMonthProvider = NotifierProvider<MonthKeyNotifier, String>(
  MonthKeyNotifier.new,
);

final currentUserProvider = Provider<UserProfile?>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(authRepoProvider).currentUser;
});

final themeModeProvider = Provider<ThemeMode>((ref) {
  final user = ref.watch(currentUserProvider);
  return switch (user?.theme ?? AppThemePreference.light) {
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
    AppThemePreference.system => ThemeMode.system,
  };
});

final unreadNotificationsProvider = Provider<int>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(notificationRepoProvider).unreadCount();
});

final categoriesByIdProvider = Provider<Map<String, Category>>((ref) {
  ref.watch(dataRevisionProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) return {};
  final cats = ref.watch(personalRepoProvider).listCategories(includeArchived: true);
  return {for (final c in cats) c.id: c};
});

/// Memoized dashboard computation scoped by [monthKey] and [dataRevisionProvider].
final dashboardDataProvider = Provider.family<DashboardData, String>((ref, monthKey) {
  ref.watch(dataRevisionProvider);
  return ref.watch(reportRepoProvider).getDashboard(monthKey);
});

/// Memoized personal month summary scoped by [monthKey] and [dataRevisionProvider].
final personalMonthSummaryProvider =
    Provider.family<PersonalMonthSummary, String>((ref, monthKey) {
  ref.watch(dataRevisionProvider);
  return ref.watch(personalRepoProvider).getMonthSummary(monthKey);
});

/// Memoized personal report analytics scoped by date range and [dataRevisionProvider].
final personalReportProvider = Provider.family<PersonalReportData,
    ({String startYmd, String endYmd})>((ref, range) {
  ref.watch(dataRevisionProvider);
  return ref.watch(reportRepoProvider).getPersonalReport(
        startYmd: range.startYmd,
        endYmd: range.endYmd,
      );
});

enum AppTabSyncTarget {
  dashboard('tab:dashboard'),
  personal('tab:personal'),
  groups('tab:groups'),
  reports('tab:reports'),
  notifications('tab:notifications'),
  settings('tab:settings');

  const AppTabSyncTarget(this.key);
  final String key;
}

class TabSyncState {
  const TabSyncState({
    this.activeKeys = const {},
    this.lastError,
  });

  final Set<String> activeKeys;
  final String? lastError;

  bool isSyncing(String key) => activeKeys.contains(key);
  bool get isAnySyncing => activeKeys.isNotEmpty;
}

class TabSyncNotifier extends Notifier<TabSyncState> {
  final Map<String, Future<void>> _inFlight = {};
  final Map<String, DateTime> _lastTriggeredAt = {};

  @override
  TabSyncState build() => const TabSyncState();

  Future<void> syncTab(
    AppTabSyncTarget target, {
    bool skipIfTriggeredRecently = false,
  }) {
    if (ref.read(authRepoProvider).currentUser == null) {
      return Future.value();
    }
    return _runSync(
      target.key,
      skipIfTriggeredRecently: skipIfTriggeredRecently,
      action: () async {
        switch (target) {
          case AppTabSyncTarget.dashboard:
            await Future.wait([
              ref.read(authRepoProvider).refresh(),
              ref.read(personalRepoProvider).refresh(),
              ref.read(groupRepoProvider).refresh(),
              ref.read(notificationRepoProvider).refresh(),
            ]);
          case AppTabSyncTarget.personal:
            await ref.read(personalRepoProvider).refresh();
          case AppTabSyncTarget.groups:
            await ref.read(groupRepoProvider).refresh();
          case AppTabSyncTarget.reports:
            await ref.read(personalRepoProvider).refresh();
          case AppTabSyncTarget.notifications:
            await ref.read(notificationRepoProvider).refresh();
          case AppTabSyncTarget.settings:
            await ref.read(authRepoProvider).refresh();
        }
      },
    );
  }

  Future<void> syncGroup(
    String groupId, {
    bool skipIfTriggeredRecently = false,
  }) {
    if (ref.read(authRepoProvider).currentUser == null) {
      return Future.value();
    }
    return _runSync(
      'group:$groupId',
      skipIfTriggeredRecently: skipIfTriggeredRecently,
      action: () => ref.read(groupRepoProvider).refreshGroup(groupId),
    );
  }

  Future<void> _runSync(
    String key, {
    required bool skipIfTriggeredRecently,
    required Future<void> Function() action,
  }) {
    final existing = _inFlight[key];
    if (existing != null) return existing;

    if (skipIfTriggeredRecently) {
      final last = _lastTriggeredAt[key];
      if (last != null &&
          DateTime.now().difference(last) < const Duration(milliseconds: 800)) {
        return Future.value();
      }
    }

    _lastTriggeredAt[key] = DateTime.now();
    state = TabSyncState(
      activeKeys: {...state.activeKeys, key},
      lastError: null,
    );

    late final Future<void> run;
    run = () async {
      var succeeded = false;
      String? errorMessage;
      try {
        await action();
        succeeded = true;
      } catch (e) {
        errorMessage = e.toString();
      } finally {
        if (identical(_inFlight[key], run)) {
          _inFlight.remove(key);
        }
        if (ref.mounted) {
          final nextKeys = Set<String>.from(state.activeKeys)..remove(key);
          state = TabSyncState(
            activeKeys: nextKeys,
            lastError: errorMessage,
          );
          if (succeeded || ref.read(authRepoProvider).currentUser == null) {
            ref.read(dataRevisionProvider.notifier).bump();
          }
        }
      }
    }();

    _inFlight[key] = run;
    return run;
  }
}

final tabSyncProvider = NotifierProvider<TabSyncNotifier, TabSyncState>(
  TabSyncNotifier.new,
);
