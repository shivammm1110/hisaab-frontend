import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../state/providers.dart';
import 'common_widgets.dart';

Future<void> showServerConfigDialog(BuildContext context, WidgetRef ref) async {
  final client = ref.read(apiClientProvider);
  if (client == null) {
    showAppMessage(context, 'Running in offline local test mode.');
    return;
  }

  final ctrl = TextEditingController(text: client.baseUrl);
  String? statusMsg;
  bool? healthy;
  var testing = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModal) {
        final ext = ctx.hisaab;
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('Backend Server URL'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Real USB phone: http://localhost:3000 (with adb reverse)\n'
                  'Emulator: http://10.0.2.2:3000\n'
                  'Wi-Fi phone: http://<your-pc-ip>:3000',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    hintText: 'http://localhost:3000',
                    prefixIcon: Icon(Icons.link_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('USB / Localhost'),
                      onPressed: () {
                        ctrl.text = 'http://localhost:3000';
                        setModal(() => statusMsg = null);
                      },
                    ),
                    ActionChip(
                      label: const Text('Emulator (10.0.2.2)'),
                      onPressed: () {
                        ctrl.text = 'http://10.0.2.2:3000';
                        setModal(() => statusMsg = null);
                      },
                    ),
                    ActionChip(
                      label: const Text('Auto'),
                      onPressed: () async {
                        try {
                          await client.setBaseUrl(null);
                          ctrl.text = client.baseUrl;
                          setModal(
                            () => statusMsg = 'Reset to automatic detection.',
                          );
                        } catch (e) {
                          setModal(() {
                            healthy = false;
                            statusMsg = formatAppError(e);
                          });
                        }
                      },
                    ),
                  ],
                ),
                if (statusMsg != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (healthy == true)
                          ? ext.positiveSurface
                          : ext.negativeSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      statusMsg!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: (healthy == true)
                            ? ext.positiveColor
                            : ext.negativeColor,
                      ),
                    ),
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
            OutlinedButton(
              onPressed: testing
                  ? null
                  : () async {
                      setModal(() {
                        testing = true;
                        statusMsg = null;
                      });
                      try {
                        final ok = await client.checkHealthAt(ctrl.text);
                        setModal(() {
                          healthy = ok;
                          statusMsg = ok
                              ? 'Connected to Hisaab backend + MongoDB Atlas!'
                              : 'Could not reach ${ctrl.text.trim()}. Check server URL / Wi-Fi / adb reverse.';
                        });
                      } catch (e) {
                        setModal(() {
                          healthy = false;
                          statusMsg = e.toString();
                        });
                      } finally {
                        setModal(() => testing = false);
                      }
                    },
              child: testing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Test'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await client.setBaseUrl(ctrl.text);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (context.mounted) {
                    showAppMessage(
                      context,
                      'Server URL set to ${client.baseUrl}',
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) showAppError(ctx, e);
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
  ctrl.dispose();
}
