import '../domain/dashboard_calculator.dart';
import '../domain/models.dart';
import 'csv_exporter.dart';
import 'local_database.dart';
import 'report_computation.dart';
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
    return ReportComputation.buildPersonalReport(
      personalRepo: _personalRepo,
      startYmd: startYmd,
      endYmd: endYmd,
    );
  }

  @override
  GroupReportData getGroupReport({
    required String groupId,
    required String startYmd,
    required String endYmd,
  }) {
    return ReportComputation.buildGroupReport(
      personalRepo: _personalRepo,
      groupRepo: _groupRepo,
      groupId: groupId,
      startYmd: startYmd,
      endYmd: endYmd,
    );
  }

  @override
  String exportPersonalCsv({String? startYmd, String? endYmd}) {
    return ReportComputation.exportPersonalCsv(
      personalRepo: _personalRepo,
      startYmd: startYmd,
      endYmd: endYmd,
    );
  }

  @override
  String exportGroupCsv(String groupId) {
    return ReportComputation.exportGroupCsv(
      personalRepo: _personalRepo,
      groupRepo: _groupRepo,
      groupId: groupId,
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
}
