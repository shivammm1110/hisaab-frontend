import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/models.dart';
import '../../../domain/phone.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class DirectSplitCreateScreen extends ConsumerStatefulWidget {
  const DirectSplitCreateScreen({super.key});

  @override
  ConsumerState<DirectSplitCreateScreen> createState() =>
      _DirectSplitCreateScreenState();
}

class _DirectSplitCreateScreenState
    extends ConsumerState<DirectSplitCreateScreen> {
  final _phoneCtrl = TextEditingController();
  final _guestNameCtrl = TextEditingController();
  PhoneLookupResult? _lookup;
  String? _searchedPhone;
  bool _searching = false;
  bool _creating = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _guestNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchByPhone() async {
    final raw = _phoneCtrl.text.trim();
    if (raw.isEmpty) return;
    setState(() {
      _searching = true;
      _lookup = null;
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
        _lookup = lookup;
        _searchedPhone = normalized;
      });
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _openDirectSplit({
    String? userId,
    GuestMemberInput? guestMember,
    required bool addExpenseImmediately,
  }) async {
    if (_creating) return;
    if (userId == null &&
        (guestMember == null || guestMember.name.trim().isEmpty)) {
      showAppMessage(context, 'Enter a name for this guest contact.', isError: true);
      return;
    }
    setState(() => _creating = true);
    try {
      final group = await ref.read(groupRepoProvider).createGroup(
            kind: GroupKind.direct,
            name: '',
            type: GroupType.friends,
            emoji: '💬',
            memberUserIds: userId != null ? [userId] : const [],
            guestMembers: guestMember != null ? [guestMember] : const [],
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      context.go('/groups/${group.id}');
      if (addExpenseImmediately) {
        context.push('/groups/${group.id}/expenses/new');
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  List<FoundUserSummary> _collectKnownFriends(String? currentUserId) {
    final items = ref.read(groupRepoProvider).listGroups();
    final seen = <String, FoundUserSummary>{};
    for (final item in items) {
      for (final m in item.members) {
        final uid = m.userId;
        if (uid == null || uid == currentUserId || !m.isActive) continue;
        seen.putIfAbsent(
          uid,
          () => FoundUserSummary(id: uid, name: m.displayName),
        );
      }
    }
    return seen.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProvider);
    final knownFriends = _collectKnownFriends(currentUser?.id);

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
        title: const Text('New 1-to-1 split'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Find friend by phone number',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Enter a 10-digit mobile number to split with a registered user or add someone as a guest.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _phoneCtrl,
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
                            onPressed: _searching ? null : _searchByPhone,
                            icon: _searching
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
                      if (_lookup?.user != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.secondary,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  MemberAvatar(
                                    initials: (_lookup!.savedContactName ??
                                                _lookup!.user!.name)
                                            .isNotEmpty
                                        ? (_lookup!.savedContactName ??
                                                _lookup!.user!.name)[0]
                                            .toUpperCase()
                                        : 'U',
                                    size: 42,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _lookup!.savedContactName ??
                                              _lookup!.user!.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        Text(
                                          _lookup!.user!.isSelf
                                              ? 'Your own account'
                                              : _lookup!.savedContactName != null
                                                  ? 'Registered user (${_lookup!.user!.name})'
                                                  : 'Registered Hisaab user',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (!_lookup!.user!.isSelf) ...[
                                const SizedBox(height: 14),
                                FilledButton.icon(
                                  onPressed: _creating
                                      ? null
                                      : () => _openDirectSplit(
                                            userId: _lookup!.user!.id,
                                            addExpenseImmediately: true,
                                          ),
                                  icon: _creating
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('Start & add expense'),
                                ),
                                const SizedBox(height: 8),
                                OutlinedButton(
                                  onPressed: _creating
                                      ? null
                                      : () => _openDirectSplit(
                                            userId: _lookup!.user!.id,
                                            addExpenseImmediately: false,
                                          ),
                                  child: const Text('Open 1-to-1 split'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ] else if (_searchedPhone != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: context.hisaab.softSurface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: context.hisaab.borderColor,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  PillBadge(
                                    label: _lookup?.guest != null
                                        ? 'Existing guest · $_searchedPhone'
                                        : 'Guest · $_searchedPhone',
                                    backgroundColor:
                                        context.hisaab.warningSurface,
                                    textColor: context.hisaab.warningColor,
                                    icon: Icons.person_outline_rounded,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Not on Hisaab yet. Enter a name to track expenses as a guest — records link automatically if they sign up with $_searchedPhone.',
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
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: _creating
                                    ? null
                                    : () => _openDirectSplit(
                                          guestMember: GuestMemberInput(
                                            name: _guestNameCtrl.text.trim(),
                                            phone: _searchedPhone!,
                                          ),
                                          addExpenseImmediately: true,
                                        ),
                                icon: _creating
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Add guest & add expense'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: _creating
                                    ? null
                                    : () => _openDirectSplit(
                                          guestMember: GuestMemberInput(
                                            name: _guestNameCtrl.text.trim(),
                                            phone: _searchedPhone!,
                                          ),
                                          addExpenseImmediately: false,
                                        ),
                                child: const Text('Open 1-to-1 split as guest'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (knownFriends.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      'Friends from your shared splits',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  SoftCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < knownFriends.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          ListTile(
                            onTap: _creating
                                ? null
                                : () => _openDirectSplit(
                                      userId: knownFriends[i].id,
                                      addExpenseImmediately: false,
                                    ),
                            leading: MemberAvatar(
                              initials: _initialsForName(knownFriends[i].name),
                              size: 38,
                            ),
                            title: Text(
                              knownFriends[i].name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            subtitle: Text(
                              'Tap to open or start 1-to-1 split',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _initialsForName(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}
