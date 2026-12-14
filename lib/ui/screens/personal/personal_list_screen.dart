import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class PersonalListScreen extends ConsumerStatefulWidget {
  const PersonalListScreen({
    super.key,
    this.initialCategoryId,
  });

  final String? initialCategoryId;

  @override
  ConsumerState<PersonalListScreen> createState() => _PersonalListScreenState();
}

class _PersonalListScreenState extends ConsumerState<PersonalListScreen> {
  final _searchCtrl = TextEditingController();
  TransactionKind? _kindFilter;
  String? _categoryFilter;
  String? _startYmd;
  String? _endYmd;

  @override
  void initState() {
    super.initState();
    _categoryFilter = widget.initialCategoryId;
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(tabSyncProvider.notifier)
          .syncTab(AppTabSyncTarget.personal, skipIfTriggeredRecently: true);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _kindFilter != null ||
      _categoryFilter != null ||
      _startYmd != null ||
      _endYmd != null;

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final monthKey = ref.watch(selectedMonthProvider);
    final personalRepo = ref.watch(personalRepoProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final ext = context.hisaab;

    final useRange = _startYmd != null || _endYmd != null;
    final summary = personalRepo.getMonthSummary(monthKey);
    final txns = personalRepo.listTransactions(
      monthKey: useRange ? null : monthKey,
      search: _searchCtrl.text,
      kind: _kindFilter,
      categoryId: _categoryFilter,
      startYmd: _startYmd,
      endYmd: _endYmd,
    );

    // Group transactions by calendar day.
    final grouped = <String, List<PersonalTransaction>>{};
    for (final t in txns) {
      grouped.putIfAbsent(t.txnDate, () => []).add(t);
    }
    final days = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/personal/new'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add entry'),
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(tabSyncProvider.notifier).syncTab(AppTabSyncTarget.personal),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: 10,
                    children: [
                      MonthSwitcherBar(
                        monthKey: monthKey,
                        onShift: (d) =>
                            ref.read(selectedMonthProvider.notifier).shift(d),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => context.push('/personal/categories'),
                        icon: const Icon(Icons.category_outlined, size: 17),
                        label: const Text('Categories'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Pinned month totals
                  SoftCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    color: ext.softSurface,
                    child: Row(
                      children: [
                        Expanded(
                          child: _SummaryMiniStat(
                            label: 'Income',
                            value: Money.formatInr(summary.incomePaise),
                            color: ext.positiveColor,
                          ),
                        ),
                        Expanded(
                          child: _SummaryMiniStat(
                            label: 'Expense',
                            value: Money.formatInr(summary.expensePaise),
                            color: ext.negativeColor,
                          ),
                        ),
                        Expanded(
                          child: _SummaryMiniStat(
                            label: 'Net',
                            value: Money.formatInr(
                              summary.netPaise,
                              showSign: true,
                            ),
                            color: summary.netPaise >= 0
                                ? ext.positiveColor
                                : ext.negativeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Search notes or categories...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton.filledTonal(
                        tooltip: 'Filter entries',
                        onPressed: () => _openFilterSheet(context),
                        style: IconButton.styleFrom(
                          backgroundColor: _hasActiveFilters
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.secondary,
                          foregroundColor: _hasActiveFilters
                              ? Colors.white
                              : Theme.of(context).colorScheme.primary,
                          minimumSize: const Size(50, 50),
                        ),
                        icon: const Icon(Icons.tune_rounded),
                      ),
                    ],
                  ),
                  if (_hasActiveFilters) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (_kindFilter != null)
                          InputChip(
                            label: Text(_kindFilter!.label),
                            onDeleted: () =>
                                setState(() => _kindFilter = null),
                          ),
                        if (_categoryFilter != null)
                          InputChip(
                            label: Text(
                              categories[_categoryFilter]?.name ?? 'Category',
                            ),
                            onDeleted: () =>
                                setState(() => _categoryFilter = null),
                          ),
                        if (_startYmd != null || _endYmd != null)
                          InputChip(
                            label: Text(
                              '${_startYmd ?? 'Start'} → ${_endYmd ?? 'End'}',
                            ),
                            onDeleted: () => setState(() {
                              _startYmd = null;
                              _endYmd = null;
                            }),
                          ),
                        TextButton(
                          onPressed: () => setState(() {
                            _kindFilter = null;
                            _categoryFilter = null;
                            _startYmd = null;
                            _endYmd = null;
                          }),
                          child: const Text('Clear all'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          if (txns.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              sliver: SliverToBoxAdapter(
                child: EmptyStateCard(
                  icon: Icons.receipt_long_rounded,
                  title: 'No transactions found',
                  subtitle: _hasActiveFilters || _searchCtrl.text.isNotEmpty
                      ? 'Try clearing your search or filters.'
                      : 'Tap "+ Add entry" to record an expense or income.',
                  actionLabel: 'Add entry',
                  onAction: () => context.push('/personal/new'),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverList.builder(
                itemCount: days.length,
                itemBuilder: (context, idx) {
                  final day = days[idx];
                  final dayItems = grouped[day]!;
                  var dayNet = 0;
                  for (final item in dayItems) {
                    dayNet += item.kind == TransactionKind.income
                        ? item.amountPaise
                        : -item.amountPaise;
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                CalendarDate.formatFriendlyDay(day),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(color: ext.mutedText),
                              ),
                              Text(
                                Money.formatInr(dayNet, showSign: true),
                                style: tabularStyle(
                                  Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SoftCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0; i < dayItems.length; i++) ...[
                                if (i > 0) const Divider(height: 1),
                                _SwipeableTxnRow(
                                  txn: dayItems[i],
                                  category: categories[dayItems[i].categoryId],
                                  onTap: () =>
                                      context.push('/personal/${dayItems[i].id}'),
                                  onDelete: () => _deleteWithUndo(dayItems[i]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
        ),
      ),
    );
  }

  Future<void> _deleteWithUndo(PersonalTransaction txn) async {
    final repo = ref.read(personalRepoProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final errBg = context.hisaab.negativeColor;
    try {
      await repo.softDeleteTransaction(txn.id);
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      showUndoSnackBar(
        context,
        message: 'Deleted ${Money.formatInr(txn.amountPaise)} entry',
        onUndo: () async {
          try {
            await repo.restoreTransaction(txn.id);
            ref.read(dataRevisionProvider.notifier).bump();
          } catch (e) {
            showMessengerError(messenger, e, backgroundColor: errBg);
          }
        },
      );
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    final allCats = ref.read(personalRepoProvider).listCategories();
    var tempKind = _kindFilter;
    var tempCat = _categoryFilter;
    var tempStart = _startYmd;
    var tempEnd = _endYmd;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            return Container(
              decoration: BoxDecoration(
                color: ctx.hisaab.cardSurface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Filter entries',
                      style: Theme.of(ctx).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 16),
                    Text('Type', style: Theme.of(ctx).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All'),
                          selected: tempKind == null,
                          onSelected: (_) => setModal(() => tempKind = null),
                        ),
                        ChoiceChip(
                          label: const Text('Expenses'),
                          selected: tempKind == TransactionKind.expense,
                          onSelected: (_) => setModal(
                            () => tempKind = TransactionKind.expense,
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('Income'),
                          selected: tempKind == TransactionKind.income,
                          onSelected: (_) => setModal(
                            () => tempKind = TransactionKind.income,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String?>(
                      initialValue: tempCat,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All categories'),
                        ),
                        for (final c in allCats)
                          DropdownMenuItem<String?>(
                            value: c.id,
                            child: Text('${c.name} (${c.kind.label})'),
                          ),
                      ],
                      onChanged: (v) => setModal(() => tempCat = v),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final d = await pickCalendarDate(
                                ctx,
                                initialYmd: tempStart ?? CalendarDate.today(),
                              );
                              if (d != null) setModal(() => tempStart = d);
                            },
                            child: Text(tempStart ?? 'Start date'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final d = await pickCalendarDate(
                                ctx,
                                initialYmd: tempEnd ?? CalendarDate.today(),
                              );
                              if (d != null) setModal(() => tempEnd = d);
                            },
                            child: Text(tempEnd ?? 'End date'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              setState(() {
                                _kindFilter = null;
                                _categoryFilter = null;
                                _startYmd = null;
                                _endYmd = null;
                              });
                              Navigator.of(ctx).pop();
                            },
                            child: const Text('Reset'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            onPressed: () {
                              setState(() {
                                _kindFilter = tempKind;
                                _categoryFilter = tempCat;
                                _startYmd = tempStart;
                                _endYmd = tempEnd;
                              });
                              Navigator.of(ctx).pop();
                            },
                            child: const Text('Apply filters'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SummaryMiniStat extends StatelessWidget {
  const _SummaryMiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          value,
          overflow: TextOverflow.ellipsis,
          style: tabularStyle(
            Theme.of(context).textTheme.titleMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class _SwipeableTxnRow extends StatelessWidget {
  const _SwipeableTxnRow({
    required this.txn,
    required this.category,
    required this.onTap,
    required this.onDelete,
  });

  final PersonalTransaction txn;
  final Category? category;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final catColor = Color(category?.colorValue ?? 0xFF6741C8);
    final isIncome = txn.kind == TransactionKind.income;

    return Dismissible(
      key: ValueKey(txn.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: ext.negativeColor,
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      onDismissed: (_) => onDelete(),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: catColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            categoryIconData(category?.iconKey ?? 'category'),
            color: catColor,
            size: 20,
          ),
        ),
        title: Text(
          txn.note.isNotEmpty ? txn.note : (category?.name ?? 'Transaction'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: Text(
          category?.name ?? 'Other',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        trailing: Text(
          Money.formatInr(
            isIncome ? txn.amountPaise : -txn.amountPaise,
            showSign: true,
          ),
          style: tabularStyle(
            Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: isIncome ? ext.positiveColor : ext.negativeColor,
                ),
          ),
        ),
      ),
    );
  }
}
