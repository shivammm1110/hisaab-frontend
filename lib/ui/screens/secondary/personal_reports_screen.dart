import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/dates.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/common_widgets.dart';

class PersonalReportsScreen extends ConsumerStatefulWidget {
  const PersonalReportsScreen({super.key});

  @override
  ConsumerState<PersonalReportsScreen> createState() =>
      _PersonalReportsScreenState();
}

class _PersonalReportsScreenState extends ConsumerState<PersonalReportsScreen> {
  String _preset = 'this_month';
  late String _customStart;
  late String _customEnd;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _customStart = CalendarDate.fromDateTime(DateTime(now.year, now.month, 1));
    _customEnd = CalendarDate.today();
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(tabSyncProvider.notifier)
          .syncTab(AppTabSyncTarget.reports, skipIfTriggeredRecently: true);
    });
  }

  ({String start, String end}) _resolveRange() {
    final now = DateTime.now();
    final today = CalendarDate.today();
    switch (_preset) {
      case 'last_month':
        final first = DateTime(now.year, now.month - 1, 1);
        final last = DateTime(now.year, now.month, 0);
        return (
          start: CalendarDate.fromDateTime(first),
          end: CalendarDate.fromDateTime(last),
        );
      case '3m':
        return (
          start: CalendarDate.fromDateTime(
            DateTime(now.year, now.month - 2, 1),
          ),
          end: today,
        );
      case '6m':
        return (
          start: CalendarDate.fromDateTime(
            DateTime(now.year, now.month - 5, 1),
          ),
          end: today,
        );
      case 'year':
        return (
          start: CalendarDate.fromDateTime(DateTime(now.year, 1, 1)),
          end: today,
        );
      case 'custom':
        return (start: _customStart, end: _customEnd);
      default:
        return (
          start: CalendarDate.fromDateTime(DateTime(now.year, now.month, 1)),
          end: today,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final range = _resolveRange();
    final reportRepo = ref.watch(reportRepoProvider);
    final report = reportRepo.getPersonalReport(
      startYmd: range.start,
      endYmd: range.end,
    );
    final topFive = report.categorySlices.take(5).toList();
    final ext = context.hisaab;

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(tabSyncProvider.notifier).syncTab(AppTabSyncTarget.reports),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Personal analytics',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                Text(
                  '${CalendarDate.formatDisplay(range.start)} – ${CalendarDate.formatDisplay(range.end)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            OutlinedButton.icon(
              onPressed: () {
                try {
                  final csv = reportRepo.exportPersonalCsv(
                    startYmd: range.start,
                    endYmd: range.end,
                  );
                  _showCsvModal(context, csv);
                } catch (e) {
                  showAppError(context, e);
                }
              },
              icon: const Icon(Icons.download_rounded, size: 17),
              label: const Text('Export CSV'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in const [
                ('this_month', 'This month'),
                ('last_month', 'Last month'),
                ('3m', '3 months'),
                ('6m', '6 months'),
                ('year', 'This year'),
                ('custom', 'Custom'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.$2),
                    selected: _preset == entry.$1,
                    onSelected: (_) => setState(() => _preset = entry.$1),
                  ),
                ),
            ],
          ),
        ),
        if (_preset == 'custom') ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final d = await pickCalendarDate(
                      context,
                      initialYmd: _customStart,
                    );
                    if (d != null) setState(() => _customStart = d);
                  },
                  child: Text('From: ${CalendarDate.formatDisplay(_customStart)}'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final d = await pickCalendarDate(
                      context,
                      initialYmd: _customEnd,
                    );
                    if (d != null) setState(() => _customEnd = d);
                  },
                  child: Text('To: ${CalendarDate.formatDisplay(_customEnd)}'),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: SoftCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Income', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(
                      Money.formatInr(report.totalIncomePaise),
                      style: tabularStyle(
                        Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: ext.positiveColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SoftCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Expense', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(
                      Money.formatInr(report.totalExpensePaise),
                      style: tabularStyle(
                        Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: ext.negativeColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SoftCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Net', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(
                      Money.formatInr(report.netPaise, showSign: true),
                      style: tabularStyle(
                        Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: report.netPaise >= 0
                                  ? ext.positiveColor
                                  : ext.negativeColor,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        CategoryDonutCard(
          title: 'Category Breakdown',
          slices: report.categorySlices,
          onTapCategory: (catId) =>
              context.go('/personal?categoryId=$catId'),
        ),
        const SizedBox(height: 14),
        SixMonthTrendCard(months: report.monthlyTrend),
        const SizedBox(height: 14),
        DailySpendingLineCard(
          title: 'Daily Spending',
          series: report.dailySeries,
        ),
        if (topFive.isNotEmpty) ...[
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Top 5 Categories',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                for (final slice in topFive)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () => context.go(
                        '/personal?categoryId=${slice.category.id}',
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                slice.category.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                Money.formatInr(slice.amountPaise),
                                style: tabularStyle(
                                  Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: (slice.percentage / 100).clamp(0.0, 1.0),
                              minHeight: 7,
                              backgroundColor: ext.softSurface,
                              color: Color(slice.category.colorValue),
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
      ],
      ),
    );
  }

  void _showCsvModal(BuildContext context, String csv) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Personal Transactions CSV'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: SelectableText(
              csv,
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
              Clipboard.setData(ClipboardData(text: csv));
              Navigator.of(ctx).pop();
              showAppMessage(context, 'CSV copied to clipboard!');
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Copy CSV'),
          ),
        ],
      ),
    );
  }
}
