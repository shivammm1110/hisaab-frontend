import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../data/api_notification_repository.dart';
import '../../state/providers.dart';
import 'common_widgets.dart';
import 'quick_add_sheet.dart';

class HisaabShell extends ConsumerStatefulWidget {
  const HisaabShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  ConsumerState<HisaabShell> createState() => _HisaabShellState();
}

class _HisaabShellState extends ConsumerState<HisaabShell>
    with WidgetsBindingObserver {
  Timer? _pollTimer;
  Timer? _reconnectTimer;
  StreamSubscription<({int unreadCount, int totalCount, String? latestId, String? reason})>?
      _sseSub;
  Future<void>? _silentSyncInFlight;
  DateTime? _lastSyncAt;
  int _reconnectAttempts = 0;
  bool _disposed = false;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      if (!mounted || _disposed) return;
      _syncRealtimeAttachment(ref.read(authRepoProvider).currentUser?.id);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _stopRealtime();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    if (state == AppLifecycleState.resumed) {
      final userId = ref.read(authRepoProvider).currentUser?.id;
      if (userId != null) {
        _startPolling();
        if (_sseSub == null && _reconnectTimer == null) {
          _connectSse();
        }
        unawaited(_silentCheckAndSync());
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _stopRealtime();
    }
  }

  void _syncRealtimeAttachment(String? userId) {
    if (_disposed) return;
    if (userId == _activeUserId) return;
    _stopRealtime();
    _activeUserId = userId;
    if (userId == null) return;
    if (ref.read(notificationRepoProvider) is! ApiNotificationRepository) {
      return;
    }
    _startPolling();
    _connectSse();
    unawaited(_silentCheckAndSync());
  }

  void _stopRealtime() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _sseSub?.cancel();
    _sseSub = null;
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (_disposed) return;
      final last = _lastSyncAt;
      if (last != null &&
          DateTime.now().difference(last) < const Duration(seconds: 5)) {
        return;
      }
      unawaited(_silentCheckAndSync());
    });
  }

  void _connectSse() {
    if (_disposed) return;
    final repo = ref.read(notificationRepoProvider);
    if (repo is! ApiNotificationRepository) return;
    if (ref.read(authRepoProvider).currentUser == null) return;

    _sseSub?.cancel();
    _sseSub = repo.watchLiveEvents().listen(
      (event) {
        if (_disposed) return;
        _reconnectAttempts = 0;
        final changed = event.unreadCount != repo.unreadCount() ||
            event.totalCount != repo.totalCount ||
            event.latestId != repo.latestId ||
            event.reason == 'group_deleted';
        if (changed) {
          unawaited(
            _applyFullSilentSync(
              refreshGroups: _shouldRefreshGroupsForReason(event.reason),
            ),
          );
        }
      },
      onError: (_) {
        _sseSub = null;
        _scheduleSseReconnect();
      },
      onDone: () {
        _sseSub = null;
        _scheduleSseReconnect();
      },
      cancelOnError: true,
    );
  }

  void _scheduleSseReconnect() {
    if (_disposed || _activeUserId == null) return;
    if (ref.read(notificationRepoProvider) is! ApiNotificationRepository) {
      return;
    }
    _reconnectTimer?.cancel();
    final delaySecs = switch (_reconnectAttempts) {
      0 => 2,
      1 => 5,
      2 => 10,
      _ => 20,
    };
    _reconnectAttempts += 1;
    _reconnectTimer = Timer(Duration(seconds: delaySecs), () {
      _reconnectTimer = null;
      _connectSse();
    });
  }

  static bool _shouldRefreshGroupsForReason(String? reason) {
    if (reason == null) return false;
    return reason == 'group_deleted' ||
        reason.contains('settlement') ||
        reason.contains('expense') ||
        reason.contains('member') ||
        reason.contains('ownership');
  }

  Future<void> _silentCheckAndSync() {
    final existing = _silentSyncInFlight;
    if (existing != null) return existing;

    final future = () async {
      final repo = ref.read(notificationRepoProvider);
      if (repo is! ApiNotificationRepository) return;
      if (ref.read(authRepoProvider).currentUser == null) return;
      _lastSyncAt = DateTime.now();
      try {
        final result = await repo.syncIfChanged();
        if (result.changed && mounted && !_disposed) {
          try {
            await ref.read(groupRepoProvider).refresh();
          } catch (_) {}
          if (mounted && !_disposed) {
            ref.read(dataRevisionProvider.notifier).bump();
          }
        }
      } catch (_) {
        // Silent background check; explicit user actions surface errors cleanly.
      } finally {
        _silentSyncInFlight = null;
      }
    }();
    _silentSyncInFlight = future;
    return future;
  }

  Future<void> _applyFullSilentSync({bool refreshGroups = false}) {
    final existing = _silentSyncInFlight;
    if (existing != null) return existing;

    final future = () async {
      final repo = ref.read(notificationRepoProvider);
      if (repo is! ApiNotificationRepository) return;
      if (ref.read(authRepoProvider).currentUser == null) return;
      _lastSyncAt = DateTime.now();
      try {
        await repo.syncFromServer();
        if (refreshGroups) {
          try {
            await ref.read(groupRepoProvider).refresh();
          } catch (_) {}
        }
        if (mounted && !_disposed) {
          ref.read(dataRevisionProvider.notifier).bump();
        }
      } catch (_) {
        // Silent sync only.
      } finally {
        _silentSyncInFlight = null;
      }
    }();
    _silentSyncInFlight = future;
    return future;
  }

  static String _pageTitleForLocation(String loc) {
    if (loc.startsWith('/dashboard')) return 'Hisaab';
    if (loc.startsWith('/personal/categories')) return 'Categories';
    if (loc.startsWith('/personal')) return 'Personal';
    if (loc.startsWith('/groups') || loc.startsWith('/shared')) return 'Shared';
    if (loc.startsWith('/reports')) return 'Reports';
    if (loc.startsWith('/notifications')) return 'Notifications';
    if (loc.startsWith('/settings')) return 'Settings';
    return 'Hisaab';
  }

  static int _bottomNavIndex(String loc) {
    if (loc.startsWith('/dashboard')) return 0;
    if (loc.startsWith('/personal')) return 1;
    if (loc.startsWith('/groups') || loc.startsWith('/shared')) return 2;
    if (loc.startsWith('/reports')) return 3;
    return -1;
  }

  void _openTab(BuildContext context, WidgetRef ref, String path, AppTabSyncTarget target) {
    ref.read(tabSyncProvider.notifier).syncTab(target);
    context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (user?.id != _activeUserId) {
      Future.microtask(() => _syncRealtimeAttachment(user?.id));
    }
    final location = widget.location;
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 900;

    final bodyContent = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Stack(
          children: [
            widget.child,
            const _SyncProgressOverlay(),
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
                  const HisaabLogoMark(size: 32, radius: 10, withShadow: false),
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
                _LiveNotificationBellButton(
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
        loc == '/shared' ||
        loc == '/reports' ||
        loc == '/notifications' ||
        loc == '/settings';
  }
}

class _SyncProgressOverlay extends ConsumerWidget {
  const _SyncProgressOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSyncing = ref.watch(tabSyncProvider.select((s) => s.isAnySyncing));
    if (!isSyncing) return const SizedBox.shrink();
    return const Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: LinearProgressIndicator(minHeight: 2.5),
    );
  }
}

class _LiveNotificationBellButton extends ConsumerWidget {
  const _LiveNotificationBellButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(unreadNotificationsProvider);
    return _NotificationBellButton(
      unreadCount: unreadCount,
      onTap: onTap,
    );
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
              right: 0,
              top: 0,
              child: Semantics(
                label: '$unreadCount unread notifications',
                child: Container(
                  key: const Key('notification_red_dot'),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: HisaabColors.negative,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      width: 1.5,
                    ),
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
                  icon: Icons.people_alt_rounded,
                  label: 'Shared',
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
    required this.onQuickAdd,
    required this.onSelectTab,
  });

  final String location;
  final String userName;
  final String initials;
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
              const HisaabLogoMark(size: 38, radius: 12, withShadow: false),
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
                  icon: Icons.people_alt_rounded,
                  label: 'Shared',
                  selected:
                      location.startsWith('/groups') || location.startsWith('/shared'),
                  onTap: () => onSelectTab('/groups', AppTabSyncTarget.groups),
                ),
                _SidebarTile(
                  icon: Icons.insights_rounded,
                  label: 'Reports',
                  selected: location.startsWith('/reports'),
                  onTap: () => onSelectTab('/reports', AppTabSyncTarget.reports),
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final unreadCount = ref.watch(unreadNotificationsProvider);
                    return _SidebarTile(
                      icon: Icons.notifications_rounded,
                      label: 'Notifications',
                      badgeCount: unreadCount,
                      selected: location.startsWith('/notifications'),
                      onTap: () => onSelectTab(
                        '/notifications',
                        AppTabSyncTarget.notifications,
                      ),
                    );
                  },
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
                  Semantics(
                    label: '$badgeCount unread notifications',
                    child: Container(
                      key: const Key('sidebar_notification_red_dot'),
                      width: 9,
                      height: 9,
                      decoration: const BoxDecoration(
                        color: HisaabColors.negative,
                        shape: BoxShape.circle,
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
