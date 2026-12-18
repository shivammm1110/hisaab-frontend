import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

class GroupInviteScreen extends ConsumerStatefulWidget {
  const GroupInviteScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupInviteScreen> createState() => _GroupInviteScreenState();
}

class _GroupInviteScreenState extends ConsumerState<GroupInviteScreen> {
  int _expiryDays = 7;
  bool _singleUse = false;
  String? _claimMemberId;
  String? _generatedRawToken;
  bool _creating = false;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;

    return GroupHeaderScaffold(
      groupId: widget.groupId,
      activeTab: GroupSectionTab.invite,
      builder: (context, detail) {
        final isReadOnly = detail.group.isArchived || detail.group.isDeleted;
        final isAdminOrOwner = detail.callerMember.role != MemberRole.member;
        final placeholders = detail.members
            .where((m) => m.isActive && m.isPlaceholder)
            .toList();
        if (_claimMemberId != null &&
            !placeholders.any((p) => p.id == _claimMemberId)) {
          _claimMemberId = null;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isAdminOrOwner)
              SoftCard(
                child: Text(
                  'Only group Admins or the Owner can generate or revoke invite links.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: ext.mutedText,
                      ),
                ),
              )
            else if (detail.group.isDeleted)
              SoftCard(
                child: Text(
                  'New invitation links cannot be created because this group was deleted.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: ext.mutedText,
                      ),
                ),
              )
            else if (detail.group.isArchived)
              SoftCard(
                child: Text(
                  'Unarchive this group to create new invitation links.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: ext.mutedText,
                      ),
                ),
              )
            else ...[
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Create invite link',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Expires after',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 1, label: SegmentLabel('1 day')),
                          ButtonSegment(value: 7, label: SegmentLabel('7 days')),
                          ButtonSegment(value: 30, label: SegmentLabel('30 days')),
                        ],
                        selected: {_expiryDays},
                        onSelectionChanged: (s) =>
                            setState(() => _expiryDays = s.first),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Single-use link'),
                      subtitle: const Text('Expires automatically after 1 join'),
                      value: _singleUse,
                      onChanged: (v) => setState(() => _singleUse = v),
                    ),
                    if (placeholders.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String?>(
                        initialValue: _claimMemberId,
                        decoration: const InputDecoration(
                          labelText: 'Reserve for name-only member (optional)',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Anyone joining'),
                          ),
                          for (final p in placeholders)
                            DropdownMenuItem<String?>(
                              value: p.id,
                              child: Text('Claim "${p.displayName}"'),
                            ),
                        ],
                        onChanged: (v) => setState(() => _claimMemberId = v),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _creating ? null : _createInvite,
                      icon: const Icon(Icons.add_link_rounded, size: 19),
                      label: const Text('Generate invite link'),
                    ),
                  ],
                ),
              ),
              if (_generatedRawToken != null) ...[
                const SizedBox(height: 14),
                SoftCard(
                  color: ext.positiveSurface,
                  borderColor: ext.positiveColor.withValues(alpha: 0.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'New invite link ready',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: ext.positiveColor),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Copy or share this link now. For security, only its SHA-256 hash is saved.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ext.cardSurface,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: SelectableText(
                          'hisaab://invite/$_generatedRawToken',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(
                                  text: 'Join my Hisaab group "${detail.group.name}": /invite/$_generatedRawToken',
                                ),
                              );
                              showAppMessage(context, 'Invite copied!');
                            },
                            icon: const Icon(Icons.copy_rounded, size: 17),
                            label: const Text('Copy message'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                context.push('/invite/$_generatedRawToken'),
                            icon: const Icon(Icons.open_in_new_rounded, size: 17),
                            label: const Text('Open preview'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 18),
            Text(
              'Active links (${detail.invites.length})',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            if (detail.invites.isEmpty)
              SoftCard(
                child: Text(
                  'No active invite links.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: ext.mutedText,
                      ),
                ),
              )
            else
              SoftCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < detail.invites.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Builder(
                        builder: (context) {
                          final inv = detail.invites[i];
                          final usesLabel = inv.maxUses != null
                              ? '${inv.useCount}/${inv.maxUses} used'
                              : '${inv.useCount} joined';
                          return ListTile(
                            leading: Icon(
                              Icons.link_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            title: Text(
                              'Expires ${CalendarDate.formatTimestamp(inv.expiresAt)}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            subtitle: Text(usesLabel),
                            trailing: (isAdminOrOwner && !isReadOnly)
                                ? TextButton(
                                    onPressed: () async {
                                      try {
                                        await ref
                                            .read(groupRepoProvider)
                                            .revokeInvite(
                                              groupId: widget.groupId,
                                              inviteId: inv.id,
                                            );
                                        ref
                                            .read(dataRevisionProvider.notifier)
                                            .bump();
                                        if (context.mounted) {
                                          showAppMessage(
                                            context,
                                            'Invite link revoked.',
                                          );
                                        }
                                      } catch (e) {
                                        if (context.mounted) {
                                          showAppError(context, e);
                                        }
                                      }
                                    },
                                    child: Text(
                                      'Revoke',
                                      style: TextStyle(color: ext.negativeColor),
                                    ),
                                  )
                                : null,
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _createInvite() async {
    setState(() => _creating = true);
    try {
      final res = await ref.read(groupRepoProvider).createInvite(
            groupId: widget.groupId,
            expiryDays: _expiryDays,
            singleUse: _singleUse,
            claimMemberId: _claimMemberId,
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (mounted) {
        setState(() => _generatedRawToken = res.rawToken);
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }
}
