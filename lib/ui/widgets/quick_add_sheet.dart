import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import 'common_widgets.dart';

Future<void> showQuickAddSheet(BuildContext context, WidgetRef ref) async {
  final groups = ref.read(groupRepoProvider).listGroups(status: GroupStatus.active);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _QuickAddSheetBody(activeGroups: groups.map((g) => g.group).toList()),
  );
}

class _QuickAddSheetBody extends StatefulWidget {
  const _QuickAddSheetBody({required this.activeGroups});

  final List<Group> activeGroups;

  @override
  State<_QuickAddSheetBody> createState() => _QuickAddSheetBodyState();
}

class _QuickAddSheetBodyState extends State<_QuickAddSheetBody> {
  bool _pickingGroup = false;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return Container(
      decoration: BoxDecoration(
        color: ext.cardSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: ext.borderColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                if (_pickingGroup)
                  IconButton(
                    onPressed: () => setState(() => _pickingGroup = false),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                Text(
                  _pickingGroup ? 'Choose a group' : 'Quick add',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (!_pickingGroup) ...[
              _QuickActionTile(
                icon: Icons.receipt_long_rounded,
                accentColor: Theme.of(context).colorScheme.primary,
                title: 'Add personal entry',
                subtitle: 'Log daily expense or income in 3 taps',
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/personal/new');
                },
              ),
              const SizedBox(height: 10),
              _QuickActionTile(
                icon: Icons.groups_rounded,
                accentColor: const Color(0xFF2FA37C),
                title: 'Add group expense',
                subtitle: widget.activeGroups.isEmpty
                    ? 'Create your first group to split expenses'
                    : 'Split equally, exact, by % or shares',
                onTap: () {
                  if (widget.activeGroups.isEmpty) {
                    Navigator.of(context).pop();
                    context.push('/groups/new');
                  } else if (widget.activeGroups.length == 1) {
                    final gid = widget.activeGroups.first.id;
                    Navigator.of(context).pop();
                    context.push('/groups/$gid/expenses/new');
                  } else {
                    setState(() => _pickingGroup = true);
                  }
                },
              ),
            ] else ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.activeGroups.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final g = widget.activeGroups[idx];
                    return SoftCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        context.push('/groups/${g.id}/expenses/new');
                      },
                      child: Row(
                        children: [
                          Text(g.emoji, style: const TextStyle(fontSize: 26)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g.name,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  g.type.label,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(icon, color: accentColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Icon(
            Icons.arrow_forward_ios_rounded,
            size: 16,
            color: context.hisaab.mutedText,
          ),
        ],
      ),
    );
  }
}
