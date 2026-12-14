import '../domain/dashboard_calculator.dart';
import '../domain/dates.dart';
import '../domain/models.dart';
import 'csv_exporter.dart';
import 'local_database.dart';
import 'repositories.dart';

class LocalReportRepository implements ReportRepository {
  LocalReportRepository(
    this._db,
    this._personalRepo,
    this._loanRepo,
    this._groupRepo, {
    this._authRepo,
  });

  final LocalHisaabDatabase _db;
  final PersonalRepository _personalRepo;
  final LoanRepository _loanRepo;
  final GroupRepository _groupRepo;
  final AuthRepository? _authRepo;

  UserProfile _requireActor() {
    final u = _authRepo?.currentUser ?? _db.activeUser;
    if (u == null) {
      return _db.requireUser();
    }
    return u;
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
    final monthlyTrend = trendMonths
        .map((mk) => _personalRepo.getMonthSummary(mk))
        .toList();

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
    final detail = _groupRepo.getGroupDetail(groupId);
    final filteredExpenses = detail.expenses.where(
      (e) =>
          e.expenseDate.compareTo(startYmd) >= 0 &&
          e.expenseDate.compareTo(endYmd) <= 0,
    ).toList();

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
      final cat = catById[entry.key] ??
          Category(
            id: entry.key,
            userId: null,
            kind: TransactionKind.expense,
            name: 'Other',
            iconKey: 'category',
            colorValue: 0xFF7B7096,
            sortOrder: 99,
            createdAt: DateTime.utc(2026),
          );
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
    final txns = _personalRepo.listTransactions(
      startYmd: startYmd,
      endYmd: endYmd,
    );
    final catMap = _allCategoriesById();
    return CsvExporter.buildPersonalCsv(
      transactions: txns,
      categoriesById: catMap,
    );
  }

  @override
  String exportGroupCsv(String groupId) {
    final detail = _groupRepo.getGroupDetail(groupId);
    final memberMap = {for (final m in detail.members) m.id: m};
    final catMap = _allCategoriesById();
    return CsvExporter.buildGroupCsv(
      group: detail.group,
      expenses: detail.expenses,
      settlements: detail.settlements,
      membersById: memberMap,
      categoriesById: catMap,
    );
  }

  @override
  String exportFullAccountJson() {
    final actor = _requireActor();
    final txns = _personalRepo.listTransactions();
    final contacts = _loanRepo.listContacts();
    final loans = _db.loans
        .where((l) => l.ownerId == actor.id && !l.isDeleted)
        .toList();
    final loanIds = loans.map((l) => l.id).toSet();
    final payments = _db.loanPayments
        .where((p) => loanIds.contains(p.loanId) && !p.isDeleted)
        .toList();
    final groups = _groupRepo.listGroups().map((g) => g.group).toList();

    return CsvExporter.buildJsonExport(
      user: actor,
      personalTransactions: txns,
      contacts: contacts,
      loans: loans,
      loanPayments: payments,
      groups: groups,
    );
  }

  List<CategorySpendSlice> _buildCategorySlices(List<PersonalTransaction> txns) {
    final catById = _allCategoriesById();
    final totals = <String, int>{};
    var expenseTotal = 0;

    for (final t in txns) {
      if (t.kind != TransactionKind.expense) continue;
      expenseTotal += t.amountPaise;
      totals[t.categoryId] = (totals[t.categoryId] ?? 0) + t.amountPaise;
    }

    return totals.entries.map((entry) {
      final cat = catById[entry.key] ??
          Category(
            id: entry.key,
            userId: null,
            kind: TransactionKind.expense,
            name: 'Other',
            iconKey: 'category',
            colorValue: 0xFF7B7096,
            sortOrder: 99,
            createdAt: DateTime.utc(2026),
          );
      final pct = expenseTotal == 0 ? 0.0 : (entry.value * 100.0) / expenseTotal;
      return CategorySpendSlice(
        category: cat,
        amountPaise: entry.value,
        percentage: pct,
      );
    }).toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
  }
}
