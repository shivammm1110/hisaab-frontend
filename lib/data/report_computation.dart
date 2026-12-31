import '../domain/dates.dart';
import '../domain/models.dart';
import 'csv_exporter.dart';
import 'repositories.dart';

/// Shared pure report & CSV calculation helpers reused by both
/// [ApiReportRepository] and [LocalReportRepository].
abstract final class ReportComputation {
  static Map<String, Category> allCategoriesById(
    PersonalRepository personalRepo,
  ) {
    return {
      for (final c in personalRepo.listCategories(includeArchived: true))
        c.id: c,
    };
  }

  static Category fallbackCategory(String id) {
    return Category(
      id: id,
      userId: null,
      kind: TransactionKind.expense,
      name: 'Other',
      iconKey: 'category',
      colorValue: 0xFF7B7096,
      sortOrder: 99,
      createdAt: DateTime.utc(2026),
    );
  }

  static List<CategorySpendSlice> _buildSlices({
    required Map<String, int> totals,
    required int totalAmountPaise,
    required Map<String, Category> categoriesById,
  }) {
    return totals.entries.map((entry) {
      final cat = categoriesById[entry.key] ?? fallbackCategory(entry.key);
      final pct = totalAmountPaise == 0
          ? 0.0
          : (entry.value * 100.0) / totalAmountPaise;
      return CategorySpendSlice(
        category: cat,
        amountPaise: entry.value,
        percentage: pct,
      );
    }).toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
  }

  static PersonalReportData buildPersonalReport({
    required PersonalRepository personalRepo,
    required String startYmd,
    required String endYmd,
  }) {
    final txns = personalRepo.listTransactions(
      startYmd: startYmd,
      endYmd: endYmd,
    );
    var totalInc = 0;
    var totalExp = 0;
    final byDay = <String, ({int exp, int inc})>{};
    final catTotals = <String, int>{};

    for (final t in txns) {
      final prev = byDay[t.txnDate] ?? (exp: 0, inc: 0);
      if (t.kind == TransactionKind.income) {
        totalInc += t.amountPaise;
        byDay[t.txnDate] = (exp: prev.exp, inc: prev.inc + t.amountPaise);
      } else {
        totalExp += t.amountPaise;
        byDay[t.txnDate] = (exp: prev.exp + t.amountPaise, inc: prev.inc);
        catTotals[t.categoryId] =
            (catTotals[t.categoryId] ?? 0) + t.amountPaise;
      }
    }

    final catSlices = _buildSlices(
      totals: catTotals,
      totalAmountPaise: totalExp,
      categoriesById: allCategoriesById(personalRepo),
    );
    final endMonth = CalendarDate.monthKeyOf(endYmd);
    final trendMonths = CalendarDate.lastNMonths(endMonth, 6);
    final monthlyTrend =
        trendMonths.map((mk) => personalRepo.getMonthSummary(mk)).toList();

    final sortedDays = byDay.keys.toList()..sort();
    final dailySeries = sortedDays
        .map(
          (d) => DailySpendPoint(
            dateYmd: d,
            expensePaise: byDay[d]!.exp,
            incomePaise: byDay[d]!.inc,
          ),
        )
        .toList();

    return PersonalReportData(
      startYmd: startYmd,
      endYmd: endYmd,
      totalIncomePaise: totalInc,
      totalExpensePaise: totalExp,
      netPaise: totalInc - totalExp,
      categorySlices: catSlices,
      monthlyTrend: monthlyTrend,
      dailySeries: dailySeries,
    );
  }

  static GroupReportData buildGroupReport({
    required PersonalRepository personalRepo,
    required GroupRepository groupRepo,
    required String groupId,
    required String startYmd,
    required String endYmd,
  }) {
    final detail = groupRepo.getGroupDetail(groupId);
    final filteredExpenses = detail.expenses
        .where(
          (e) =>
              e.expenseDate.compareTo(startYmd) >= 0 &&
              e.expenseDate.compareTo(endYmd) <= 0,
        )
        .toList();

    final catTotals = <String, int>{};
    final byDay = <String, int>{};
    var totalSpent = 0;

    for (final e in filteredExpenses) {
      totalSpent += e.totalPaise;
      catTotals[e.categoryId] = (catTotals[e.categoryId] ?? 0) + e.totalPaise;
      byDay[e.expenseDate] = (byDay[e.expenseDate] ?? 0) + e.totalPaise;
    }

    final slices = _buildSlices(
      totals: catTotals,
      totalAmountPaise: totalSpent,
      categoriesById: allCategoriesById(personalRepo),
    );

    final sortedDays = byDay.keys.toList()..sort();
    final dailySpend = sortedDays
        .map(
          (d) => DailySpendPoint(
            dateYmd: d,
            expensePaise: byDay[d]!,
            incomePaise: 0,
          ),
        )
        .toList();

    return GroupReportData(
      groupId: groupId,
      startYmd: startYmd,
      endYmd: endYmd,
      totalSpentPaise: totalSpent,
      categorySlices: slices,
      memberBalances: detail.balances.members,
      dailySpend: dailySpend,
    );
  }

  static String exportPersonalCsv({
    required PersonalRepository personalRepo,
    String? startYmd,
    String? endYmd,
  }) {
    final txns = personalRepo.listTransactions(
      startYmd: startYmd,
      endYmd: endYmd,
    );
    return CsvExporter.buildPersonalCsv(
      transactions: txns,
      categoriesById: allCategoriesById(personalRepo),
    );
  }

  static String exportGroupCsv({
    required PersonalRepository personalRepo,
    required GroupRepository groupRepo,
    required String groupId,
  }) {
    final detail = groupRepo.getGroupDetail(groupId);
    final memberMap = {for (final m in detail.members) m.id: m};
    return CsvExporter.buildGroupCsv(
      group: detail.group,
      expenses: detail.expenses,
      settlements: detail.settlements,
      membersById: memberMap,
      categoriesById: allCategoriesById(personalRepo),
    );
  }
}
