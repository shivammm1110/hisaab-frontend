import '../domain/dashboard_calculator.dart';
import '../domain/dates.dart';
import '../domain/errors.dart';
import '../domain/models.dart';
import 'csv_exporter.dart';
import 'repositories.dart';

class ApiReportRepository implements ReportRepository {
  ApiReportRepository({
    required this._getCurrentUser,
    required this._personalRepo,
    required this._groupRepo,
  });

  final UserProfile? Function() _getCurrentUser;
  final PersonalRepository _personalRepo;
  final GroupRepository _groupRepo;

  UserProfile _requireActor() {
    final actor = _getCurrentUser();
    if (actor == null) {
      throw AppException(
        AppErrorCode.unauthenticated,
        'Please sign in to continue.',
      );
    }
    return actor;
  }

  Map<String, Category> _allCategoriesById() {
    return {
      for (final c in _personalRepo.listCategories(includeArchived: true))
        c.id: c,
    };
  }

  @override
  DashboardData getDashboard(String monthKey) {
    _requireActor();
    return DashboardCalculator.compute(
      monthKey: monthKey,
      personalRepo: _personalRepo,
      groupRepo: _groupRepo,
    );
  }

  @override
  PersonalReportData getPersonalReport({
    required String startYmd,
    required String endYmd,
  }) {
    _requireActor();
    final txns = _personalRepo.listTransactions(
      startYmd: startYmd,
      endYmd: endYmd,
    );
    var totalInc = 0;
    var totalExp = 0;
    final byDay = <String, ({int exp, int inc})>{};

    for (final t in txns) {
      final prev = byDay[t.txnDate] ?? (exp: 0, inc: 0);
      if (t.kind == TransactionKind.income) {
        totalInc += t.amountPaise;
        byDay[t.txnDate] = (exp: prev.exp, inc: prev.inc + t.amountPaise);
      } else {
        totalExp += t.amountPaise;
        byDay[t.txnDate] = (exp: prev.exp + t.amountPaise, inc: prev.inc);
      }
    }

    final catSlices = _buildCategorySlices(txns);
    final endMonth = CalendarDate.monthKeyOf(endYmd);
    final trendMonths = CalendarDate.lastNMonths(endMonth, 6);
    final monthlyTrend =
        trendMonths.map((mk) => _personalRepo.getMonthSummary(mk)).toList();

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

  @override
  GroupReportData getGroupReport({
    required String groupId,
    required String startYmd,
    required String endYmd,
  }) {
    _requireActor();
    final detail = _groupRepo.getGroupDetail(groupId);
    final filteredExpenses = detail.expenses
        .where(
          (e) =>
              e.expenseDate.compareTo(startYmd) >= 0 &&
              e.expenseDate.compareTo(endYmd) <= 0,
        )
        .toList();

    final catById = _allCategoriesById();
    final catTotals = <String, int>{};
    final byDay = <String, int>{};
    var totalSpent = 0;

    for (final e in filteredExpenses) {
      totalSpent += e.totalPaise;
      catTotals[e.categoryId] = (catTotals[e.categoryId] ?? 0) + e.totalPaise;
      byDay[e.expenseDate] = (byDay[e.expenseDate] ?? 0) + e.totalPaise;
    }

    final slices = catTotals.entries.map((entry) {
      final cat = catById[entry.key] ?? _fallbackCategory(entry.key);
      final pct = totalSpent == 0 ? 0.0 : (entry.value * 100.0) / totalSpent;
      return CategorySpendSlice(
        category: cat,
        amountPaise: entry.value,
        percentage: pct,
      );
    }).toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));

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

  @override
  String exportPersonalCsv({String? startYmd, String? endYmd}) {
    _requireActor();
    final txns = _personalRepo.listTransactions(
      startYmd: startYmd,
      endYmd: endYmd,
    );
    return CsvExporter.buildPersonalCsv(
      transactions: txns,
      categoriesById: _allCategoriesById(),
    );
  }

  @override
  String exportGroupCsv(String groupId) {
    _requireActor();
    final detail = _groupRepo.getGroupDetail(groupId);
    final memberMap = {for (final m in detail.members) m.id: m};
    return CsvExporter.buildGroupCsv(
      group: detail.group,
      expenses: detail.expenses,
      settlements: detail.settlements,
      membersById: memberMap,
      categoriesById: _allCategoriesById(),
    );
  }

  @override
  String exportFullAccountJson() {
    final actor = _requireActor();
    final txns = _personalRepo.listTransactions();
    final groups = _groupRepo.listGroups().map((g) => g.group).toList();
    return CsvExporter.buildJsonExport(
      user: actor,
      personalTransactions: txns,
      contacts: const [],
      loans: const [],
      loanPayments: const [],
      groups: groups,
    );
  }

  List<CategorySpendSlice> _buildCategorySlices(
    List<PersonalTransaction> txns,
  ) {
    final catById = _allCategoriesById();
    final totals = <String, int>{};
    var expenseTotal = 0;

    for (final t in txns) {
      if (t.kind != TransactionKind.expense) continue;
      expenseTotal += t.amountPaise;
      totals[t.categoryId] = (totals[t.categoryId] ?? 0) + t.amountPaise;
    }

    return totals.entries.map((entry) {
      final cat = catById[entry.key] ?? _fallbackCategory(entry.key);
      final pct = expenseTotal == 0 ? 0.0 : (entry.value * 100.0) / expenseTotal;
      return CategorySpendSlice(
        category: cat,
        amountPaise: entry.value,
        percentage: pct,
      );
    }).toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
  }

  static Category _fallbackCategory(String id) {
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
}
