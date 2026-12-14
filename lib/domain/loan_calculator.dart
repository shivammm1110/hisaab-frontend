import 'dates.dart';
import 'models.dart';

class LoanSummary {
  const LoanSummary({
    required this.loan,
    required this.repaidPaise,
    required this.outstandingPaise,
    required this.isClosed,
    required this.isOverdue,
  });

  final Loan loan;
  final int repaidPaise;
  final int outstandingPaise;
  final bool isClosed;
  final bool isOverdue;

  double get progressRatio => loan.principalPaise <= 0
      ? 1.0
      : (repaidPaise / loan.principalPaise).clamp(0.0, 1.0);
}

class ContactLoanSummary {
  const ContactLoanSummary({
    required this.contact,
    required this.loans,
    required this.outstandingLentPaise,
    required this.outstandingBorrowedPaise,
    required this.hasOverdue,
  });

  final Contact contact;
  final List<LoanSummary> loans;
  final int outstandingLentPaise;
  final int outstandingBorrowedPaise;
  final bool hasOverdue;

  /// LN-03 Person ledger net:
  /// Σ outstanding lent to them − Σ outstanding borrowed from them.
  /// Positive means they owe you.
  int get netPositionPaise => outstandingLentPaise - outstandingBorrowedPaise;
}

class LoansOverviewTotals {
  const LoansOverviewTotals({
    required this.totalToReceivePaise,
    required this.totalToPayPaise,
    required this.overdueCount,
  });

  final int totalToReceivePaise;
  final int totalToPayPaise;
  final int overdueCount;
}

abstract final class LoanCalculator {
  static LoanSummary summarizeLoan(
    Loan loan,
    Iterable<LoanPayment> payments, {
    String? todayYmd,
  }) {
    final today = todayYmd ?? CalendarDate.today();
    var repaid = 0;
    for (final p in payments) {
      if (p.isDeleted || p.loanId != loan.id) continue;
      repaid += p.amountPaise;
    }
    final outstanding = (loan.principalPaise - repaid).clamp(0, loan.principalPaise);
    final isClosed = outstanding == 0;
    final isOverdue = !isClosed &&
        loan.dueOn != null &&
        loan.dueOn!.compareTo(today) < 0;

    return LoanSummary(
      loan: loan,
      repaidPaise: repaid,
      outstandingPaise: outstanding,
      isClosed: isClosed,
      isOverdue: isOverdue,
    );
  }

  static ContactLoanSummary summarizeContact({
    required Contact contact,
    required Iterable<Loan> loans,
    required Iterable<LoanPayment> payments,
    String? todayYmd,
  }) {
    final today = todayYmd ?? CalendarDate.today();
    final contactLoans = loans
        .where((l) => !l.isDeleted && l.contactId == contact.id)
        .map((l) => summarizeLoan(l, payments, todayYmd: today))
        .toList()
      ..sort((a, b) => b.loan.openedOn.compareTo(a.loan.openedOn));

    var lent = 0;
    var borrowed = 0;
    var overdue = false;

    for (final s in contactLoans) {
      if (s.loan.direction == LoanDirection.lent) {
        lent += s.outstandingPaise;
      } else {
        borrowed += s.outstandingPaise;
      }
      if (s.isOverdue) overdue = true;
    }

    return ContactLoanSummary(
      contact: contact,
      loans: contactLoans,
      outstandingLentPaise: lent,
      outstandingBorrowedPaise: borrowed,
      hasOverdue: overdue,
    );
  }

  static LoansOverviewTotals computeDashboardTotals(
    Iterable<LoanSummary> summaries,
  ) {
    var receive = 0;
    var pay = 0;
    var overdue = 0;
    for (final s in summaries) {
      if (s.loan.isDeleted) continue;
      if (s.loan.direction == LoanDirection.lent) {
        receive += s.outstandingPaise;
      } else {
        pay += s.outstandingPaise;
      }
      if (s.isOverdue) overdue += 1;
    }
    return LoansOverviewTotals(
      totalToReceivePaise: receive,
      totalToPayPaise: pay,
      overdueCount: overdue,
    );
  }
}
