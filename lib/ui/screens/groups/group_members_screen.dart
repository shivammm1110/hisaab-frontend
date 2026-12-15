import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/errors.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../domain/phone.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

class GroupMembersScreen extends ConsumerWidget {
  const GroupMembersScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = context.hisaab;

    return GroupHeaderScaffold(
      groupId: groupId,
      activeTab: GroupSectionTab.members,
      builder: (context, detail) {
        final activeMembers = detail.members.where((m) => m.isActive).toList();
        final historical = detail.members.where((m) => !m.isActive).toList();
        final isAdminOrOwner = detail.callerMember.role != MemberRole.member;
        final isOwner = detail.callerMember.role == MemberRole.owner;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (isAdminOrOwner && !detail.group.isArchived) ...[
                  FilledButton.icon(
                    onPressed: () => context.go('/groups/$groupId/invite'),
                    icon: const Icon(Icons.link_rounded, size: 18),
                    label: const Text('Invite friends'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _addByPhoneDialog(context, ref),
                    icon: const Icon(Icons.person_search_rounded, size: 18),
                    label: const Text('Add by phone'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Active members (${activeMembers.length})',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            SoftCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < activeMembers.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _MemberRow(
                      member: activeMembers[i],
                      isSelf: activeMembers[i].id == detail.callerMember.id,
                      netPaise: detail.balances
                              .byMemberId(activeMembers[i].id)
                              ?.netPaise ??
                          0,
                      canPromoteDemote: isOwner &&
                          activeMembers[i].role != MemberRole.owner &&
                          !activeMembers[i].isPlaceholder,
                      canRemove: isAdminOrOwner &&
                          activeMembers[i].id != detail.callerMember.id &&
                          activeMembers[i].role != MemberRole.owner &&
                          !(detail.callerMember.role == MemberRole.admin &&
                              activeMembers[i].role != MemberRole.member),
                      onRoleChanged: (newRole) async {
                        try {
                          await ref.read(groupRepoProvider).changeMemberRole(
                                groupId: groupId,
                                memberId: activeMembers[i].id,
                                newRole: newRole,
                              );
                          ref.read(dataRevisionProvider.notifier).bump();
                        } catch (e) {
                          if (context.mounted) showAppError(context, e);
                        }
                      },
                      onRemove: () async {
                        final targetMember = activeMembers[i];
                        final targetNet = detail.balances
                                .byMemberId(targetMember.id)
                                ?.netPaise ??
                            0;
                        final balanceWarning = targetNet == 0
                            ? 'They will lose access immediately while past expenses keep their name.'
                            : targetNet > 0
                                ? '${targetMember.displayName} is currently owed ${Money.formatInr(targetNet)}. Removing them revokes access and cancels pending settlement requests immediately, while past expenses keep their name.'
                                : '${targetMember.displayName} currently owes ${Money.formatInr(-targetNet)}. Removing them revokes access and cancels pending settlement requests immediately, while past expenses keep their name.';
                        final ok = await showConfirmDialog(
                          context,
                          title: 'Remove ${targetMember.displayName}?',
                          message: balanceWarning,
                          confirmLabel: 'Remove',
                          destructive: true,
                        );
                        if (!ok) return;
                        try {
                          await ref.read(groupRepoProvider).removeMember(
                                groupId: groupId,
                                memberId: targetMember.id,
                              );
                          try {
                            await ref.read(notificationRepoProvider).refresh();
                          } catch (_) {}
                          ref.read(dataRevisionProvider.notifier).bump();
                          if (context.mounted) {
                            showAppMessage(
                              context,
                              '${targetMember.displayName} removed from the group.',
                            );
                          }
                        } catch (e) {
                          if (context.mounted) showAppError(context, e);
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
            if (historical.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'Former members',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              SoftCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < historical.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        leading: MemberAvatar(
                          initials: historical[i].initials,
                          size: 36,
                        ),
                        title: Text(historical[i].displayName),
                        subtitle: Text(
                          historical[i].status == MemberStatus.left
                              ? 'Left group'
                              : 'Removed',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: ext.negativeColor,
                side: BorderSide(color: ext.negativeColor.withValues(alpha: 0.4)),
              ),
              onPressed: () async {
                final ok = await showConfirmDialog(
                  context,
                  title: 'Leave ${detail.group.name}?',
                  message: detail.callerMember.role == MemberRole.owner
                      ? 'As Owner, you must transfer ownership in Group Settings before leaving.'
                      : 'You can only leave when your net balance is ₹0.00.',
                  confirmLabel: 'Leave group',
                  destructive: true,
                );
                if (!ok) return;
                try {
                  await ref.read(groupRepoProvider).leaveGroup(groupId);
                  ref.read(dataRevisionProvider.notifier).bump();
                  if (context.mounted) {
                    showAppMessage(context, 'Left group.');
                    context.go('/groups');
                  }
                } catch (e) {
                  if (context.mounted) showAppError(context, e);
                }
              },
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Leave group'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _addByPhoneDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final ctrl = TextEditingController();
    FoundUserSummary? matched;
    String? statusMessage;
    bool searching = false;
    bool adding = false;

    final addedMemberName = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> doSearch() async {
            final raw = ctrl.text.trim();
            if (raw.isEmpty) return;
            setDialogState(() {
              searching = true;
              matched = null;
              statusMessage = null;
            });
            try {
              final normalized = PhoneUtils.normalize(raw);
              final found = await ref
                  .read(groupRepoProvider)
                  .searchUserByPhone(normalized);
              setDialogState(() {
                matched = found;
                if (found == null) {
                  statusMessage =
                      'No registered Hisaab account found for $normalized.';
                } else if (found.isSelf) {
                  statusMessage = 'That is your own phone number.';
                }
              });
            } catch (e) {
              setDialogState(
                () => statusMessage =
                    e is AppException ? e.message : e.toString(),
              );
            } finally {
              setDialogState(() => searching = false);
            }
          }

          Future<void> doAdd() async {
            if (matched == null || matched!.isSelf) return;
            setDialogState(() {
              adding = true;
              statusMessage = null;
            });
            try {
              await ref.read(groupRepoProvider).addRegisteredMember(
                    groupId: groupId,
                    userId: matched!.id,
                  );
              if (ctx.mounted) {
                Navigator.of(ctx).pop(matched!.name);
              }
            } catch (e) {
              setDialogState(() {
                adding = false;
                statusMessage = e is AppException ? e.message : e.toString();
              });
            }
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: const Text('Add member by phone'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: ctrl,
                        autofocus: true,
                        keyboardType: TextInputType.phone,
                        onSubmitted: (_) => doSearch(),
                        decoration: const InputDecoration(
                          labelText: 'Phone number',
                          hintText: '+91 98765 43210',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: searching ? null : doSearch,
                      child: searching
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Find'),
                    ),
                  ],
                ),
                if (matched != null && !matched!.isSelf) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.secondary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        MemberAvatar(
                          initials: matched!.name.isNotEmpty
                              ? matched!.name[0].toUpperCase()
                              : 'U',
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                matched!.name,
                                style: Theme.of(ctx).textTheme.titleMedium,
                              ),
                              Text(
                                'Registered account',
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (statusMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    statusMessage!,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              if (matched != null && !matched!.isSelf)
                FilledButton(
                  onPressed: adding ? null : doAdd,
                  child: adding
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text('Add ${matched!.name}'),
                ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
    if (addedMemberName != null && context.mounted) {
      ref.read(dataRevisionProvider.notifier).bump();
      showAppMessage(context, '$addedMemberName added to the group.');
    }
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.isSelf,
    required this.netPaise,
    required this.canPromoteDemote,
    required this.canRemove,
    required this.onRoleChanged,
    required this.onRemove,
  });

  final GroupMember member;
  final bool isSelf;
  final int netPaise;
  final bool canPromoteDemote;
  final bool canRemove;
  final ValueChanged<MemberRole> onRoleChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: MemberAvatar(
        initials: member.initials,
        size: 40,
        isPlaceholder: member.isPlaceholder,
      ),
      title: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            isSelf ? '${member.displayName} (You)' : member.displayName,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (member.role != MemberRole.member)
            PillBadge(label: member.role.label)
          else if (member.isPlaceholder)
            PillBadge(
              label: 'Name only',
              backgroundColor: ext.softSurface,
              textColor: ext.mutedText,
            ),
        ],
      ),
      subtitle: Text(
        netPaise == 0
            ? 'Settled'
            : netPaise > 0
                ? 'Owed ${Money.formatInr(netPaise)}'
                : 'Owes ${Money.formatInr(-netPaise)}',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      trailing: (canPromoteDemote || canRemove)
          ? PopupMenuButton<String>(
              onSelected: (action) {
                if (action == 'promote') onRoleChanged(MemberRole.admin);
                if (action == 'demote') onRoleChanged(MemberRole.member);
                if (action == 'remove') onRemove();
              },
              itemBuilder: (_) => [
                if (canPromoteDemote && member.role == MemberRole.member)
                  const PopupMenuItem(
                    value: 'promote',
                    child: Text('Promote to Admin'),
                  ),
                if (canPromoteDemote && member.role == MemberRole.admin)
                  const PopupMenuItem(
                    value: 'demote',
                    child: Text('Demote to Member'),
                  ),
                if (canRemove)
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove member'),
                  ),
              ],
            )
          : null,
    );
  }
}
