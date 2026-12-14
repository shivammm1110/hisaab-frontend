import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../domain/dates.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

class GroupReportsScreen extends ConsumerStatefulWidget {
  const GroupReportsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupReportsScreen> createState() => _GroupReportsScreenState();
}

class _GroupReportsScreenState extends ConsumerState<GroupReportsScreen> {
  String _preset = 'all';
  late String _customStart;
  late String _customEnd;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _customStart = CalendarDate.fromDateTime(
      DateTime(now.year, now.month, 1),
    );
    _customEnd = CalendarDate.today();
  }

  ({String start, String end}) _resolveRange() {
    final now = DateTime.now();
    final today = CalendarDate.today();
    return switch (_preset) {
      'month' => (
          start: CalendarDate.fromDateTime(DateTime(now.year, now.month, 1)),
          end: today,
        ),
      '30d' => (
          start: CalendarDate.fromDateTime(
            now.subtract(const Duration(days: 30)),
          ),
          end: today,
        ),
      'custom' => (start: _customStart, end: _customEnd),
      _ => (start: '2020-01-01', end: '2035-12-31'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final range = _resolveRange();
    final reportRepo = ref.watch(reportRepoProvider);
    final report = reportRepo.getGroupReport(
      groupId: widget.groupId,
      startYmd: range.start,
      endYmd: range.end,
    );

    return GroupHeaderScaffold(
      groupId: widget.groupId,
      activeTab: GroupSectionTab.reports,
      builder: (context, detail) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All time'),
                      selected: _preset == 'all',
                      onSelected: (_) => setState(() => _preset = 'all'),
                    ),
                    ChoiceChip(
                      label: const Text('This month'),
                      selected: _preset == 'month',
                      onSelected: (_) => setState(() => _preset = 'month'),
                    ),
                    ChoiceChip(
                      label: const Text('Last 30d'),
                      selected: _preset == '30d',
                      onSelected: (_) => setState(() => _preset = '30d'),
                    ),
                    ChoiceChip(
                      label: const Text('Custom'),
                      selected: _preset == 'custom',
                      onSelected: (_) => setState(() => _preset = 'custom'),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    final csv = reportRepo.exportGroupCsv(widget.groupId);
                    _showCsvDialog(context, detail.group.name, csv);
                  },
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('Export CSV'),
                ),
              ],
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
                      child: Text(CalendarDate.formatDisplay(_customStart)),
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
                      child: Text(CalendarDate.formatDisplay(_customEnd)),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            SoftCard(
              color: context.hisaab.softSurface,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total spent in range',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    Money.formatInr(report.totalSpentPaise),
                    style: tabularStyle(
                      Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            CategoryDonutCard(
              title: 'Spend by Category',
              slices: report.categorySlices,
            ),
            const SizedBox(height: 14),
            MemberPaidOwedChartCard(balances: report.memberBalances),
            const SizedBox(height: 14),
            DailySpendingLineCard(
              title: 'Spend Over Time',
              series: report.dailySpend,
            ),
          ],
        );
      },
    );
  }

  void _showCsvDialog(BuildContext context, String groupName, String csv) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('$groupName · CSV Export'),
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
              showAppMessage(context, 'Group CSV copied to clipboard!');
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Copy CSV'),
          ),
        ],
      ),
    );
  }
}
