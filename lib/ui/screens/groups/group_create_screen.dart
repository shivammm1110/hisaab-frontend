import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/phone.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class GroupCreateScreen extends ConsumerStatefulWidget {
  const GroupCreateScreen({super.key});

  @override
  ConsumerState<GroupCreateScreen> createState() => _GroupCreateScreenState();
}

class _GroupCreateScreenState extends ConsumerState<GroupCreateScreen> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _phoneSearchCtrl = TextEditingController();

  GroupType _type = GroupType.trip;
  String _emoji = GroupType.trip.defaultEmoji;
  String? _startsOn;
  String? _endsOn;
  final List<FoundUserSummary> _selectedUsers = [];
  FoundUserSummary? _matchedUser;
  String? _notFoundPhone;
  bool _searchingPhone = false;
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
    _phoneSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchByPhone() async {
    final raw = _phoneSearchCtrl.text.trim();
    if (raw.isEmpty) return;
    setState(() {
      _searchingPhone = true;
      _matchedUser = null;
      _notFoundPhone = null;
    });
    try {
      final normalized = PhoneUtils.normalize(raw);
      final match =
          await ref.read(groupRepoProvider).searchUserByPhone(normalized);
      if (!mounted) return;
      setState(() {
        _matchedUser = match;
        _notFoundPhone = match == null ? normalized : null;
      });
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _searchingPhone = false);
    }
  }

  void _addMatchedUser(FoundUserSummary user) {
    if (user.isSelf || _selectedUsers.any((u) => u.id == user.id)) return;
    setState(() {
      _selectedUsers.add(user);
      _matchedUser = null;
      _notFoundPhone = null;
      _phoneSearchCtrl.clear();
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final group = await ref.read(groupRepoProvider).createGroup(
            name: _nameCtrl.text,
            type: _type,
            emoji: _emoji,
            description: _descCtrl.text,
            startsOn: _startsOn,
            endsOn: _endsOn,
            memberUserIds: _selectedUsers.map((u) => u.id).toList(),
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;

      final inviteNow = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('${group.emoji} ${group.name} created!'),
          content: const Text(
            'Would you like to invite friends right away or jump straight to recording expenses?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Open group'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Invite friends'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (inviteNow == true) {
        context.go('/groups/${group.id}/invite');
      } else {
        context.go('/groups/${group.id}');
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/groups');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Create group'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Group icon', style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final e in _emojiChoices)
                            GestureDetector(
                              onTap: () => setState(() => _emoji = e),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                width: 46,
                                height: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _emoji == e
                                      ? Theme.of(context).colorScheme.secondary
                                      : context.hisaab.softSurface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _emoji == e
                                        ? Theme.of(context).colorScheme.primary
                                        : Colors.transparent,
                                    width: 1.8,
                                  ),
                                ),
                                child: Text(e, style: const TextStyle(fontSize: 23)),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Group name',
                          hintText: 'e.g. Manali Road Trip',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text('Type', style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in GroupType.values)
                            ChoiceChip(
                              label: Text('${t.defaultEmoji} ${t.label}'),
                              selected: _type == t,
                              onSelected: (_) => setState(() {
                                _type = t;
                                _emoji = t.defaultEmoji;
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _descCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Description (optional)',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final d = await pickCalendarDate(
                                  context,
                                  initialYmd: _startsOn ?? CalendarDate.today(),
                                );
                                if (d != null) setState(() => _startsOn = d);
                              },
                              child: Text(
                                _startsOn != null
                                    ? 'Start: ${CalendarDate.formatDisplay(_startsOn!)}'
                                    : 'Start date (opt)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final d = await pickCalendarDate(
                                  context,
                                  initialYmd:
                                      _endsOn ?? _startsOn ?? CalendarDate.today(),
                                );
                                if (d != null) setState(() => _endsOn = d);
                              },
                              child: Text(
                                _endsOn != null
                                    ? 'End: ${CalendarDate.formatDisplay(_endsOn!)}'
                                    : 'End date (opt)',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Find friends by phone number',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Search registered Hisaab users by phone and add them straight to this group.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _phoneSearchCtrl,
                              keyboardType: TextInputType.phone,
                              onSubmitted: (_) => _searchByPhone(),
                              decoration: const InputDecoration(
                                hintText: 'Mobile number (e.g. 9876543210)',
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            onPressed: _searchingPhone ? null : _searchByPhone,
                            icon: _searchingPhone
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.search_rounded, size: 18),
                            label: const Text('Find'),
                          ),
                        ],
                      ),
                      if (_matchedUser != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.secondary,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              MemberAvatar(
                                initials: _matchedUser!.name.isNotEmpty
                                    ? _matchedUser!.name[0].toUpperCase()
                                    : 'U',
                                size: 38,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _matchedUser!.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      _matchedUser!.isSelf
                                          ? 'Your account (automatically added as Owner)'
                                          : _selectedUsers.any(
                                                (u) => u.id == _matchedUser!.id,
                                              )
                                              ? 'Already selected for this group'
                                              : 'Registered user found',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (!_matchedUser!.isSelf &&
                                  !_selectedUsers.any(
                                    (u) => u.id == _matchedUser!.id,
                                  ))
                                FilledButton.icon(
                                  onPressed: () =>
                                      _addMatchedUser(_matchedUser!),
                                  icon: const Icon(
                                    Icons.person_add_alt_1_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Add'),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (_notFoundPhone != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          'No Hisaab user found for $_notFoundPhone. You can share an invite link after creating the group.',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: context.hisaab.mutedText,
                                  ),
                        ),
                      ],
                      if (_selectedUsers.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var i = 0; i < _selectedUsers.length; i++)
                              InputChip(
                                avatar: Icon(
                                  Icons.verified_user_rounded,
                                  size: 16,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                label: Text(_selectedUsers[i].name),
                                onDeleted: () => setState(
                                  () => _selectedUsers.removeAt(i),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Create group'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
