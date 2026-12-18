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
        final isReadOnly = detail.group.isArchived || detail.group.isDeleted;
        final isAdminOrOwner = detail.callerMember.role != MemberRole.member;
        final isOwner = detail.callerMember.role == MemberRole.owner;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (isAdminOrOwner && !isReadOnly) ...[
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
                      canPromoteDemote: !isReadOnly &&
                          isOwner &&
                          activeMembers[i].role != MemberRole.owner &&
                          !activeMembers[i].isPlaceholder,
                      canRemove: !isReadOnly &&
                          isAdminOrOwner &&
                          activeMembers[i].id != detail.callerMember.id &&
                          activeMembers[i].role != MemberRole.owner &&
                          !(detail.callerMember.role == MemberRole.admin &&
                              activeMembers[i].role != MemberRole.member),
                      canRenameContact: !isReadOnly &&
                          activeMembers[i].id != detail.callerMember.id &&
                          (activeMembers[i].userId != null ||
                              activeMembers[i].isGuest),
                      onRenameContact: () => _renameContactDialog(
                        context,
                        ref,
                        activeMembers[i],
                      ),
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
            if (!detail.group.isDeleted || !isOwner)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: ext.negativeColor,
                  side: BorderSide(color: ext.negativeColor.withValues(alpha: 0.4)),
                ),
                onPressed: () async {
                  final ok = await showConfirmDialog(
                    context,
                    title: 'Leave ${detail.group.name}?',
                    message: detail.group.isDeleted
                        ? 'Leaving removes this deleted group from your active list without affecting other members.'
                        : detail.callerMember.role == MemberRole.owner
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

  Future<void> _renameContactDialog(
    BuildContext context,
    WidgetRef ref,
    GroupMember member,
  ) async {
    final nameCtrl = TextEditingController(
      text: member.hasCustomName ? member.displayName : '',
    );
    String? errorMsg;
    bool saving = false;

    final savedName = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          Future<void> submit(String nextName) async {
            setDialog(() {
              saving = true;
              errorMsg = null;
            });
            try {
              final updated = await ref
                  .read(groupRepoProvider)
                  .updateMemberContactName(
                    groupId: groupId,
                    memberId: member.id,
                    name: nextName,
                  );
              if (ctx.mounted) {
                Navigator.of(ctx).pop(updated.displayName);
              }
            } catch (e) {
              setDialog(() {
                saving = false;
                errorMsg = e is AppException ? e.message : e.toString();
              });
            }
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: const Text('Custom contact name'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Only visible on your account. Changing this does not affect what other members see.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Saved name for ${member.displayNameSnapshot}',
                    hintText: 'e.g. Rahul Office',
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                  ),
                ],
              ],
            ),
            actions: [
              if (member.hasCustomName)
                TextButton(
                  onPressed: saving ? null : () => submit(''),
                  child: const Text('Reset default'),
                ),
              TextButton(
                onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving ? null : () => submit(nameCtrl.text.trim()),
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
    if (savedName != null && context.mounted) {
      ref.read(dataRevisionProvider.notifier).bump();
      showAppMessage(context, 'Contact name saved as $savedName.');
    }
  }

  Future<void> _addByPhoneDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final ctrl = TextEditingController();
    final nameCtrl = TextEditingController();
    PhoneLookupResult? lookup;
    String? searchedPhone;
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
              lookup = null;
              searchedPhone = null;
              statusMessage = null;
            });
            try {
              final normalized = PhoneUtils.normalize(raw);
              final found = await ref
                  .read(groupRepoProvider)
                  .lookupPhoneParticipant(normalized);
              nameCtrl.text =
                  found.savedContactName ?? found.guest?.defaultName ?? '';
              setDialogState(() {
                lookup = found;
                searchedPhone = normalized;
                if (found.user?.isSelf == true) {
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
            if (lookup == null || searchedPhone == null) return;
            if (lookup!.user?.isSelf == true) return;
            setDialogState(() {
              adding = true;
              statusMessage = null;
            });
            try {
              if (lookup!.user != null) {
                final custom = nameCtrl.text.trim();
                final added = await ref.read(groupRepoProvider).addRegisteredMember(
                      groupId: groupId,
                      userId: lookup!.user!.id,
                      customName: custom.isNotEmpty && custom != lookup!.user!.name
                          ? custom
                          : null,
                    );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(added.displayName);
                }
              } else {
                final guestName = nameCtrl.text.trim();
                if (guestName.isEmpty) {
                  setDialogState(() {
                    adding = false;
                    statusMessage = 'Enter a name for the guest member.';
                  });
                  return;
                }
                final added = await ref.read(groupRepoProvider).addGuestMember(
                      groupId: groupId,
                      name: guestName,
                      phone: searchedPhone!,
                    );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(added.displayName);
                }
              }
            } catch (e) {
              setDialogState(() {
                adding = false;
                statusMessage = e is AppException ? e.message : e.toString();
              });
            }
          }

          final matchedUser = lookup?.user;
          final showAddForm =
              searchedPhone != null && (matchedUser == null || !matchedUser.isSelf);

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: const Text('Add member or guest'),
            content: SingleChildScrollView(
              child: Column(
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
                            labelText: 'Mobile number',
                            hintText: '9876543210',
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
                  if (matchedUser != null && !matchedUser.isSelf) ...[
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
                            initials: matchedUser.name.isNotEmpty
                                ? matchedUser.name[0].toUpperCase()
                                : 'U',
                            size: 36,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  matchedUser.name,
                                  style: Theme.of(ctx).textTheme.titleMedium,
                                ),
                                Text(
                                  'Registered Hisaab account',
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Custom contact name (optional)',
                        hintText: 'Only visible to you',
                      ),
                    ),
                  ] else if (showAddForm) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lookup?.guest != null
                                ? 'Existing guest found for $searchedPhone'
                                : 'Not registered on Hisaab yet',
                            style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Add as a guest member. Past expenses will link automatically if they sign up with this number.',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Guest name (your contact name)',
                        hintText: 'e.g. Rahul Office',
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
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              if (showAddForm)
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
                      : Text(
                          matchedUser != null
                              ? 'Add ${matchedUser.name}'
                              : 'Add guest',
                        ),
                ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
    nameCtrl.dispose();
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
    required this.canRenameContact,
    required this.onRoleChanged,
    required this.onRemove,
    required this.onRenameContact,
  });

  final GroupMember member;
  final bool isSelf;
  final int netPaise;
  final bool canPromoteDemote;
  final bool canRemove;
  final bool canRenameContact;
  final ValueChanged<MemberRole> onRoleChanged;
  final VoidCallback onRemove;
  final VoidCallback onRenameContact;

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
          else if (member.isGuest)
            PillBadge(
              label: member.guestPhoneMasked != null
                  ? 'Guest · ${member.guestPhoneMasked}'
                  : 'Guest',
              backgroundColor: ext.warningSurface,
              textColor: ext.warningColor,
              icon: Icons.person_outline_rounded,
            )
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
      trailing: (canPromoteDemote || canRemove || canRenameContact)
          ? PopupMenuButton<String>(
              onSelected: (action) {
                if (action == 'rename') onRenameContact();
                if (action == 'promote') onRoleChanged(MemberRole.admin);
                if (action == 'demote') onRoleChanged(MemberRole.member);
                if (action == 'remove') onRemove();
              },
              itemBuilder: (_) => [
                if (canRenameContact)
                  const PopupMenuItem(
                    value: 'rename',
                    child: Text('Custom contact name'),
                  ),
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
