import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/dates.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class SecuritySettingsScreen extends ConsumerStatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  ConsumerState<SecuritySettingsScreen> createState() =>
      _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState
    extends ConsumerState<SecuritySettingsScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (_newCtrl.text != _confirmCtrl.text) {
      showAppMessage(context, 'New passwords do not match.', isError: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(authRepoProvider).changePassword(
            currentPassword: _currentCtrl.text,
            newPassword: _newCtrl.text,
          );
      _currentCtrl.clear();
      _newCtrl.clear();
      _confirmCtrl.clear();
      if (mounted) showAppMessage(context, 'Password updated.');
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final user = ref.watch(currentUserProvider);
    final sessions = user == null
        ? const []
        : ref.watch(authRepoProvider).listSessions();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/settings');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Security'),
      ),
      body: Center(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            SoftCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.verified_user_outlined),
                title: const Text('Verified email'),
                subtitle: Text(user?.email ?? ''),
                trailing: const PillBadge(label: 'Verified'),
              ),
            ),
            const SizedBox(height: 16),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Change password',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _currentCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Current password',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _newCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'New password (min 10 characters)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Confirm new password',
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _saving ? null : _changePassword,
                    child: const Text('Update password'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Active sessions (${sessions.length})',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (sessions.length > 1)
                        TextButton(
                          onPressed: () async {
                            try {
                              await ref
                                  .read(authRepoProvider)
                                  .revokeOtherSessions();
                              ref.read(dataRevisionProvider.notifier).bump();
                              if (context.mounted) {
                                showAppMessage(
                                  context,
                                  'Logged out other sessions.',
                                );
                              }
                            } catch (e) {
                              if (context.mounted) showAppError(context, e);
                            }
                          },
                          child: const Text('Log out others'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final s in sessions)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.devices_rounded),
                      title: Text(s.deviceLabel),
                      subtitle: Text(
                        'Active ${CalendarDate.formatTimestamp(s.lastActiveAt)}',
                      ),
                      trailing: s.isCurrent
                          ? const PillBadge(label: 'Current')
                          : null,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
