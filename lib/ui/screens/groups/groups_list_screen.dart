import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

class GroupsListScreen extends ConsumerStatefulWidget {
  const GroupsListScreen({super.key});

  @override
  ConsumerState<GroupsListScreen> createState() => _GroupsListScreenState();
}

class _GroupsListScreenState extends ConsumerState<GroupsListScreen> {
  GroupStatus _status = GroupStatus.active;
  final _searchCtrl = TextEditingController();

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
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final groups = ref
        .watch(groupRepoProvider)
        .listGroups(status: _status, search: _searchCtrl.text);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/groups/new'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New group'),
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(tabSyncProvider.notifier).syncTab(AppTabSyncTarget.groups),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: SegmentedButton<GroupStatus>(
                      segments: const [
                        ButtonSegment(
                          value: GroupStatus.active,
                          label: SegmentLabel('Active'),
                        ),
                        ButtonSegment(
                          value: GroupStatus.archived,
                          label: SegmentLabel('Archived'),
                        ),
                      ],
                      selected: {_status},
                      onSelectionChanged: (s) =>
                          setState(() => _status = s.first),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search groups...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          if (groups.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
              sliver: SliverToBoxAdapter(
                child: EmptyStateCard(
                  icon: Icons.groups_rounded,
                  title: _status == GroupStatus.active
                      ? 'No active groups yet'
                      : 'No archived groups',
                  subtitle: _status == GroupStatus.active
                      ? 'Start a trip, flat, or event group and split expenses fairly.'
                      : 'Archived groups appear here in read-only mode.',
                  actionLabel:
                      _status == GroupStatus.active ? 'Create group' : null,
                  onAction: _status == GroupStatus.active
                      ? () => context.push('/groups/new')
                      : null,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverList.separated(
                itemCount: groups.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  final item = groups[idx];
                  return SoftCard(
                    onTap: () => context.go('/groups/${item.group.id}'),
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
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                  BalanceBadge(
                                    netPaise: item.callerNetPaise,
                                    positivePrefix: 'You are owed ',
                                    negativePrefix: 'You owe ',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (item.callerMember.role == MemberRole.owner)
                          PopupMenuButton<String>(
                            tooltip: 'Owner actions',
                            onSelected: (action) {
                              if (action == 'settings') {
                                context.go('/groups/${item.group.id}/settings');
                              } else if (action == 'delete') {
                                confirmAndDeleteGroup(
                                  context,
                                  ref,
                                  groupId: item.group.id,
                                  groupName: item.group.name,
                                );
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
                          const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
      ),
    );
  }
}
