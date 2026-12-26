import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

class GroupActivityScreen extends ConsumerStatefulWidget {
  const GroupActivityScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupActivityScreen> createState() =>
      _GroupActivityScreenState();
}

class _GroupActivityScreenState extends ConsumerState<GroupActivityScreen> {
  static const int _pageSize = 40;

  String _filterGroup = 'All';
  int _visibleLimit = _pageSize;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;

    return GroupHeaderScaffold(
      groupId: widget.groupId,
      activeTab: GroupSectionTab.activity,
      onReachEnd: () {
        final detail = ref.read(groupRepoProvider).getGroupDetail(widget.groupId);
        if (_visibleLimit < detail.activities.length) {
          setState(() => _visibleLimit += _pageSize);
        }
      },
      sliverBuilder: (context, detail) {
        final filters = detail.group.isDirect
            ? const ['All', 'Expense', 'Settlement']
            : const [
                'All',
                'Expense',
                'Settlement',
                'Member',
                'Group',
                'Invite',
              ];
        final activeFilter =
            filters.contains(_filterGroup) ? _filterGroup : 'All';
        final items = detail.activities.where((a) {
          if (activeFilter == 'All') return true;
          return a.action.filterGroup == activeFilter;
        }).toList();

        final visibleCount =
            items.length < _visibleLimit ? items.length : _visibleLimit;
        final visibleItems = items.take(visibleCount).toList();
        final remainingCount = items.length - visibleItems.length;
        final liveExpenseIds = {for (final e in detail.expenses) e.id};

        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in filters)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(f),
                              selected: activeFilter == f,
                              onSelected: (_) => setState(() {
                                _filterGroup = f;
                                _visibleLimit = _pageSize;
                              }),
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
          if (items.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverToBoxAdapter(
                child: SoftCard(
                  child: Text(
                    'No matching activity yet.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: ext.mutedText,
                        ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                remainingCount > 0 ? 12 : 100,
              ),
              sliver: SliverList.builder(
                itemCount: visibleItems.length,
                itemBuilder: (context, i) {
                  final activity = visibleItems[i];
                  return GroupedCardItemSlot(
                    key: ValueKey(activity.id),
                    isFirst: i == 0,
                    isLast: i == visibleItems.length - 1,
                    child: _ActivityTile(
                      activity: activity,
                      groupId: widget.groupId,
                      expenseStillLive:
                          liveExpenseIds.contains(activity.entityId),
                    ),
                  );
                },
              ),
            ),
          if (remainingCount > 0)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverToBoxAdapter(
                child: LoadMoreListFooter(
                  remainingCount: remainingCount,
                  onLoadMore: () => setState(() => _visibleLimit += _pageSize),
                ),
              ),
            ),
        ];
      },
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    required this.activity,
    required this.groupId,
    required this.expenseStillLive,
  });

  final GroupActivity activity;
  final String groupId;
  final bool expenseStillLive;

  @override
  Widget build(BuildContext context) {
    final icon = switch (activity.action) {
      GroupActivityAction.settlementRequested => Icons.pending_actions_rounded,
      GroupActivityAction.settlementConfirmed => Icons.check_circle_rounded,
      GroupActivityAction.settlementRejected => Icons.cancel_outlined,
      _ => switch (activity.action.filterGroup) {
          'Expense' => Icons.receipt_long_rounded,
          'Settlement' => Icons.check_circle_outline_rounded,
          'Member' => Icons.person_outline_rounded,
          'Invite' => Icons.link_rounded,
          _ => Icons.groups_rounded,
        },
    };
    final settlementStatus = activity.entityType == 'settlement'
        ? SettlementStatusBadge.fromRaw(activity.metadata?['status'])
        : null;

    VoidCallback? onTap;
    if (activity.entityType == 'expense' && expenseStillLive) {
      onTap = () => context.push('/groups/$groupId/expenses/${activity.entityId}');
    } else if (activity.entityType == 'settlement') {
      onTap = () => context.push('/groups/$groupId/settle');
    } else if (activity.entityType == 'member') {
      onTap = () => context.go('/groups/$groupId/members');
    }

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: Theme.of(context).colorScheme.secondary,
        child: Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      title: Text(
        activity.summary,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
      ),
      subtitle: Row(
        children: [
          Flexible(
            child: Text(
              CalendarDate.formatTimestamp(activity.createdAt),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (settlementStatus != null) ...[
            const SizedBox(width: 8),
            SettlementStatusBadge(status: settlementStatus),
          ],
        ],
      ),
      trailing: onTap != null
          ? const Icon(Icons.chevron_right_rounded, size: 18)
          : null,
    );
  }
}
