import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/env.dart';
import 'data/api_auth_repository.dart';
import 'data/api_client.dart';
import 'data/api_group_repository.dart';
import 'data/api_notification_repository.dart';
import 'data/api_personal_repository.dart';
import 'data/api_report_repository.dart';
import 'data/local_api_cache.dart';
import 'data/local_database.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppEnv.load();
  final prefs = await SharedPreferences.getInstance();
  final cacheBox = await _openApiCacheBox();
  final cache = LocalApiCache(prefs, hiveBox: cacheBox);
  final database = await LocalHisaabDatabase.open();
  final apiClient = HisaabApiClient(prefs: prefs);

  late final ApiAuthRepository authRepo;
  late final ApiPersonalRepository personalRepo;
  late final ApiGroupRepository groupRepo;
  late final ApiNotificationRepository notificationRepo;
  late final ApiReportRepository reportRepo;

  personalRepo = ApiPersonalRepository(
    client: apiClient,
    getCurrentUser: () => authRepo.currentUser,
    cache: cache,
  );
  groupRepo = ApiGroupRepository(
    client: apiClient,
    getCurrentUser: () => authRepo.currentUser,
    onClearPendingInvite: () => authRepo.setPendingInviteToken(null),
    cache: cache,
  );
  notificationRepo = ApiNotificationRepository(
    client: apiClient,
    getCurrentUser: () => authRepo.currentUser,
    cache: cache,
  );
  reportRepo = ApiReportRepository(
    getCurrentUser: () => authRepo.currentUser,
    personalRepo: personalRepo,
    groupRepo: groupRepo,
  );
  authRepo = ApiAuthRepository(
    client: apiClient,
    shadowDb: database,
    cache: cache,
    onCacheRestored: () {
      personalRepo.loadFromCache();
      groupRepo.loadFromCache();
      notificationRepo.loadFromCache();
    },
    onSessionReady: () => Future.wait([
      personalRepo.syncFromServer(),
      groupRepo.syncFromServer(),
      notificationRepo.syncFromServer(),
    ]),
    onSignedOut: () {
      personalRepo.clear();
      groupRepo.clear();
      notificationRepo.clear();
    },
  );

  await authRepo.restoreSession(fastCacheBoot: true);

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(database),
        apiClientProvider.overrideWithValue(apiClient),
        authRepoProvider.overrideWithValue(authRepo),
        personalRepoProvider.overrideWithValue(personalRepo),
        groupRepoProvider.overrideWithValue(groupRepo),
        notificationRepoProvider.overrideWithValue(notificationRepo),
        reportRepoProvider.overrideWithValue(reportRepo),
      ],
      child: const HisaabApp(),
    ),
  );
}

Future<Box<String>?> _openApiCacheBox() async {
  try {
    if (!kIsWeb) {
      final appDocDir = await getApplicationDocumentsDirectory();
      Hive.init(appDocDir.path);
    }
    return await Hive.openBox<String>(LocalApiCache.hiveBoxName);
  } catch (_) {
    try {
      await Hive.deleteBoxFromDisk(LocalApiCache.hiveBoxName);
      return await Hive.openBox<String>(LocalApiCache.hiveBoxName);
    } catch (_) {
      return null;
    }
  }
}
