import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class GroupExpenseDetailScreen extends ConsumerWidget {
  const GroupExpenseDetailScreen({
    super.key,
    required this.groupId,
    required this.expenseId,
  });

  final String groupId;
  final String expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataRevisionProvider);
    final groupRepo = ref.watch(groupRepoProvider);
    final categories = ref.watch(categoriesByIdProvider);

    late final GroupDetailData detail;
    late final Expense expense;
    try {
      detail = groupRepo.getGroupDetail(groupId);
      expense = groupRepo.getExpenseDetail(groupId, expenseId);
    } catch (e) {
      return Scaffold(
        appBar: AppBar(title: const Text('Expense')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: ErrorRetryCard(
            message: e.toString(),
            onRetry: () => context.go('/groups/$groupId'),
          ),
        ),
      );
    }

    final memberById = {for (final m in detail.members) m.id: m};
    final cat = categories[expense.categoryId];
    final isReadOnly = detail.group.isArchived || detail.group.isDeleted;
    final canEdit = !isReadOnly &&
        expense.createdById == detail.callerMember.id;
    final canDelete = !isReadOnly &&
        (detail.callerMember.role != MemberRole.member ||
            expense.createdById == detail.callerMember.id);

    final ext = context.hisaab;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/groups/$groupId');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Expense detail'),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: 'Edit expense',
              onPressed: () => context.push(
                '/groups/$groupId/expenses/${expense.id}/edit',
              ),
              icon: const Icon(Icons.edit_outlined),
            ),
          if (canDelete)
            IconButton(
              tooltip: 'Delete expense',
              onPressed: () async {
                final ok = await showConfirmDialog(
                  context,
                  title: 'Delete expense?',
                  message:
                      'Balances will recompute immediately after deleting "${expense.title}".',
                  confirmLabel: 'Delete',
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                final messenger = ScaffoldMessenger.maybeOf(context);
                final errBg = ext.negativeColor;
                try {
                  await groupRepo.softDeleteExpense(
                    groupId: groupId,
                    expenseId: expense.id,
                  );
                  ref.read(dataRevisionProvider.notifier).bump();
                  if (!context.mounted) return;
                  showUndoSnackBar(
                    context,
                    message: 'Deleted "${expense.title}"',
                    onUndo: () async {
                      try {
                        await groupRepo.restoreExpense(
                          groupId: groupId,
                          expenseId: expense.id,
                        );
                        ref.read(dataRevisionProvider.notifier).bump();
                      } catch (e) {
                        showMessengerError(messenger, e, backgroundColor: errBg);
                      }
                    },
                  );
                  context.go('/groups/$groupId');
                } catch (e) {
                  if (context.mounted) showAppError(context, e);
                }
              },
              icon: Icon(Icons.delete_outline_rounded, color: ext.negativeColor),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          HeroGradientCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${cat?.name ?? 'Expense'} · ${expense.splitType.label} split',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (expense.editCount > 0) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: ext.warningSurface,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.edit_rounded,
                                  size: 12,
                                  color: ext.warningColor,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Edited',
                                  style: TextStyle(
                                    color: ext.warningColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          'v${expense.version}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  expense.title,
                  style: Theme.of(context)
                      .textTheme
                      .headlineMedium
                      ?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 6),
                Text(
                  Money.formatInr(expense.totalPaise),
                  style: tabularStyle(
                    Theme.of(context)
                        .textTheme
                        .displayLarge
                        ?.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  CalendarDate.formatDisplay(expense.expenseDate),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (expense.note.isNotEmpty) ...[
            const SizedBox(height: 14),
            SoftCard(
              child: Row(
                children: [
                  Icon(Icons.notes_rounded, color: ext.mutedText, size: 19),
                  const SizedBox(width: 10),
                  Expanded(child: Text(expense.note)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text('Paid by', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          SoftCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < expense.payers.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    leading: MemberAvatar(
                      initials:
                          memberById[expense.payers[i].memberId]?.initials ??
                              '?',
                      size: 36,
                    ),
                    title: Text(
                      memberById[expense.payers[i].memberId]?.displayName ??
                          'Member',
                    ),
                    trailing: Text(
                      Money.formatInr(expense.payers[i].paidPaise),
                      style: tabularStyle(
                        Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: ext.positiveColor,
                            ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Split breakdown', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          SoftCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < expense.splits.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    leading: MemberAvatar(
                      initials:
                          memberById[expense.splits[i].memberId]?.initials ??
                              '?',
                      size: 36,
                    ),
                    title: Text(
                      memberById[expense.splits[i].memberId]?.displayName ??
                          'Member',
                    ),
                    subtitle: _splitSubtitle(expense.splits[i]),
                    trailing: Text(
                      Money.formatInr(expense.splits[i].owedPaise),
                      style: tabularStyle(
                        Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Added by ${memberById[expense.createdById]?.displayName ?? 'Member'} · ${CalendarDate.formatTimestamp(expense.createdAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (expense.editCount > 0 || expense.updatedById != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: ext.warningSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: ext.warningColor.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  PillBadge(
                    label: expense.editCount > 1
                        ? 'Edited ${expense.editCount}×'
                        : 'Edited',
                    icon: Icons.edit_rounded,
                    backgroundColor: Colors.white.withValues(alpha: 0.75),
                    textColor: ext.warningColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Last edited by ${expense.editHistory.isNotEmpty ? expense.editHistory.last.editedByName : (memberById[expense.updatedById]?.displayName ?? 'Member')} · ${CalendarDate.formatTimestamp(expense.editHistory.isNotEmpty ? expense.editHistory.last.editedAt : expense.updatedAt)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: ext.warningColor,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (expense.editCount > 0 || expense.editHistory.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Text(
                  'Edit history',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(width: 8),
                PillBadge(
                  label:
                      '${expense.editCount} ${expense.editCount == 1 ? 'edit' : 'edits'}',
                ),
              ],
            ),
            if (expense.editorEditCounts.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final ec in expense.editorEditCounts)
                    PillBadge(
                      label:
                          '${ec.name} · ${ec.count} ${ec.count == 1 ? 'time' : 'times'}',
                      backgroundColor: ext.softSurface,
                      textColor: ext.mutedText,
                      icon: Icons.edit_outlined,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            for (final entry in expense.editHistory.reversed) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          MemberAvatar(
                            initials:
                                memberById[entry.editedByMemberId]?.initials ??
                                    (entry.editedByName.isNotEmpty
                                        ? entry.editedByName[0].toUpperCase()
                                        : '?'),
                            size: 30,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Edited by ${entry.editedByName}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  CalendarDate.formatTimestamp(entry.editedAt),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          PillBadge(
                            label: 'v${entry.version}',
                            backgroundColor: ext.softSurface,
                            textColor: ext.mutedText,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (final ch in entry.changes)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 96,
                                child: Text(
                                  ch.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                    children: [
                                      TextSpan(
                                        text: ch.fromValue,
                                        style: TextStyle(
                                          color: ext.mutedText,
                                          decoration:
                                              TextDecoration.lineThrough,
                                        ),
                                      ),
                                      const TextSpan(text: '  →  '),
                                      TextSpan(
                                        text: ch.toValue,
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget? _splitSubtitle(ExpenseSplit split) {
    if (split.percentBp != null) {
      return Text('${(split.percentBp! / 100).toStringAsFixed(2)}%');
    }
    if (split.shares != null) {
      return Text('${split.shares} ${split.shares == 1 ? 'share' : 'shares'}');
    }
    return null;
  }
}
