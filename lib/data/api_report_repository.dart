import '../domain/dashboard_calculator.dart';
import '../domain/errors.dart';
import '../domain/models.dart';
import 'csv_exporter.dart';
import 'report_computation.dart';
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
    _requireActor();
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
    _requireActor();
    return ReportComputation.exportPersonalCsv(
      personalRepo: _personalRepo,
      startYmd: startYmd,
      endYmd: endYmd,
    );
  }

  @override
  String exportGroupCsv(String groupId) {
    _requireActor();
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
}
