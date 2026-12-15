import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/models.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/server_config_dialog.dart';

class PreferencesScreen extends ConsumerWidget {
  const PreferencesScreen({super.key});

  static const _timezones = [
    'Asia/Kolkata',
    'UTC',
    'Asia/Dubai',
    'Asia/Singapore',
    'Europe/London',
    'America/New_York',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final currentTheme = user?.theme ?? AppThemePreference.light;
    final currentTz = user?.timezone ?? 'Asia/Kolkata';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/settings');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Preferences'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Appearance',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose how Hisaab looks on this device.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                SegmentedButton<AppThemePreference>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: AppThemePreference.light,
                      label: SegmentLabel('Light'),
                      icon: Icon(Icons.light_mode_outlined),
                    ),
                    ButtonSegment(
                      value: AppThemePreference.dark,
                      label: SegmentLabel('Dark'),
                      icon: Icon(Icons.dark_mode_outlined),
                    ),
                    ButtonSegment(
                      value: AppThemePreference.system,
                      label: SegmentLabel('System'),
                      icon: Icon(Icons.brightness_auto_outlined),
                    ),
                  ],
                  selected: {currentTheme},
                  onSelectionChanged: (s) async {
                    try {
                      await ref
                          .read(authRepoProvider)
                          .updatePreferences(theme: s.first);
                      ref.read(dataRevisionProvider.notifier).bump();
                    } catch (e) {
                      if (context.mounted) showAppError(context, e);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Timezone & Currency',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue:
                      _timezones.contains(currentTz) ? currentTz : 'Asia/Kolkata',
                  decoration: const InputDecoration(
                    labelText: 'Timezone',
                    prefixIcon: Icon(Icons.schedule_rounded),
                  ),
                  items: [
                    for (final tz in _timezones)
                      DropdownMenuItem(value: tz, child: Text(tz)),
                  ],
                  onChanged: (val) async {
                    if (val == null) return;
                    try {
                      await ref
                          .read(authRepoProvider)
                          .updatePreferences(timezone: val);
                      ref.read(dataRevisionProvider.notifier).bump();
                      if (context.mounted) {
                        showAppMessage(context, 'Timezone updated.');
                      }
                    } catch (e) {
                      if (context.mounted) showAppError(context, e);
                    }
                  },
                ),
                const SizedBox(height: 12),
                const InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Currency',
                    prefixIcon: Icon(Icons.currency_rupee_rounded),
                  ),
                  child: Text('INR (₹) — Indian Rupee'),
                ),
              ],
            ),
          ),
          if (ref.watch(apiClientProvider) != null) ...[
            const SizedBox(height: 14),
            SoftCard(
              onTap: () => showServerConfigDialog(context, ref),
              child: Row(
                children: [
                  const Icon(Icons.dns_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Backend server',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          ref.watch(apiClientProvider)!.baseUrl,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
