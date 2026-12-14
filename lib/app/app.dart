import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import 'router.dart';
import 'theme.dart';

class HisaabApp extends ConsumerWidget {
  const HisaabApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Hisaab',
      debugShowCheckedModeBanner: false,
      theme: HisaabTheme.light(),
      darkTheme: HisaabTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
