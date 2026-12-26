import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/balance_calculator.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

class GroupExpensesScreen extends ConsumerStatefulWidget {
  const GroupExpensesScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupExpensesScreen> createState() =>
      _GroupExpensesScreenState();
}

class _GroupExpensesScreenState extends ConsumerState<GroupExpensesScreen> {
  static const int _pageSize = 40;

  final _searchCtrl = TextEditingController();
  final _debouncer = SearchDebouncer();
  String _searchQuery = '';
  String? _memberFilter;
  String? _categoryFilter;
  int _visibleLimit = _pageSize;

  @override
  void dispose() {
    _debouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _resetPagination() => _visibleLimit = _pageSize;

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesByIdProvider);
    final ext = context.hisaab;

    return GroupHeaderScaffold(
      groupId: widget.groupId,
      activeTab: GroupSectionTab.expenses,
      onReachEnd: () {
        final detail = ref.read(groupRepoProvider).getGroupDetail(widget.groupId);
        if (_visibleLimit < detail.expenses.length) {
          setState(() => _visibleLimit += _pageSize);
        }
      },
      floatingActionButton: Builder(
        builder: (ctx) {
          final detail = ref.read(groupRepoProvider).getGroupDetail(widget.groupId);
          if (detail.group.isArchived || detail.group.isDeleted) {
            return const SizedBox.shrink();
          }
          return FloatingActionButton.extended(
            onPressed: () =>
                context.push('/groups/${widget.groupId}/expenses/new'),
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add expense'),
          );
        },
      ),
      sliverBuilder: (context, detail) {
        final memberById = {for (final m in detail.members) m.id: m};
        final q = _searchQuery.trim().toLowerCase();

        final filtered = detail.expenses.where((e) {
          if (q.isNotEmpty && !e.title.toLowerCase().contains(q)) {
            return false;
          }
          if (_categoryFilter != null && e.categoryId != _categoryFilter) {
            return false;
          }
          if (_memberFilter != null) {
            final involved = e.payers.any((p) => p.memberId == _memberFilter) ||
                e.splits.any((s) => s.memberId == _memberFilter);
            if (!involved) return false;
          }
          return true;
        }).toList();

        final visibleCount =
            filtered.length < _visibleLimit ? filtered.length : _visibleLimit;
        final visibleExpenses = filtered.take(visibleCount).toList();
        final remainingCount = filtered.length - visibleExpenses.length;

        final grouped = <String, List<Expense>>{};
        for (final e in visibleExpenses) {
          grouped.putIfAbsent(e.expenseDate, () => []).add(e);
        }
        final days = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

        final flatRows = <({
          String? dayHeader,
          Expense? expense,
          bool isFirst,
          bool isLast,
        })>[];
        for (final day in days) {
          flatRows.add((dayHeader: day, expense: null, isFirst: false, isLast: false));
          final dayItems = grouped[day]!;
          for (var i = 0; i < dayItems.length; i++) {
            flatRows.add((
              dayHeader: null,
              expense: dayItems[i],
              isFirst: i == 0,
              isLast: i == dayItems.length - 1,
            ));
          }
        }

        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (value) => _debouncer.run(() {
                            if (mounted) {
                              setState(() {
                                _searchQuery = value;
                                _resetPagination();
                              });
                            }
                          }),
                          decoration: InputDecoration(
                            hintText: detail.group.isDirect
                                ? 'Search 1-to-1 expenses...'
                                : 'Search group expenses...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon:
                                ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _searchCtrl,
                              builder: (_, val, _) => val.text.isNotEmpty
                                  ? IconButton(
                                      onPressed: () {
                                        _debouncer.cancel();
                                        _searchCtrl.clear();
                                        setState(() {
                                          _searchQuery = '';
                                          _resetPagination();
                                        });
                                      },
                                      icon: const Icon(Icons.close_rounded),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Filter expenses',
                        style: IconButton.styleFrom(
                          backgroundColor:
                              (_memberFilter != null || _categoryFilter != null)
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.secondary,
                          foregroundColor:
                              (_memberFilter != null || _categoryFilter != null)
                                  ? Colors.white
                                  : Theme.of(context).colorScheme.primary,
                          minimumSize: const Size(50, 50),
                        ),
                        onPressed: () =>
                            _openFilterSheet(context, detail.members),
                        icon: const Icon(Icons.tune_rounded),
                      ),
                    ],
                  ),
                  if (_memberFilter != null || _categoryFilter != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (_memberFilter != null)
                          InputChip(
                            label: Text(
                              memberById[_memberFilter]?.displayName ?? 'Member',
                            ),
                            onDeleted: () => setState(() {
                              _memberFilter = null;
                              _resetPagination();
                            }),
                          ),
                        if (_categoryFilter != null)
                          InputChip(
                            label: Text(
                              categories[_categoryFilter]?.name ?? 'Category',
                            ),
                            onDeleted: () => setState(() {
                              _categoryFilter = null;
                              _resetPagination();
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          if (filtered.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverToBoxAdapter(
                child: EmptyStateCard(
                  icon: Icons.receipt_long_rounded,
                  title: detail.group.isDirect
                      ? 'No 1-to-1 expenses yet'
                      : 'No group expenses yet',
                  subtitle: detail.group.isDeleted
                      ? 'Deleted by ${detail.group.deletedByName ?? 'owner'} · read-only.'
                      : detail.group.isArchived
                          ? 'This split is archived.'
                          : detail.group.isDirect
                              ? 'Add an expense to split it with ${detail.displayTitle}.'
                              : 'Add an expense to split it among members.',
                  actionLabel: (detail.group.isArchived || detail.group.isDeleted)
                      ? null
                      : 'Add expense',
                  onAction: (detail.group.isArchived || detail.group.isDeleted)
                      ? null
                      : () =>
                          context.push('/groups/${widget.groupId}/expenses/new'),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                remainingCount > 0 ? 12 : 100,
              ),
              sliver: SliverList.builder(
                itemCount: flatRows.length,
                itemBuilder: (context, index) {
                  final row = flatRows[index];
                  if (row.dayHeader != null) {
                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                        4,
                        index == 0 ? 6 : 16,
                        4,
                        6,
                      ),
                      child: Text(
                        CalendarDate.formatFriendlyDay(row.dayHeader!),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: ext.mutedText),
                      ),
                    );
                  }
                  final expense = row.expense!;
                  return GroupedCardItemSlot(
                    key: ValueKey(expense.id),
                    isFirst: row.isFirst,
                    isLast: row.isLast,
                    child: _GroupExpenseRow(
                      expense: expense,
                      callerMemberId: detail.callerMember.id,
                      membersById: memberById,
                      category: categories[expense.categoryId],
                      onTap: () => context.push(
                        '/groups/${widget.groupId}/expenses/${expense.id}',
                      ),
                    ),
                  );
                },
              ),
            ),
          if (remainingCount > 0)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverToBoxAdapter(
                child: LoadMoreListFooter(
                  remainingCount: remainingCount,
                  onLoadMore: () => setState(() => _visibleLimit += _pageSize),
                ),
              ),
            ),
        ];
      },
    );
  }

  Future<void> _openFilterSheet(
    BuildContext context,
    List<GroupMember> members,
  ) async {
    final cats = ref
        .read(personalRepoProvider)
        .listCategories(kind: TransactionKind.expense);
    var mFilter = _memberFilter;
    var cFilter = _categoryFilter;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Container(
          decoration: BoxDecoration(
            color: context.hisaab.cardSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Filter expenses',
                style: Theme.of(ctx).textTheme.headlineMedium,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                initialValue: mFilter,
                decoration: const InputDecoration(labelText: 'Member involved'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Anyone'),
                  ),
                  for (final m in members)
                    DropdownMenuItem<String?>(
                      value: m.id,
                      child: Text(m.displayName),
                    ),
                ],
                onChanged: (v) => setModal(() => mFilter = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: cFilter,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('All categories'),
                  ),
                  for (final c in cats)
                    DropdownMenuItem<String?>(
                      value: c.id,
                      child: Text(c.name),
                    ),
                ],
                onChanged: (v) => setModal(() => cFilter = v),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _memberFilter = null;
                          _categoryFilter = null;
                        });
                        Navigator.of(ctx).pop();
                      },
                      child: const Text('Clear'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () {
                        setState(() {
                          _memberFilter = mFilter;
                          _categoryFilter = cFilter;
                        });
                        Navigator.of(ctx).pop();
                      },
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupExpenseRow extends StatelessWidget {
  const _GroupExpenseRow({
    required this.expense,
    required this.callerMemberId,
    required this.membersById,
    required this.category,
    required this.onTap,
  });

  final Expense expense;
  final String callerMemberId;
  final Map<String, GroupMember> membersById;
  final Category? category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final catColor = Color(category?.colorValue ?? 0xFF6741C8);
    final impact = BalanceCalculator.impactForMember(expense, callerMemberId);

    final payerSummary = expense.payers.length == 1
        ? 'Paid by ${membersById[expense.payers.first.memberId]?.displayName ?? 'Member'}'
        : 'Paid by ${expense.payers.length} people';

    final String impactLabel;
    final Color impactColor;
    switch (impact.kind) {
      case ExpenseImpactKind.lent:
        impactLabel = 'you lent ${Money.formatInr(impact.netPaise)}';
        impactColor = ext.positiveColor;
      case ExpenseImpactKind.borrowed:
        impactLabel = 'you borrowed ${Money.formatInr(impact.netPaise)}';
        impactColor = ext.negativeColor;
      case ExpenseImpactKind.settled:
        impactLabel = 'settled';
        impactColor = ext.mutedText;
      case ExpenseImpactKind.notInvolved:
        impactLabel = 'not involved';
        impactColor = ext.mutedText;
    }

    final String? lastEditorName = expense.editHistory.isNotEmpty
        ? expense.editHistory.last.editedByName
        : (expense.updatedById != null
            ? (membersById[expense.updatedById]?.displayName ?? 'Member')
            : null);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: catColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                categoryIconData(category?.iconKey ?? 'category'),
                color: catColor,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          expense.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        Money.formatInr(expense.totalPaise),
                        style: tabularStyle(
                          Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '$payerSummary · ${expense.splitType.label}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          impactLabel,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: impactColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (expense.editCount > 0) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        PillBadge(
                          label: expense.editCount > 1
                              ? 'Edited ${expense.editCount}×'
                              : 'Edited',
                          icon: Icons.edit_rounded,
                          backgroundColor: ext.warningSurface,
                          textColor: ext.warningColor,
                        ),
                        if (lastEditorName != null)
                          Text(
                            'Last edited by $lastEditorName',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: ext.warningColor,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
