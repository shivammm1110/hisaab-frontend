import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../state/providers.dart';
import 'common_widgets.dart';
import 'quick_add_sheet.dart';

class HisaabShell extends ConsumerWidget {
  const HisaabShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  static String _pageTitleForLocation(String loc) {
    if (loc.startsWith('/dashboard')) return 'Hisaab';
    if (loc.startsWith('/personal/categories')) return 'Categories';
    if (loc.startsWith('/personal')) return 'Personal';
    if (loc.startsWith('/groups')) return 'Groups';
    if (loc.startsWith('/reports')) return 'Reports';
    if (loc.startsWith('/notifications')) return 'Notifications';
    if (loc.startsWith('/settings')) return 'Settings';
    return 'Hisaab';
  }

  static int _bottomNavIndex(String loc) {
    if (loc.startsWith('/dashboard')) return 0;
    if (loc.startsWith('/personal')) return 1;
    if (loc.startsWith('/groups')) return 2;
    if (loc.startsWith('/reports')) return 3;
    return -1;
  }

  void _openTab(BuildContext context, WidgetRef ref, String path, AppTabSyncTarget target) {
    ref.read(tabSyncProvider.notifier).syncTab(target);
    context.go(path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final unread = ref.watch(unreadNotificationsProvider);
    final isSyncing = ref.watch(tabSyncProvider.select((s) => s.isAnySyncing));
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 900;

    final bodyContent = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Stack(
          children: [
            child,
            if (isSyncing)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LinearProgressIndicator(minHeight: 2.5),
              ),
          ],
        ),
      ),
    );

    if (isDesktop) {
      return Scaffold(
        body: Row(
          children: [
            _DesktopSidebar(
              location: location,
              userName: user?.name ?? 'User',
              initials: user?.initials ?? 'U',
              unreadCount: unread,
              onQuickAdd: () => showQuickAddSheet(context, ref),
              onSelectTab: (path, target) => _openTab(context, ref, path, target),
            ),
            Expanded(child: bodyContent),
          ],
        ),
      );
    }

    final navIdx = _bottomNavIndex(location);
    final showMainChrome = _isTopLevelRoute(location);

    return Scaffold(
      appBar: showMainChrome
          ? AppBar(
              title: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: HisaabColors.heroGradient,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      '₹',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _pageTitleForLocation(location),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              actions: [
                _NotificationBellButton(
                  unreadCount: unread,
                  onTap: () => _openTab(
                    context,
                    ref,
                    '/notifications',
                    AppTabSyncTarget.notifications,
                  ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: GestureDetector(
                    onTap: () => _openTab(
                      context,
                      ref,
                      '/settings',
                      AppTabSyncTarget.settings,
                    ),
                    child: Tooltip(
                      message: 'Profile & Settings',
                      child: MemberAvatar(
                        initials: user?.initials ?? 'U',
                        size: 36,
                      ),
                    ),
                  ),
                ),
              ],
            )
          : null,
      body: bodyContent,
      bottomNavigationBar: showMainChrome
          ? _MobileBottomBar(
              activeIndex: navIdx,
              onSelect: (idx) {
                switch (idx) {
                  case 0:
                    _openTab(
                      context,
                      ref,
                      '/dashboard',
                      AppTabSyncTarget.dashboard,
                    );
                  case 1:
                    _openTab(
                      context,
                      ref,
                      '/personal',
                      AppTabSyncTarget.personal,
                    );
                  case 2:
                    _openTab(
                      context,
                      ref,
                      '/groups',
                      AppTabSyncTarget.groups,
                    );
                  case 3:
                    _openTab(
                      context,
                      ref,
                      '/reports',
                      AppTabSyncTarget.reports,
                    );
                }
              },
              onQuickAdd: () => showQuickAddSheet(context, ref),
            )
          : null,
    );
  }

  static bool _isTopLevelRoute(String loc) {
    return loc == '/dashboard' ||
        loc == '/personal' ||
        loc == '/groups' ||
        loc == '/reports' ||
        loc == '/notifications' ||
        loc == '/settings';
  }
}

class _NotificationBellButton extends StatelessWidget {
  const _NotificationBellButton({
    required this.unreadCount,
    required this.onTap,
  });

  final int unreadCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Notifications',
      onPressed: onTap,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_none_rounded, size: 25),
          if (unreadCount > 0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: HisaabColors.negative,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  unreadCount > 9 ? '9+' : '$unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MobileBottomBar extends StatelessWidget {
  const _MobileBottomBar({
    required this.activeIndex,
    required this.onSelect,
    required this.onQuickAdd,
  });

  final int activeIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onQuickAdd;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return Container(
      decoration: BoxDecoration(
        color: ext.cardSurface,
        border: Border(top: BorderSide(color: ext.borderColor)),
        boxShadow: Theme.of(context).brightness == Brightness.light
            ? const [
                BoxShadow(
                  color: HisaabColors.shadow,
                  blurRadius: 18,
                  offset: Offset(0, -4),
                ),
              ]
            : null,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: _BottomNavItem(
                  icon: Icons.home_rounded,
                  label: 'Home',
                  selected: activeIndex == 0,
                  onTap: () => onSelect(0),
                ),
              ),
              Expanded(
                child: _BottomNavItem(
                  icon: Icons.account_balance_wallet_rounded,
                  label: 'Personal',
                  selected: activeIndex == 1,
                  onTap: () => onSelect(1),
                ),
              ),
              // Centre "+" quick-add button (C1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: GestureDetector(
                  key: const Key('quick_add_button'),
                  onTap: onQuickAdd,
                  child: Tooltip(
                    message: 'Quick add',
                    child: Container(
                      width: 52,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: HisaabColors.heroGradient,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x386741C8),
                            blurRadius: 14,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _BottomNavItem(
                  icon: Icons.groups_rounded,
                  label: 'Groups',
                  selected: activeIndex == 2,
                  onTap: () => onSelect(2),
                ),
              ),
              Expanded(
                child: _BottomNavItem(
                  icon: Icons.insights_rounded,
                  label: 'Reports',
                  selected: activeIndex == 3,
                  onTap: () => onSelect(3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final muted = context.hisaab.mutedText;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? secondary : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: selected ? primary : muted),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? primary : muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.location,
    required this.userName,
    required this.initials,
    required this.unreadCount,
    required this.onQuickAdd,
    required this.onSelectTab,
  });

  final String location;
  final String userName;
  final String initials;
  final int unreadCount;
  final VoidCallback onQuickAdd;
  final void Function(String path, AppTabSyncTarget target) onSelectTab;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: ext.cardSurface,
        border: Border(right: BorderSide(color: ext.borderColor)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: HisaabColors.heroGradient,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: const Text(
                  '₹',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hisaab',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      'Money made calm',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onQuickAdd,
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('Quick add'),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              children: [
                _SidebarTile(
                  icon: Icons.home_rounded,
                  label: 'Home',
                  selected: location.startsWith('/dashboard'),
                  onTap: () => onSelectTab('/dashboard', AppTabSyncTarget.dashboard),
                ),
                _SidebarTile(
                  icon: Icons.account_balance_wallet_rounded,
                  label: 'Personal',
                  selected: location.startsWith('/personal'),
                  onTap: () => onSelectTab('/personal', AppTabSyncTarget.personal),
                ),
                _SidebarTile(
                  icon: Icons.groups_rounded,
                  label: 'Groups',
                  selected: location.startsWith('/groups'),
                  onTap: () => onSelectTab('/groups', AppTabSyncTarget.groups),
                ),
                _SidebarTile(
                  icon: Icons.insights_rounded,
                  label: 'Reports',
                  selected: location.startsWith('/reports'),
                  onTap: () => onSelectTab('/reports', AppTabSyncTarget.reports),
                ),
                _SidebarTile(
                  icon: Icons.notifications_rounded,
                  label: 'Notifications',
                  badgeCount: unreadCount,
                  selected: location.startsWith('/notifications'),
                  onTap: () =>
                      onSelectTab('/notifications', AppTabSyncTarget.notifications),
                ),
                _SidebarTile(
                  icon: Icons.settings_rounded,
                  label: 'Settings',
                  selected: location.startsWith('/settings'),
                  onTap: () => onSelectTab('/settings', AppTabSyncTarget.settings),
                ),
              ],
            ),
          ),
          SoftCard(
            padding: const EdgeInsets.all(12),
            radius: 18,
            onTap: () => context.go('/settings/profile'),
            child: Row(
              children: [
                MemberAvatar(initials: initials, size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userName,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Profile & settings',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final muted = context.hisaab.mutedText;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? secondary : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 21, color: selected ? primary : muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? primary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                if (badgeCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: HisaabColors.negative,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
