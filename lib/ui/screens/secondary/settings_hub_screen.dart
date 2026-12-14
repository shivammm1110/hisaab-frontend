import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class SettingsHubScreen extends ConsumerStatefulWidget {
  const SettingsHubScreen({super.key});

  @override
  ConsumerState<SettingsHubScreen> createState() => _SettingsHubScreenState();
}

class _SettingsHubScreenState extends ConsumerState<SettingsHubScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(tabSyncProvider.notifier)
          .syncTab(AppTabSyncTarget.settings, skipIfTriggeredRecently: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final ext = context.hisaab;

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(tabSyncProvider.notifier).syncTab(AppTabSyncTarget.settings),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
        SoftCard(
          onTap: () => context.push('/settings/profile'),
          child: Row(
            children: [
              MemberAvatar(initials: user?.initials ?? 'U', size: 54),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.name ?? 'User',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user?.email ?? '',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SoftCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingsNavRow(
                icon: Icons.person_outline_rounded,
                title: 'Profile',
                subtitle: 'Display name and initials avatar',
                onTap: () => context.push('/settings/profile'),
              ),
              const Divider(height: 1),
              _SettingsNavRow(
                icon: Icons.security_rounded,
                title: 'Security',
                subtitle: 'Password, email & active sessions',
                onTap: () => context.push('/settings/security'),
              ),
              const Divider(height: 1),
              _SettingsNavRow(
                icon: Icons.palette_outlined,
                title: 'Preferences',
                subtitle:
                    'Theme (${user?.theme.label ?? 'Light'}) & timezone',
                onTap: () => context.push('/settings/preferences'),
              ),
              const Divider(height: 1),
              _SettingsNavRow(
                icon: Icons.category_outlined,
                title: 'Categories',
                subtitle: 'Manage custom expense & income categories',
                onTap: () => context.push('/personal/categories'),
              ),
              const Divider(height: 1),
              _SettingsNavRow(
                icon: Icons.insights_rounded,
                title: 'Personal Reports',
                subtitle: 'Spending trends, charts & CSV export',
                onTap: () => context.go('/reports'),
              ),
              const Divider(height: 1),
              _SettingsNavRow(
                icon: Icons.folder_copy_outlined,
                title: 'Data & Privacy',
                subtitle: 'Export JSON/CSV or delete account',
                onTap: () => context.push('/settings/data'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: ext.negativeColor,
            side: BorderSide(color: ext.negativeColor.withValues(alpha: 0.4)),
          ),
          onPressed: () async {
            try {
              await ref.read(authRepoProvider).logout();
              ref.read(dataRevisionProvider.notifier).bump();
              if (context.mounted) context.go('/');
            } catch (e) {
              if (context.mounted) showAppError(context, e);
            }
          },
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text('Log out'),
        ),
        ],
      ),
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  const _SettingsNavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          icon,
          color: Theme.of(context).colorScheme.primary,
          size: 20,
        ),
      ),
      title: Text(title, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      trailing: const Icon(Icons.chevron_right_rounded),
    );
  }
}
