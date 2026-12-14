import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class DataSettingsScreen extends ConsumerWidget {
  const DataSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportRepo = ref.watch(reportRepoProvider);
    final ext = context.hisaab;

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
        title: const Text('Data & Privacy'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Export your data',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Download or copy a complete snapshot of your personal transactions and groups.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () {
                        try {
                          final json = reportRepo.exportFullAccountJson();
                          _showExportDialog(
                            context,
                            'Account JSON Export',
                            json,
                          );
                        } catch (e) {
                          showAppError(context, e);
                        }
                      },
                      icon: const Icon(Icons.data_object_rounded, size: 18),
                      label: const Text('Export JSON'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        try {
                          final csv = reportRepo.exportPersonalCsv();
                          _showExportDialog(
                            context,
                            'Personal Transactions CSV',
                            csv,
                          );
                        } catch (e) {
                          showAppError(context, e);
                        }
                      },
                      icon: const Icon(Icons.table_chart_outlined, size: 18),
                      label: const Text('Export CSV'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SoftCard(
            borderColor: ext.negativeColor.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Delete account',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(color: ext.negativeColor),
                ),
                const SizedBox(height: 6),
                Text(
                  'Erases your personal transactions and notifications. Shared group ledger entries remain under "Deleted user" so other members’ balances stay accurate.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: ext.negativeColor,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _startDeleteFlow(context, ref),
                  icon: const Icon(Icons.delete_forever_rounded, size: 18),
                  label: const Text('Delete my account'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showExportDialog(BuildContext context, String title, String content) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(title),
        content: SizedBox(
          width: 520,
          height: 360,
          child: SingleChildScrollView(
            child: SelectableText(
              content,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: content));
              Navigator.of(ctx).pop();
              showAppMessage(context, 'Copied to clipboard!');
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Copy'),
          ),
        ],
      ),
    );
  }

  Future<void> _startDeleteFlow(BuildContext context, WidgetRef ref) async {
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final canDelete = passCtrl.text.isNotEmpty &&
              confirmCtrl.text.trim() == 'DELETE';
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: const Text('Confirm account deletion'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Re-enter your password and type DELETE to erase your personal data.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  onChanged: (_) => setModal(() {}),
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: confirmCtrl,
                  onChanged: (_) => setModal(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Type DELETE',
                    hintText: 'DELETE',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.hisaab.negativeColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: canDelete ? () => Navigator.of(ctx).pop(true) : null,
                child: const Text('Erase account'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref
            .read(authRepoProvider)
            .deleteAccount(password: passCtrl.text);
        ref.read(dataRevisionProvider.notifier).bump();
        if (context.mounted) {
          showAppMessage(context, 'Account deleted.');
          context.go('/login');
        }
      } catch (e) {
        if (context.mounted) showAppError(context, e);
      }
    }
    passCtrl.dispose();
    confirmCtrl.dispose();
  }
}
