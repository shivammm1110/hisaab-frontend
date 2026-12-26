import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../data/repositories.dart';
import '../../domain/models.dart';
import '../../domain/money.dart';
import '../../state/providers.dart';
import 'common_widgets.dart';

/// Shared confirmation + deletion flow for group owners across group screens.
Future<bool> confirmAndDeleteGroup(
  BuildContext context,
  WidgetRef ref, {
  required String groupId,
  required String groupName,
  bool isDirect = false,
  bool navigateToGroups = false,
}) async {
  final ok = await showConfirmDialog(
    context,
    title: isDirect ? 'Delete split with $groupName?' : 'Delete $groupName?',
    message: isDirect
        ? 'This permanently deletes this 1-to-1 split ledger and cancels pending settlement requests.'
        : 'This permanently deletes the group, cancels pending settlement requests, and removes access for all members.',
    confirmLabel: isDirect ? 'Delete split' : 'Delete group',
    destructive: true,
  );
  if (!ok || !context.mounted) return false;
  try {
    await ref.read(groupRepoProvider).deleteGroup(groupId);
    try {
      await ref.read(notificationRepoProvider).refresh();
    } catch (_) {}
    ref.read(dataRevisionProvider.notifier).bump();
    if (context.mounted) {
      showAppMessage(context, isDirect ? '1-to-1 split deleted.' : 'Group deleted.');
      if (navigateToGroups) {
        context.go('/groups');
      }
    }
    return true;
  } catch (e) {
    if (context.mounted) showAppError(context, e);
    return false;
  }
}

enum GroupSectionTab {
  expenses('Expenses', Icons.receipt_long_rounded),
  balances('Balances', Icons.balance_rounded),
  members('Members', Icons.people_outline_rounded),
  activity('Activity', Icons.history_rounded),
  reports('Reports', Icons.pie_chart_outline_rounded),
  invite('Invite', Icons.link_rounded),
  settings('Settings', Icons.tune_rounded);

  const GroupSectionTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

class GroupHeaderScaffold extends ConsumerStatefulWidget {
  const GroupHeaderScaffold({
    super.key,
    required this.groupId,
    required this.activeTab,
    this.builder,
    this.sliverBuilder,
    this.onReachEnd,
    this.floatingActionButton,
  }) : assert(builder != null || sliverBuilder != null);

  final String groupId;
  final GroupSectionTab activeTab;
  final Widget Function(BuildContext context, GroupDetailData detail)? builder;
  final List<Widget> Function(BuildContext context, GroupDetailData detail)?
      sliverBuilder;
  final VoidCallback? onReachEnd;
  final Widget? floatingActionButton;

  @override
  ConsumerState<GroupHeaderScaffold> createState() =>
      _GroupHeaderScaffoldState();
}

class _GroupHeaderScaffoldState extends ConsumerState<GroupHeaderScaffold> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(tabSyncProvider.notifier)
          .syncGroup(widget.groupId, skipIfTriggeredRecently: true);
    });
  }

  @override
  void didUpdateWidget(covariant GroupHeaderScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupId != widget.groupId) {
      Future.microtask(() {
        if (!mounted) return;
        ref
            .read(tabSyncProvider.notifier)
            .syncGroup(widget.groupId, skipIfTriggeredRecently: true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    late final GroupDetailData detail;
    try {
      detail = ref.watch(groupRepoProvider).getGroupDetail(widget.groupId);
    } catch (e) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => context.go('/groups'),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: const Text('Group'),
        ),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: ErrorRetryCard(
            message: e.toString(),
            onRetry: () => context.go('/groups'),
          ),
        ),
      );
    }

    final callerBalance =
        detail.balances.byMemberId(detail.callerMember.id)?.netPaise ?? 0;
    final isDirect = detail.group.isDirect;
    final showBalancesRedDot = detail.pendingRequestsForCaller.isNotEmpty;
    final visibleTabs = isDirect
        ? const [
            GroupSectionTab.expenses,
            GroupSectionTab.balances,
            GroupSectionTab.activity,
          ]
        : GroupSectionTab.values;
    final headerTitle = detail.displayTitle;

    return Scaffold(
      floatingActionButton: widget.floatingActionButton,
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (widget.onReachEnd != null &&
              notification.metrics.pixels >=
                  notification.metrics.maxScrollExtent - 320) {
            widget.onReachEnd!();
          }
          return false;
        },
        child: RefreshIndicator(
          onRefresh: () =>
              ref.read(tabSyncProvider.notifier).syncGroup(widget.groupId),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
            SliverToBoxAdapter(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Back to shared',
                            onPressed: () {
                              ref
                                  .read(tabSyncProvider.notifier)
                                  .syncTab(AppTabSyncTarget.groups);
                              context.go('/groups');
                            },
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.secondary,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: isDirect
                              ? Text(
                                  detail.peerInitials,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                )
                              : Text(
                                  detail.group.emoji,
                                  style: const TextStyle(fontSize: 23),
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      headerTitle,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.titleLarge,
                                    ),
                                  ),
                                  if (detail.group.isDeleted) ...[
                                    const SizedBox(width: 8),
                                    PillBadge(
                                      label: 'Deleted',
                                      backgroundColor:
                                          context.hisaab.negativeSurface,
                                      textColor: context.hisaab.negativeColor,
                                      icon: Icons.block_rounded,
                                    ),
                                  ] else if (detail.group.isArchived) ...[
                                    const SizedBox(width: 8),
                                    PillBadge(
                                      label: 'Archived',
                                      backgroundColor:
                                          context.hisaab.warningSurface,
                                      textColor: context.hisaab.warningColor,
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                isDirect
                                    ? '1-to-1 split'
                                    : '${detail.members.where((m) => m.isActive).length} active · ${detail.group.type.label}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (detail.callerMember.role == MemberRole.owner &&
                            !detail.group.isDeleted)
                          PopupMenuButton<String>(
                            tooltip: 'Owner options',
                            onSelected: (action) async {
                              if (action == 'settings') {
                                _navigateTab(
                                  context,
                                  widget.groupId,
                                  GroupSectionTab.settings,
                                );
                              } else if (action == 'archive') {
                                try {
                                  await ref.read(groupRepoProvider).setArchived(
                                        widget.groupId,
                                        archived: !detail.group.isArchived,
                                      );
                                  ref.read(dataRevisionProvider.notifier).bump();
                                } catch (e) {
                                  if (context.mounted) showAppError(context, e);
                                }
                              } else if (action == 'delete') {
                                await confirmAndDeleteGroup(
                                  context,
                                  ref,
                                  groupId: widget.groupId,
                                  groupName: headerTitle,
                                  isDirect: isDirect,
                                  navigateToGroups: true,
                                );
                              }
                            },
                            itemBuilder: (_) => isDirect
                                ? [
                                    PopupMenuItem(
                                      value: 'archive',
                                      child: Text(
                                        detail.group.isArchived
                                            ? 'Unarchive split'
                                            : 'Archive split',
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Delete split'),
                                    ),
                                  ]
                                : const [
                                    PopupMenuItem(
                                      value: 'settings',
                                      child: Text('Group settings'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Delete group'),
                                    ),
                                  ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (detail.group.isDeleted) ...[
                      SoftCard(
                        color: context.hisaab.negativeSurface,
                        borderColor: context.hisaab.negativeColor
                            .withValues(alpha: 0.35),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              color: context.hisaab.negativeColor,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Deleted by ${detail.group.deletedByName ?? 'owner'}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: context.hisaab.negativeColor,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'This ${isDirect ? '1-to-1 split' : 'group'} is read-only. You can still view past history or leave to remove it from your list.',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                  if (detail.callerMember.role !=
                                      MemberRole.owner) ...[
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      key: const Key('leave_deleted_group_button'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            context.hisaab.negativeColor,
                                        side: BorderSide(
                                          color: context.hisaab.negativeColor
                                              .withValues(alpha: 0.45),
                                        ),
                                      ),
                                      onPressed: () async {
                                        final ok = await showConfirmDialog(
                                          context,
                                          title:
                                              'Leave ${isDirect ? '1-to-1 split' : detail.group.name}?',
                                          message:
                                              'This will remove this deleted ${isDirect ? 'split' : 'group'} from your active list without affecting other members.',
                                          confirmLabel: isDirect
                                              ? 'Leave split'
                                              : 'Leave group',
                                          destructive: true,
                                        );
                                        if (!ok || !context.mounted) return;
                                        try {
                                          await ref
                                              .read(groupRepoProvider)
                                              .leaveGroup(widget.groupId);
                                          ref
                                              .read(
                                                  dataRevisionProvider.notifier)
                                              .bump();
                                          if (context.mounted) {
                                            showAppMessage(
                                              context,
                                              isDirect
                                                  ? 'Left 1-to-1 split.'
                                                  : 'Left deleted group.',
                                            );
                                            context.go('/groups');
                                          }
                                        } catch (e) {
                                          if (context.mounted) {
                                            showAppError(context, e);
                                          }
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.logout_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        isDirect ? 'Leave split' : 'Leave group',
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    SoftCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      color: context.hisaab.softSurface,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Total spent',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  Money.formatInr(detail.balances.groupTotalPaise),
                                  style: tabularStyle(
                                    Theme.of(context).textTheme.titleLarge,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          BalanceBadge(
                            netPaise: callerBalance,
                            positivePrefix: 'You are owed ',
                            negativePrefix: 'You owe ',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final tab in visibleTabs)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _TabPill(
                                tab: tab,
                                selected: tab == widget.activeTab,
                                showDot: tab == GroupSectionTab.balances &&
                                    showBalancesRedDot,
                                onTap: () =>
                                    _navigateTab(context, widget.groupId, tab),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
          ),
          if (widget.sliverBuilder != null)
            ...widget.sliverBuilder!(context, detail)
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverToBoxAdapter(
                child: widget.builder!(context, detail),
              ),
            ),
        ],
      ),
      ),
      ),
    );
  }

  void _navigateTab(BuildContext context, String groupId, GroupSectionTab tab) {
    ref.read(tabSyncProvider.notifier).syncGroup(groupId);
    final path = switch (tab) {
      GroupSectionTab.expenses => '/groups/$groupId',
      GroupSectionTab.balances => '/groups/$groupId/balances',
      GroupSectionTab.members => '/groups/$groupId/members',
      GroupSectionTab.activity => '/groups/$groupId/activity',
      GroupSectionTab.reports => '/groups/$groupId/reports',
      GroupSectionTab.invite => '/groups/$groupId/invite',
      GroupSectionTab.settings => '/groups/$groupId/settings',
    };
    context.go(path);
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.tab,
    required this.selected,
    this.showDot = false,
    required this.onTap,
  });

  final GroupSectionTab tab;
  final bool selected;
  final bool showDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: selected
          ? primary
          : context.hisaab.cardSurface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? primary : context.hisaab.borderColor,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                tab.icon,
                size: 16,
                color: selected ? Colors.white : context.hisaab.mutedText,
              ),
              const SizedBox(width: 6),
              Text(
                tab.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? Colors.white
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
              if (showDot) ...[
                const SizedBox(width: 6),
                Semantics(
                  label: 'Pending settlement request',
                  child: Container(
                    key: const Key('balances_tab_red_dot'),
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: HisaabColors.negative,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? Colors.white
                            : context.hisaab.cardSurface,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
