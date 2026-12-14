import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/repositories.dart';
import '../../domain/balance_calculator.dart';
import '../../domain/dates.dart';
import '../../domain/money.dart';
import 'common_widgets.dart';

class CategoryDonutCard extends StatefulWidget {
  const CategoryDonutCard({
    super.key,
    required this.title,
    required this.slices,
    this.onTapCategory,
  });

  final String title;
  final List<CategorySpendSlice> slices;
  final ValueChanged<String>? onTapCategory;

  @override
  State<CategoryDonutCard> createState() => _CategoryDonutCardState();
}

class _CategoryDonutCardState extends State<CategoryDonutCard> {
  bool _showTable = false;
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showTable = !_showTable),
                icon: Icon(
                  _showTable ? Icons.pie_chart_rounded : Icons.table_rows_rounded,
                  size: 16,
                ),
                label: Text(_showTable ? 'Chart' : 'Table'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.slices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No expenses recorded for this period yet.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: ext.mutedText,
                      ),
                ),
              ),
            )
          else if (_showTable)
            _buildTable(context)
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 500;
                final donut = SizedBox(
                  height: 190,
                  width: 190,
                  child: PieChart(
                    PieChartData(
                      centerSpaceRadius: 48,
                      sectionsSpace: 3,
                      pieTouchData: PieTouchData(
                        touchCallback: (event, response) {
                          setState(() {
                            if (!event.isInterestedForInteractions ||
                                response?.touchedSection == null) {
                              _touchedIndex = -1;
                              return;
                            }
                            _touchedIndex =
                                response!.touchedSection!.touchedSectionIndex;
                          });
                        },
                      ),
                      sections: [
                        for (var i = 0; i < widget.slices.length; i++)
                          PieChartSectionData(
                            color: Color(widget.slices[i].category.colorValue),
                            value: widget.slices[i].amountPaise.toDouble(),
                            radius: i == _touchedIndex ? 44 : 36,
                            title: widget.slices[i].percentage >= 9
                                ? '${widget.slices[i].percentage.toStringAsFixed(0)}%'
                                : '',
                            titleStyle: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );

                final legend = Column(
                  children: [
                    for (var i = 0; i < widget.slices.length; i++)
                      _LegendRow(
                        slice: widget.slices[i],
                        highlighted: i == _touchedIndex,
                        onTap: widget.onTapCategory == null
                            ? null
                            : () => widget.onTapCategory!(
                                  widget.slices[i].category.id,
                                ),
                      ),
                  ],
                );

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      donut,
                      const SizedBox(width: 24),
                      Expanded(child: legend),
                    ],
                  );
                }
                return Column(
                  children: [
                    Center(child: donut),
                    const SizedBox(height: 14),
                    legend,
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildTable(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 22,
        columns: const [
          DataColumn(label: Text('Category')),
          DataColumn(label: Text('Amount'), numeric: true),
          DataColumn(label: Text('Share'), numeric: true),
        ],
        rows: [
          for (final s in widget.slices)
            DataRow(
              cells: [
                DataCell(Text(s.category.name)),
                DataCell(
                  Text(
                    Money.formatInr(s.amountPaise),
                    style: tabularStyle(Theme.of(context).textTheme.bodyMedium),
                  ),
                ),
                DataCell(Text('${s.percentage.toStringAsFixed(1)}%')),
              ],
            ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.slice,
    required this.highlighted,
    this.onTap,
  });

  final CategorySpendSlice slice;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(slice.category.colorValue);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: highlighted ? context.hisaab.softSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                slice.category.name,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${slice.percentage.toStringAsFixed(1)}%',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(width: 10),
            Text(
              Money.formatInr(slice.amountPaise),
              style: tabularStyle(
                Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SixMonthTrendCard extends StatefulWidget {
  const SixMonthTrendCard({
    super.key,
    required this.months,
  });

  final List<PersonalMonthSummary> months;

  @override
  State<SixMonthTrendCard> createState() => _SixMonthTrendCardState();
}

class _SixMonthTrendCardState extends State<SixMonthTrendCard> {
  bool _showTable = false;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final maxPaise = widget.months.fold<int>(
      0,
      (prev, m) => max(prev, max(m.incomePaise, m.expensePaise)),
    );
    final maxY = maxPaise == 0 ? 100000.0 : maxPaise * 1.18;

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '6-Month Cashflow',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Income vs Expense',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showTable = !_showTable),
                icon: Icon(
                  _showTable ? Icons.bar_chart_rounded : Icons.table_rows_rounded,
                  size: 16,
                ),
                label: Text(_showTable ? 'Chart' : 'Table'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _DotLabel(color: ext.positiveColor, label: 'Income'),
              const SizedBox(width: 16),
              _DotLabel(color: Theme.of(context).colorScheme.primary, label: 'Expense'),
            ],
          ),
          const SizedBox(height: 14),
          if (_showTable)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 18,
                columns: const [
                  DataColumn(label: Text('Month')),
                  DataColumn(label: Text('Income'), numeric: true),
                  DataColumn(label: Text('Expense'), numeric: true),
                  DataColumn(label: Text('Net'), numeric: true),
                ],
                rows: [
                  for (final m in widget.months)
                    DataRow(
                      cells: [
                        DataCell(Text(CalendarDate.formatMonthLabel(m.monthKey))),
                        DataCell(Text(Money.formatInr(m.incomePaise))),
                        DataCell(Text(Money.formatInr(m.expensePaise))),
                        DataCell(Text(Money.formatInr(m.netPaise, showSign: true))),
                      ],
                    ),
                ],
              ),
            )
          else
            SizedBox(
              height: 210,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: ext.borderColor,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 48,
                        getTitlesWidget: (val, _) => Text(
                          Money.formatCompactInr(val.toInt()),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (val, _) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= widget.months.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              CalendarDate.formatShortMonth(widget.months[idx].monthKey),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < widget.months.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 4,
                        barRods: [
                          BarChartRodData(
                            toY: widget.months[i].incomePaise.toDouble(),
                            color: ext.positiveColor,
                            width: 11,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                          BarChartRodData(
                            toY: widget.months[i].expensePaise.toDouble(),
                            color: Theme.of(context).colorScheme.primary,
                            width: 11,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class DailySpendingLineCard extends StatefulWidget {
  const DailySpendingLineCard({
    super.key,
    required this.title,
    required this.series,
  });

  final String title;
  final List<DailySpendPoint> series;

  @override
  State<DailySpendingLineCard> createState() => _DailySpendingLineCardState();
}

class _DailySpendingLineCardState extends State<DailySpendingLineCard> {
  bool _showTable = false;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final primary = Theme.of(context).colorScheme.primary;
    final maxExp = widget.series.fold<int>(
      0,
      (prev, p) => max(prev, p.expensePaise),
    );

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showTable = !_showTable),
                icon: Icon(
                  _showTable ? Icons.show_chart_rounded : Icons.table_rows_rounded,
                  size: 16,
                ),
                label: Text(_showTable ? 'Chart' : 'Table'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.series.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No spending data in this date range.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: ext.mutedText,
                      ),
                ),
              ),
            )
          else if (_showTable)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('Date')),
                  DataColumn(label: Text('Expense'), numeric: true),
                ],
                rows: [
                  for (final pt in widget.series)
                    DataRow(
                      cells: [
                        DataCell(Text(CalendarDate.formatDisplay(pt.dateYmd))),
                        DataCell(Text(Money.formatInr(pt.expensePaise))),
                      ],
                    ),
                ],
              ),
            )
          else
            SizedBox(
              height: 190,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: maxExp == 0 ? 10000 : maxExp * 1.2,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: ext.borderColor,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 48,
                        getTitlesWidget: (v, _) => Text(
                          Money.formatCompactInr(v.toInt()),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: max(1, (widget.series.length / 4).ceil()).toDouble(),
                        getTitlesWidget: (v, _) {
                          final i = v.toInt();
                          if (i < 0 || i >= widget.series.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              widget.series[i].dateYmd.substring(5),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: primary,
                      barWidth: 3,
                      dotData: FlDotData(show: widget.series.length <= 15),
                      belowBarData: BarAreaData(
                        show: true,
                        color: primary.withValues(alpha: 0.14),
                      ),
                      spots: [
                        for (var i = 0; i < widget.series.length; i++)
                          FlSpot(
                            i.toDouble(),
                            widget.series[i].expensePaise.toDouble(),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class MemberPaidOwedChartCard extends StatefulWidget {
  const MemberPaidOwedChartCard({
    super.key,
    required this.balances,
  });

  final List<MemberBalance> balances;

  @override
  State<MemberPaidOwedChartCard> createState() =>
      _MemberPaidOwedChartCardState();
}

class _MemberPaidOwedChartCardState extends State<MemberPaidOwedChartCard> {
  bool _showTable = false;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final maxVal = widget.balances.fold<int>(
      0,
      (prev, b) => max(prev, max(b.paidPaise, b.owedPaise)),
    );

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Paid vs Share per Member',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showTable = !_showTable),
                icon: Icon(
                  _showTable ? Icons.bar_chart_rounded : Icons.table_rows_rounded,
                  size: 16,
                ),
                label: Text(_showTable ? 'Chart' : 'Table'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _DotLabel(color: Theme.of(context).colorScheme.primary, label: 'Paid'),
              const SizedBox(width: 16),
              _DotLabel(color: ext.negativeColor, label: 'Share (Owed)'),
            ],
          ),
          const SizedBox(height: 14),
          if (_showTable)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('Member')),
                  DataColumn(label: Text('Paid'), numeric: true),
                  DataColumn(label: Text('Share'), numeric: true),
                  DataColumn(label: Text('Net'), numeric: true),
                ],
                rows: [
                  for (final b in widget.balances)
                    DataRow(
                      cells: [
                        DataCell(Text(b.member.displayName)),
                        DataCell(Text(Money.formatInr(b.paidPaise))),
                        DataCell(Text(Money.formatInr(b.owedPaise))),
                        DataCell(Text(Money.formatInr(b.netPaise, showSign: true))),
                      ],
                    ),
                ],
              ),
            )
          else
            SizedBox(
              height: 210,
              child: BarChart(
                BarChartData(
                  maxY: maxVal == 0 ? 100000 : maxVal * 1.18,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: ext.borderColor,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 48,
                        getTitlesWidget: (v, _) => Text(
                          Money.formatCompactInr(v.toInt()),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, _) {
                          final idx = v.toInt();
                          if (idx < 0 || idx >= widget.balances.length) {
                            return const SizedBox.shrink();
                          }
                          final first = widget.balances[idx].member.displayName
                              .split(' ')
                              .first;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              first,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < widget.balances.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 4,
                        barRods: [
                          BarChartRodData(
                            toY: widget.balances[i].paidPaise.toDouble(),
                            color: Theme.of(context).colorScheme.primary,
                            width: 12,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                          BarChartRodData(
                            toY: widget.balances[i].owedPaise.toDouble(),
                            color: ext.negativeColor,
                            width: 12,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DotLabel extends StatelessWidget {
  const _DotLabel({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
