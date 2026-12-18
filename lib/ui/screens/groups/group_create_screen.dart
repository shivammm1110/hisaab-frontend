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
  final _guestNameCtrl = TextEditingController();

  GroupType _type = GroupType.trip;
  String _emoji = GroupType.trip.defaultEmoji;
  String? _startsOn;
  String? _endsOn;
  final List<FoundUserSummary> _selectedUsers = [];
  final List<GuestMemberInput> _selectedGuests = [];
  PhoneLookupResult? _lookupResult;
  String? _searchedPhone;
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
    _guestNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchByPhone() async {
    final raw = _phoneSearchCtrl.text.trim();
    if (raw.isEmpty) return;
    setState(() {
      _searchingPhone = true;
      _lookupResult = null;
      _searchedPhone = null;
    });
    try {
      final normalized = PhoneUtils.normalize(raw);
      final lookup =
          await ref.read(groupRepoProvider).lookupPhoneParticipant(normalized);
      if (!mounted) return;
      _guestNameCtrl.text =
          lookup.savedContactName ?? lookup.guest?.defaultName ?? '';
      setState(() {
        _lookupResult = lookup;
        _searchedPhone = normalized;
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
      _lookupResult = null;
      _searchedPhone = null;
      _phoneSearchCtrl.clear();
      _guestNameCtrl.clear();
    });
  }

  void _addSelectedGuest(String phone) {
    final name = _guestNameCtrl.text.trim();
    if (name.isEmpty) {
      showAppMessage(context, 'Enter a name for the guest member.', isError: true);
      return;
    }
    if (_selectedGuests.any((g) => g.phone == phone)) {
      showAppMessage(context, 'Guest with this phone is already added.');
      return;
    }
    setState(() {
      _selectedGuests.add(GuestMemberInput(name: name, phone: phone));
      _lookupResult = null;
      _searchedPhone = null;
      _phoneSearchCtrl.clear();
      _guestNameCtrl.clear();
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
            guestMembers: _selectedGuests,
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
                        'Add registered friends or non-registered guest members by mobile number.',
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
                      if (_lookupResult?.user != null) ...[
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
                                initials: (_lookupResult!.savedContactName ??
                                            _lookupResult!.user!.name)
                                        .isNotEmpty
                                    ? (_lookupResult!.savedContactName ??
                                            _lookupResult!.user!.name)[0]
                                        .toUpperCase()
                                    : 'U',
                                size: 38,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _lookupResult!.savedContactName ??
                                          _lookupResult!.user!.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      _lookupResult!.user!.isSelf
                                          ? 'Your account (automatically added as Owner)'
                                          : _selectedUsers.any(
                                                (u) =>
                                                    u.id ==
                                                    _lookupResult!.user!.id,
                                              )
                                              ? 'Already selected for this group'
                                              : _lookupResult!.savedContactName !=
                                                      null
                                                  ? 'Registered (${_lookupResult!.user!.name})'
                                                  : 'Registered user found',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (!_lookupResult!.user!.isSelf &&
                                  !_selectedUsers.any(
                                    (u) => u.id == _lookupResult!.user!.id,
                                  ))
                                FilledButton.icon(
                                  onPressed: () =>
                                      _addMatchedUser(_lookupResult!.user!),
                                  icon: const Icon(
                                    Icons.person_add_alt_1_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Add'),
                                ),
                            ],
                          ),
                        ),
                      ] else if (_searchedPhone != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.hisaab.softSurface,
                            borderRadius: BorderRadius.circular(16),
                            border:
                                Border.all(color: context.hisaab.borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  PillBadge(
                                    label: _lookupResult?.guest != null
                                        ? 'Existing guest · $_searchedPhone'
                                        : 'Guest member · $_searchedPhone',
                                    backgroundColor:
                                        context.hisaab.warningSurface,
                                    textColor: context.hisaab.warningColor,
                                    icon: Icons.person_outline_rounded,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Not on Hisaab yet. Add as a guest — balances will auto-link if they register with this mobile number.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _guestNameCtrl,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'Person’s name (custom contact name)',
                                  hintText: 'e.g. Rahul Office',
                                ),
                              ),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed: () =>
                                    _addSelectedGuest(_searchedPhone!),
                                icon: const Icon(
                                  Icons.person_add_outlined,
                                  size: 18,
                                ),
                                label: const Text('Add as guest member'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_selectedUsers.isNotEmpty ||
                          _selectedGuests.isNotEmpty) ...[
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
                                label: Text(
                                  _selectedUsers[i].savedContactName ??
                                      _selectedUsers[i].name,
                                ),
                                onDeleted: () => setState(
                                  () => _selectedUsers.removeAt(i),
                                ),
                              ),
                            for (var i = 0; i < _selectedGuests.length; i++)
                              InputChip(
                                avatar: Icon(
                                  Icons.person_outline_rounded,
                                  size: 16,
                                  color: context.hisaab.warningColor,
                                ),
                                label: Text(
                                  '${_selectedGuests[i].name} (Guest)',
                                ),
                                onDeleted: () => setState(
                                  () => _selectedGuests.removeAt(i),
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
