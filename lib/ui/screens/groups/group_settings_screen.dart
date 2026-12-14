import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

class GroupSettingsScreen extends ConsumerStatefulWidget {
  const GroupSettingsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupSettingsScreen> createState() =>
      _GroupSettingsScreenState();
}

class _GroupSettingsScreenState extends ConsumerState<GroupSettingsScreen> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  late GroupType _type;
  late String _emoji;
  String? _startsOn;
  String? _endsOn;
  bool _initialized = false;
  bool _saving = false;

  static const _emojiChoices = [
    '✈️',
    '🏖️',
    '🎉',
    '🏡',
    '🛋️',
    '🎊',
    '🍕',
    '🏔️',
    '🚗',
    '✨',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _init(GroupDetailData detail) {
    if (_initialized) return;
    _initialized = true;
    _nameCtrl.text = detail.group.name;
    _descCtrl.text = detail.group.description;
    _type = detail.group.type;
    _emoji = detail.group.emoji;
    _startsOn = detail.group.startsOn;
    _endsOn = detail.group.endsOn;
  }

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;

    return GroupHeaderScaffold(
      groupId: widget.groupId,
      activeTab: GroupSectionTab.settings,
      builder: (context, detail) {
        _init(detail);
        final isAdminOrOwner = detail.callerMember.role != MemberRole.member;
        final isOwner = detail.callerMember.role == MemberRole.owner;
        final registeredOthers = detail.members
            .where(
              (m) =>
                  m.isActive &&
                  !m.isPlaceholder &&
                  m.id != detail.callerMember.id,
            )
            .toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Group details',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in _emojiChoices)
                        GestureDetector(
                          onTap: isAdminOrOwner
                              ? () => setState(() => _emoji = e)
                              : null,
                          child: Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _emoji == e
                                  ? Theme.of(context).colorScheme.secondary
                                  : ext.softSurface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _emoji == e
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.transparent,
                                width: 1.6,
                              ),
                            ),
                            child: Text(e, style: const TextStyle(fontSize: 22)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _nameCtrl,
                    enabled: isAdminOrOwner,
                    decoration: const InputDecoration(labelText: 'Group name'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<GroupType>(
                    initialValue: _type,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [
                      for (final t in GroupType.values)
                        DropdownMenuItem(
                          value: t,
                          child: Text('${t.defaultEmoji} ${t.label}'),
                        ),
                    ],
                    onChanged: isAdminOrOwner
                        ? (v) {
                            if (v != null) setState(() => _type = v);
                          }
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _descCtrl,
                    enabled: isAdminOrOwner,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isAdminOrOwner
                              ? () async {
                                  final d = await pickCalendarDate(
                                    context,
                                    initialYmd:
                                        _startsOn ?? CalendarDate.today(),
                                  );
                                  if (d != null) {
                                    setState(() => _startsOn = d);
                                  }
                                }
                              : null,
                          child: Text(
                            _startsOn != null
                                ? 'Start: ${CalendarDate.formatDisplay(_startsOn!)}'
                                : 'Start date',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isAdminOrOwner
                              ? () async {
                                  final d = await pickCalendarDate(
                                    context,
                                    initialYmd: _endsOn ??
                                        _startsOn ??
                                        CalendarDate.today(),
                                  );
                                  if (d != null) setState(() => _endsOn = d);
                                }
                              : null,
                          child: Text(
                            _endsOn != null
                                ? 'End: ${CalendarDate.formatDisplay(_endsOn!)}'
                                : 'End date',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isAdminOrOwner) ...[
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _saving ? null : _saveDetails,
                      child: const Text('Save details'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            SoftCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.download_rounded),
                title: const Text('Export group CSV'),
                subtitle: const Text('All expenses and settlements'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  final csv =
                      ref.read(reportRepoProvider).exportGroupCsv(widget.groupId);
                  Clipboard.setData(ClipboardData(text: csv));
                  showAppMessage(context, 'Group CSV copied to clipboard!');
                },
              ),
            ),
            if (isAdminOrOwner) ...[
              const SizedBox(height: 14),
              SoftCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    detail.group.isArchived
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                  ),
                  title: Text(
                    detail.group.isArchived
                        ? 'Unarchive group'
                        : 'Archive group',
                  ),
                  subtitle: Text(
                    detail.group.isArchived
                        ? 'Allow adding and editing expenses again'
                        : 'Make group read-only for everyone',
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: () async {
                      try {
                        await ref.read(groupRepoProvider).setArchived(
                              widget.groupId,
                              archived: !detail.group.isArchived,
                            );
                        ref.read(dataRevisionProvider.notifier).bump();
                      } catch (e) {
                        if (context.mounted) showAppError(context, e);
                      }
                    },
                    child: Text(
                      detail.group.isArchived ? 'Unarchive' : 'Archive',
                    ),
                  ),
                ),
              ),
            ],
            if (isOwner) ...[
              const SizedBox(height: 14),
              SoftCard(
                borderColor: ext.negativeColor.withValues(alpha: 0.35),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Owner controls',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(color: ext.negativeColor),
                    ),
                    const SizedBox(height: 10),
                    if (registeredOthers.isNotEmpty) ...[
                      OutlinedButton.icon(
                        onPressed: () => _transferOwnershipSheet(
                          context,
                          registeredOthers,
                        ),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: const Text('Transfer ownership'),
                      ),
                      const SizedBox(height: 10),
                    ],
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: ext.negativeColor,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        final ok = await showTypedConfirmDialog(
                          context,
                          title: 'Delete ${detail.group.name}?',
                          message:
                              'This permanently hides the group and its ledger for all members.',
                          expectedText: detail.group.name,
                          confirmLabel: 'Delete group',
                        );
                        if (!ok) return;
                        try {
                          await ref
                              .read(groupRepoProvider)
                              .deleteGroup(widget.groupId);
                          ref.read(dataRevisionProvider.notifier).bump();
                          if (context.mounted) {
                            showAppMessage(context, 'Group deleted.');
                            context.go('/groups');
                          }
                        } catch (e) {
                          if (context.mounted) showAppError(context, e);
                        }
                      },
                      icon: const Icon(Icons.delete_forever_rounded, size: 18),
                      label: const Text('Delete group'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _saveDetails() async {
    setState(() => _saving = true);
    try {
      await ref.read(groupRepoProvider).updateGroup(
            groupId: widget.groupId,
            name: _nameCtrl.text,
            type: _type,
            emoji: _emoji,
            description: _descCtrl.text,
            startsOn: _startsOn,
            endsOn: _endsOn,
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (mounted) showAppMessage(context, 'Group settings saved.');
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _transferOwnershipSheet(
    BuildContext context,
    List<GroupMember> candidates,
  ) async {
    var selected = candidates.first.id;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Container(
          decoration: BoxDecoration(
            color: ctx.hisaab.cardSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Transfer group ownership',
                style: Theme.of(ctx).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'You will become an Admin and the selected member will become the sole Owner.',
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: selected,
                items: [
                  for (final m in candidates)
                    DropdownMenuItem(value: m.id, child: Text(m.displayName)),
                ],
                onChanged: (v) {
                  if (v != null) setModal(() => selected = v);
                },
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () async {
                  try {
                    await ref.read(groupRepoProvider).transferOwnership(
                          groupId: widget.groupId,
                          toMemberId: selected,
                        );
                    ref.read(dataRevisionProvider.notifier).bump();
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop();
                    }
                    if (context.mounted) {
                      showAppMessage(context, 'Ownership transferred.');
                    }
                  } catch (e) {
                    if (ctx.mounted) showAppError(ctx, e);
                  }
                },
                child: const Text('Confirm transfer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
