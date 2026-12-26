import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

enum _SharedFilter { all, direct, groups }

class GroupsListScreen extends ConsumerStatefulWidget {
  const GroupsListScreen({super.key});

  @override
  ConsumerState<GroupsListScreen> createState() => _GroupsListScreenState();
}

class _GroupsListScreenState extends ConsumerState<GroupsListScreen> {
  _SharedFilter _filter = _SharedFilter.all;
  GroupStatus _status = GroupStatus.active;
  final _searchCtrl = TextEditingController();
  final _debouncer = SearchDebouncer();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(tabSyncProvider.notifier)
          .syncTab(AppTabSyncTarget.groups, skipIfTriggeredRecently: true);
    });
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleArchived() {
    setState(() {
      _status = _status == GroupStatus.active
          ? GroupStatus.archived
          : GroupStatus.active;
    });
  }

  Future<void> _showNewSplitSheet(BuildContext context) async {
    final ext = context.hisaab;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: ext.cardSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ext.borderColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Start a new split',
                style: Theme.of(ctx).textTheme.headlineMedium,
              ),
              const SizedBox(height: 14),
              SoftCard(
                padding: const EdgeInsets.all(14),
                onTap: () {
                  Navigator.of(ctx).pop();
                  context.push('/groups/new-direct');
                },
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Theme.of(ctx)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(
                        Icons.person_add_alt_1_rounded,
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'New 1-to-1 split',
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Find a friend by phone number and split directly',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: ext.mutedText),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SoftCard(
                padding: const EdgeInsets.all(14),
                onTap: () {
                  Navigator.of(ctx).pop();
                  context.push('/groups/new');
                },
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: const Color(0xFF2FA37C).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(
                        Icons.groups_rounded,
                        color: Color(0xFF2FA37C),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'New group',
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Create a trip, flatmate, family, or event group',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: ext.mutedText),
                  ],
                ),
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final allItems = ref
        .watch(groupRepoProvider)
        .listGroups(
          status: _status == GroupStatus.archived ? GroupStatus.archived : null,
          search: _searchQuery,
        )
        .where(
          (g) => _status == GroupStatus.archived ? true : !g.group.isArchived,
        )
        .toList();

    final directItems = allItems.where((g) => g.isOneToOne).toList();
    final groupItems = allItems.where((g) => !g.isOneToOne).toList();

    final showDirectSection = _filter == _SharedFilter.direct ||
        (_filter == _SharedFilter.all && directItems.isNotEmpty);
    final showGroupSection = _filter == _SharedFilter.groups ||
        (_filter == _SharedFilter.all && groupItems.isNotEmpty);

    final nothingVisible =
        (_filter == _SharedFilter.all && directItems.isEmpty && groupItems.isEmpty) ||
        (_filter == _SharedFilter.direct && directItems.isEmpty) ||
        (_filter == _SharedFilter.groups && groupItems.isEmpty);

    final ext = context.hisaab;
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final showSkeleton = nothingVisible &&
        _searchQuery.isEmpty &&
        _status == GroupStatus.active &&
        ref.watch(
          tabSyncProvider
              .select((s) => s.isSyncing(AppTabSyncTarget.groups.key)),
        );

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('new_split_fab'),
        onPressed: () => _showNewSplitSheet(context),
        backgroundColor: primary,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New split'),
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(tabSyncProvider.notifier).syncTab(AppTabSyncTarget.groups),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SharedFilterBar(
                      selected: _filter,
                      onSelect: (next) => setState(() => _filter = next),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (value) => _debouncer.run(() {
                              if (mounted) {
                                setState(() => _searchQuery = value);
                              }
                            }),
                            decoration: InputDecoration(
                              hintText: 'Search chats & groups...',
                              prefixIcon: const Icon(Icons.search_rounded),
                              suffixIcon:
                                  ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _searchCtrl,
                                builder: (_, val, _) => val.text.isNotEmpty
                                    ? IconButton(
                                        onPressed: () {
                                          _debouncer.cancel();
                                          _searchCtrl.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                        icon: const Icon(Icons.close_rounded),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          key: const Key('toggle_archived_button'),
                          tooltip: _status == GroupStatus.archived
                              ? 'Showing archived'
                              : 'Show archived',
                          style: IconButton.styleFrom(
                            backgroundColor: _status == GroupStatus.archived
                                ? primary
                                : secondary,
                            foregroundColor: _status == GroupStatus.archived
                                ? Colors.white
                                : primary,
                            minimumSize: const Size(50, 50),
                          ),
                          onPressed: _toggleArchived,
                          icon: Icon(
                            _status == GroupStatus.archived
                                ? Icons.inventory_2_rounded
                                : Icons.archive_outlined,
                          ),
                        ),
                      ],
                    ),
                    if (_status == GroupStatus.archived) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          PillBadge(
                            label: 'Archived view',
                            backgroundColor: ext.warningSurface,
                            textColor: ext.warningColor,
                            icon: Icons.archive_outlined,
                          ),
                          TextButton(
                            onPressed: _toggleArchived,
                            child: const Text('Back to active'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
            if (showSkeleton)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 100),
                sliver: SliverToBoxAdapter(
                  child: ListLoadingSkeleton(),
                ),
              )
            else if (nothingVisible)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                sliver: SliverToBoxAdapter(
                  child: _buildEmptyState(context),
                ),
              )
            else ...[
              if (showDirectSection) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: _SectionHeader(
                      title: 'One-to-One',
                      count: directItems.length,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList.separated(
                    itemCount: directItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) => _DirectSplitCard(
                      item: directItems[idx],
                      onTap: () =>
                          context.go('/groups/${directItems[idx].group.id}'),
                      onOpenSettings: () => context
                          .go('/groups/${directItems[idx].group.id}/settings'),
                      onDelete: () => confirmAndDeleteGroup(
                        context,
                        ref,
                        groupId: directItems[idx].group.id,
                        groupName: directItems[idx].group.name,
                      ),
                    ),
                  ),
                ),
              ],
              if (showGroupSection) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: _SectionHeader(
                      title: 'Groups',
                      count: groupItems.length,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                  sliver: SliverList.separated(
                    itemCount: groupItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) => _GroupCard(
                      item: groupItems[idx],
                      onTap: () =>
                          context.go('/groups/${groupItems[idx].group.id}'),
                      onOpenSettings: () => context
                          .go('/groups/${groupItems[idx].group.id}/settings'),
                      onDelete: () => confirmAndDeleteGroup(
                        context,
                        ref,
                        groupId: groupItems[idx].group.id,
                        groupName: groupItems[idx].group.name,
                      ),
                    ),
                  ),
                ),
              ],
              if (!showGroupSection)
                const SliverPadding(
                  padding: EdgeInsets.only(bottom: 92),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final isArchived = _status == GroupStatus.archived;
    if (isArchived) {
      return EmptyStateCard(
        icon: Icons.archive_outlined,
        title: switch (_filter) {
          _SharedFilter.direct => 'No archived 1-to-1 splits',
          _SharedFilter.groups => 'No archived groups',
          _SharedFilter.all => 'No archived splits',
        },
        subtitle: 'Archived chats and groups appear here in read-only mode.',
        actionLabel: 'Show active',
        onAction: _toggleArchived,
      );
    }

    return switch (_filter) {
      _SharedFilter.direct => EmptyStateCard(
          icon: Icons.person_add_alt_1_rounded,
          title: 'No 1-to-1 splits yet',
          subtitle:
              'Search a friend by phone number to split bills directly.',
          actionLabel: 'New 1-to-1 split',
          onAction: () => context.push('/groups/new-direct'),
        ),
      _SharedFilter.groups => EmptyStateCard(
          icon: Icons.groups_rounded,
          title: 'No active groups yet',
          subtitle:
              'Start a trip, flat, or event group and split expenses fairly.',
          actionLabel: 'Create group',
          onAction: () => context.push('/groups/new'),
        ),
      _SharedFilter.all => EmptyStateCard(
          icon: Icons.people_alt_rounded,
          title: 'No shared splits yet',
          subtitle:
              'Split 1-to-1 with a friend or start a group for trips and flatmates.',
          actionLabel: 'New split',
          onAction: () => _showNewSplitSheet(context),
        ),
    };
  }
}

class _SharedFilterBar extends StatelessWidget {
  const _SharedFilterBar({
    required this.selected,
    required this.onSelect,
  });

  final _SharedFilter selected;
  final ValueChanged<_SharedFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).colorScheme.secondary;
    final primary = Theme.of(context).colorScheme.primary;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    Widget segment(_SharedFilter value, String label, Key key) {
      final isSelected = selected == value;
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: key,
            onTap: () => onSelect(value),
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? primary : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? Colors.white : onSurface,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: secondary.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          segment(_SharedFilter.all, 'All', const Key('shared_filter_all')),
          segment(
            _SharedFilter.direct,
            'One-to-One',
            const Key('shared_filter_direct'),
          ),
          segment(
            _SharedFilter.groups,
            'Groups',
            const Key('shared_filter_groups'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    return Row(
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: context.hisaab.mutedText,
              ),
        ),
        const Spacer(),
        Container(
          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: secondary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              color: primary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _DirectSplitCard extends StatelessWidget {
  const _DirectSplitCard({
    required this.item,
    required this.onTap,
    required this.onOpenSettings,
    required this.onDelete,
  });

  final GroupListItem item;
  final VoidCallback onTap;
  final VoidCallback onOpenSettings;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final ext = context.hisaab;
    final isPureDirect = item.group.isDirect;
    final peerPrefix = !isPureDirect && item.peerMember != null
        ? '${item.peerMember!.displayName} · '
        : '';
    final subtitleText = item.latestExpenseTitle != null
        ? '$peerPrefix${item.latestExpenseTitle} · Total ${Money.formatInr(item.totalSpentPaise)}'
        : '${peerPrefix}No expenses yet · Total ${Money.formatInr(item.totalSpentPaise)}';

    return SoftCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: secondary,
              borderRadius: BorderRadius.circular(17),
            ),
            child: isPureDirect
                ? Text(
                    item.peerInitials,
                    style: TextStyle(
                      color: primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                    ),
                  )
                : Text(
                    item.group.emoji,
                    style: const TextStyle(fontSize: 27),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CalendarDate.formatCompactActivityTime(
                        item.effectiveActivityAt,
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  subtitleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    BalanceBadge(
                      netPaise: item.callerNetPaise,
                      positivePrefix: 'You are owed ',
                      negativePrefix: 'You owe ',
                      zeroLabel: 'Settled up',
                    ),
                    if (item.group.isDeleted)
                      PillBadge(
                        label: item.group.deletedByName != null
                            ? 'Deleted by ${item.group.deletedByName}'
                            : 'Deleted by owner',
                        backgroundColor: ext.negativeSurface,
                        textColor: ext.negativeColor,
                        icon: Icons.block_rounded,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          if (!isPureDirect &&
              !item.group.isDeleted &&
              item.callerMember.role == MemberRole.owner)
            PopupMenuButton<String>(
              tooltip: 'Owner actions',
              onSelected: (action) {
                if (action == 'settings') {
                  onOpenSettings();
                } else if (action == 'delete') {
                  onDelete();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'settings',
                  child: Text('Group settings'),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete group'),
                ),
              ],
            )
          else
            Icon(Icons.chevron_right_rounded, color: ext.mutedText),
        ],
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.item,
    required this.onTap,
    required this.onOpenSettings,
    required this.onDelete,
  });

  final GroupListItem item;
  final VoidCallback onTap;
  final VoidCallback onOpenSettings;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return SoftCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondary,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Text(
              item.group.emoji,
              style: const TextStyle(fontSize: 27),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.group.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    MemberAvatarPile(
                      members: item.members,
                      size: 24,
                      maxVisible: 4,
                    ),
                    Text(
                      'Total ${Money.formatInr(item.totalSpentPaise)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    BalanceBadge(
                      netPaise: item.callerNetPaise,
                      positivePrefix: 'You are owed ',
                      negativePrefix: 'You owe ',
                      zeroLabel: 'Settled up',
                    ),
                    if (item.group.isDeleted)
                      PillBadge(
                        label: item.group.deletedByName != null
                            ? 'Deleted by ${item.group.deletedByName}'
                            : 'Deleted by owner',
                        backgroundColor: ext.negativeSurface,
                        textColor: ext.negativeColor,
                        icon: Icons.block_rounded,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          if (item.callerMember.role == MemberRole.owner && !item.group.isDeleted)
            PopupMenuButton<String>(
              tooltip: 'Owner actions',
              onSelected: (action) {
                if (action == 'settings') {
                  onOpenSettings();
                } else if (action == 'delete') {
                  onDelete();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'settings',
                  child: Text('Group settings'),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete group'),
                ),
              ],
            )
          else
            Icon(Icons.chevron_right_rounded, color: ext.mutedText),
        ],
      ),
    );
  }
}
