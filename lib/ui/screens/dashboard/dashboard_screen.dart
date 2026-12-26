import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/common_widgets.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(tabSyncProvider.notifier)
          .syncTab(AppTabSyncTarget.dashboard, skipIfTriggeredRecently: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final firstName = ref.watch(
      currentUserProvider.select((u) => (u?.name ?? 'Friend').split(' ').first),
    );
    final monthKey = ref.watch(selectedMonthProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final data = ref.watch(dashboardDataProvider(monthKey));
    final showLoadingSkeleton = data.isCompletelyEmpty &&
        ref.watch(
          tabSyncProvider
              .select((s) => s.isSyncing(AppTabSyncTarget.dashboard.key)),
        );
    final ext = context.hisaab;

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(tabSyncProvider.notifier).syncTab(AppTabSyncTarget.dashboard),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hello, $firstName',
                    style: Theme.of(context).textTheme.displayMedium,
                  ),
                  Text(
                    'Your personal & shared balances at a glance',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              MonthSwitcherBar(
                monthKey: monthKey,
                onShift: (delta) =>
                    ref.read(selectedMonthProvider.notifier).shift(delta),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (showLoadingSkeleton) ...[
            const DashboardLoadingSkeleton(),
          ] else if (data.isCompletelyEmpty) ...[
            HeroGradientCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Start your Hisaab',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your ledger is fresh and clean. Choose how you would like to begin:',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: HisaabColors.primary,
                        ),
                        onPressed: () => context.push('/personal/new'),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add transaction'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          foregroundColor: Colors.white,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                        onPressed: () => context.push('/groups/new'),
                        icon: const Icon(Icons.groups_rounded, size: 18),
                        label: const Text('Create group'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else ...[
            HeroGradientCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${CalendarDate.formatMonthLabel(monthKey)} Net Cashflow',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => context.go('/reports'),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Full reports →',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    Money.formatInr(
                      data.monthSummary.netPaise,
                      showSign: true,
                    ),
                    style: tabularStyle(
                      Theme.of(context).textTheme.displayLarge?.copyWith(
                            color: Colors.white,
                            fontSize: 36,
                          ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _HeroStatPill(
                          label: 'Total Income',
                          value: Money.formatInr(data.monthSummary.incomePaise),
                          icon: Icons.arrow_downward_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _HeroStatPill(
                          label: 'Total Expenses',
                          value: Money.formatInr(data.monthSummary.expensePaise),
                          icon: Icons.arrow_upward_rounded,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: SoftCard(
                    onTap: () => context.go('/groups'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.call_received_rounded,
                              size: 16,
                              color: ext.positiveColor,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Owed to you',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          Money.formatInr(data.totalOwedToYouPaise),
                          style: tabularStyle(
                            Theme.of(context).textTheme.titleLarge?.copyWith(
                                  color: ext.positiveColor,
                                ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Across active splits',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SoftCard(
                    onTap: () => context.go('/groups'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.call_made_rounded,
                              size: 16,
                              color: ext.negativeColor,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'You owe',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          Money.formatInr(data.totalYouOwePaise),
                          style: tabularStyle(
                            Theme.of(context).textTheme.titleLarge?.copyWith(
                                  color: ext.negativeColor,
                                ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Across active splits',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            // Top active shared splits
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Active shared splits',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/groups'),
                  child: const Text('See all'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (data.topGroups.isEmpty)
              SoftCard(
                onTap: () => context.push('/groups/new'),
                child: Row(
                  children: [
                    Icon(Icons.people_alt_rounded, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('No shared splits yet. Tap to start one.'),
                    ),
                    const Icon(Icons.add_rounded),
                  ],
                ),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final g in data.topGroups)
                    SizedBox(
                      width: MediaQuery.sizeOf(context).width >= 720
                          ? 290
                          : double.infinity,
                      child: SoftCard(
                        padding: const EdgeInsets.all(14),
                        onTap: () => context.go('/groups/${g.group.id}'),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.secondary,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: g.group.isDirect
                                  ? Text(
                                      g.peerInitials,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    )
                                  : Text(
                                      g.group.emoji,
                                      style: const TextStyle(fontSize: 21),
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    g.displayTitle,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Total ${Money.formatInr(g.totalSpentPaise)}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            BalanceBadge(
                              netPaise: g.callerNetPaise,
                              positivePrefix: '+',
                              negativePrefix: '−',
                              zeroLabel: 'Even',
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Group Activities',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/groups'),
                  child: const Text('See all'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (data.recentGroupActivities.isEmpty)
              SoftCard(
                onTap: () => context.go('/groups'),
                child: Row(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('No group activity recorded yet.'),
                    ),
                  ],
                ),
              )
            else
              SoftCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0;
                        i < data.recentGroupActivities.take(6).length;
                        i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _GroupActivityHomeRow(
                        activity: data.recentGroupActivities[i],
                        onTap: () {
                          final a = data.recentGroupActivities[i];
                          if (a.entityType == 'settlement') {
                            context.go('/groups/${a.groupId}/settle');
                          } else if (a.entityType == 'expense' &&
                              a.action != GroupActivityAction.expenseDeleted) {
                            context.push(
                              '/groups/${a.groupId}/expenses/${a.entityId}',
                            );
                          } else {
                            context.go('/groups/${a.groupId}');
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 780;
                final donut = CategoryDonutCard(
                  title: 'Spending by Category',
                  slices: data.categorySlices,
                  onTapCategory: (_) => context.go('/personal'),
                );
                final trend = SixMonthTrendCard(months: data.sixMonthTrend);
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: donut),
                      const SizedBox(width: 14),
                      Expanded(child: trend),
                    ],
                  );
                }
                return Column(
                  children: [
                    donut,
                    const SizedBox(height: 14),
                    trend,
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Recent personal entries',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/personal'),
                  child: const Text('See all'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (data.recentTransactions.isEmpty)
              EmptyStateCard(
                icon: Icons.receipt_long_rounded,
                title: 'No personal entries yet',
                subtitle: 'Log your first income or expense in a few taps.',
                actionLabel: 'Add transaction',
                onAction: () => context.push('/personal/new'),
              )
            else
              SoftCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < data.recentTransactions.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _RecentTxnRow(
                        txn: data.recentTransactions[i],
                        category: categories[data.recentTransactions[i].categoryId],
                        onTap: () => context.push(
                          '/personal/${data.recentTransactions[i].id}',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ],
        ),
      ),
    );
  }
}

class _HeroStatPill extends StatelessWidget {
  const _HeroStatPill({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 17),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 11.5,
                  ),
                ),
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: tabularStyle(
                    const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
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

class _RecentTxnRow extends StatelessWidget {
  const _RecentTxnRow({
    required this.txn,
    required this.category,
    required this.onTap,
  });

  final PersonalTransaction txn;
  final Category? category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final catColor = Color(category?.colorValue ?? 0xFF6741C8);
    final isIncome = txn.kind == TransactionKind.income;

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: catColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(
          categoryIconData(category?.iconKey ?? 'category'),
          color: catColor,
          size: 20,
        ),
      ),
      title: Text(
        txn.note.isNotEmpty ? txn.note : (category?.name ?? 'Transaction'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      subtitle: Text(
        '${category?.name ?? 'Other'} · ${CalendarDate.formatFriendlyDay(txn.txnDate)}',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      trailing: Text(
        Money.formatInr(
          isIncome ? txn.amountPaise : -txn.amountPaise,
          showSign: true,
        ),
        style: tabularStyle(
          Theme.of(context).textTheme.titleMedium?.copyWith(
                color: isIncome ? ext.positiveColor : ext.negativeColor,
              ),
        ),
      ),
    );
  }
}

class _GroupActivityHomeRow extends StatelessWidget {
  const _GroupActivityHomeRow({
    required this.activity,
    required this.onTap,
  });

  final GroupActivity activity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final meta = activity.metadata;
    final groupName = (meta?['groupName'] as String?) ?? 'Group';
    final amountPaise = (meta?['amountPaise'] as num?)?.toInt();
    final statusBadge = activity.entityType == 'settlement'
        ? SettlementStatusBadge.fromRaw(meta?['status'])
        : null;

    final iconData = switch (activity.action) {
      GroupActivityAction.settlementRequested => Icons.pending_actions_rounded,
      GroupActivityAction.settlementConfirmed => Icons.check_circle_rounded,
      GroupActivityAction.settlementRejected => Icons.cancel_outlined,
      _ => switch (activity.action.filterGroup) {
          'Expense' => Icons.receipt_long_rounded,
          'Settlement' => Icons.swap_horiz_rounded,
          'Member' => Icons.person_outline_rounded,
          'Invite' => Icons.link_rounded,
          _ => Icons.groups_rounded,
        },
    };

    final typeLabel = switch (activity.action) {
      GroupActivityAction.groupDeleted => 'Group Deleted',
      GroupActivityAction.expenseAdded => 'Expense Added',
      GroupActivityAction.expenseUpdated => 'Expense Updated',
      GroupActivityAction.expenseDeleted => 'Expense Deleted',
      GroupActivityAction.settlementRequested => 'Settlement Request',
      GroupActivityAction.settlementConfirmed => 'Settlement Completed',
      GroupActivityAction.settlementRejected => 'Settlement Rejected',
      GroupActivityAction.settlementRecorded => 'Settlement',
      GroupActivityAction.settlementDeleted => 'Settlement Removed',
      _ => activity.action.filterGroup,
    };

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: CircleAvatar(
        backgroundColor: Theme.of(context).colorScheme.secondary,
        child: Icon(
          iconData,
          size: 19,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      title: Text(
        activity.summary,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$groupName · $typeLabel · ${CalendarDate.formatTimestamp(activity.createdAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (statusBadge != null) SettlementStatusBadge(status: statusBadge),
          ],
        ),
      ),
      trailing: amountPaise != null
          ? Text(
              Money.formatInr(amountPaise),
              style: tabularStyle(
                Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: statusBadge == SettlementStatus.completed
                          ? ext.positiveColor
                          : Theme.of(context).colorScheme.onSurface,
                    ),
              ),
            )
          : const Icon(Icons.chevron_right_rounded, size: 18),
    );
  }
}
