import '../domain/dates.dart';
import '../domain/errors.dart';
import '../domain/loan_calculator.dart';
import '../domain/models.dart';
import '../domain/money.dart';
import 'local_database.dart';
import 'repositories.dart';

class LocalLoanRepository implements LoanRepository {
  LocalLoanRepository(this._db);

  final LocalHisaabDatabase _db;

  @override
  List<Contact> listContacts({String? search}) {
    final actor = _db.requireUser();
    final q = search?.trim().toLowerCase() ?? '';
    return _db.contacts.where((c) {
      if (c.ownerId != actor.id || c.isDeleted) return false;
      if (q.isNotEmpty && !c.name.toLowerCase().contains(q)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  @override
  Contact? getContact(String contactId) {
    final actor = _db.requireUser();
    for (final c in _db.contacts) {
      if (c.id == contactId && c.ownerId == actor.id && !c.isDeleted) return c;
    }
    return null;
  }

  @override
  Future<Contact> createContact({
    required String name,
    String? phone,
    String note = '',
  }) async {
    final actor = _db.requireUser();
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 60) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Contact name must be 1–60 characters.',
        field: 'name',
      );
    }
    final cleanPhone = phone?.trim();

    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final contact = Contact(
        id: _db.newId('cnt'),
        ownerId: actor.id,
        name: cleanName,
        phone: (cleanPhone == null || cleanPhone.isEmpty) ? null : cleanPhone,
        note: note.trim(),
        createdAt: now,
        updatedAt: now,
      );
      _db.contacts.add(contact);
      return contact;
    });
  }

  @override
  Future<Contact> updateContact({
    required String contactId,
    required String name,
    String? phone,
    String note = '',
  }) async {
    final actor = _db.requireUser();
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 60) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Contact name must be 1–60 characters.',
        field: 'name',
      );
    }

    return _db.runTransaction(() {
      final idx = _db.contacts.indexWhere(
        (c) => c.id == contactId && c.ownerId == actor.id && !c.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Contact not found.');
      }
      final cleanPhone = phone?.trim();
      final updated = _db.contacts[idx].copyWith(
        name: cleanName,
        phone: (cleanPhone == null || cleanPhone.isEmpty) ? null : cleanPhone,
        clearPhone: cleanPhone == null || cleanPhone.isEmpty,
        note: note.trim(),
        updatedAt: DateTime.now().toUtc(),
      );
      _db.contacts[idx] = updated;
      return updated;
    });
  }

  @override
  Future<void> deleteContact(String contactId) async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      final idx = _db.contacts.indexWhere(
        (c) => c.id == contactId && c.ownerId == actor.id && !c.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Contact not found.');
      }
      final hasLoans = _db.loans.any(
        (l) => l.ownerId == actor.id && l.contactId == contactId && !l.isDeleted,
      );
      if (hasLoans) {
        throw AppException(
          AppErrorCode.badRequest,
          'Cannot delete a contact who still has recorded loans.',
        );
      }
      final now = DateTime.now().toUtc();
      _db.contacts[idx] = _db.contacts[idx].copyWith(
        deletedAt: now,
        updatedAt: now,
      );
    });
  }

  @override
  List<ContactLoanSummary> listContactSummaries({
    LoanDirection? filterDirection,
    String? search,
  }) {
    final actor = _db.requireUser();
    final allContacts = listContacts(search: search);
    final userLoans = _db.loans.where((l) => l.ownerId == actor.id && !l.isDeleted).toList();
    final results = <ContactLoanSummary>[];

    for (final c in allContacts) {
      final summary = LoanCalculator.summarizeContact(
        contact: c,
        loans: userLoans,
        payments: _db.loanPayments,
      );
      if (filterDirection == LoanDirection.lent &&
          summary.outstandingLentPaise == 0 &&
          !summary.loans.any((l) => l.loan.direction == LoanDirection.lent)) {
        continue;
      }
      if (filterDirection == LoanDirection.borrowed &&
          summary.outstandingBorrowedPaise == 0 &&
          !summary.loans.any((l) => l.loan.direction == LoanDirection.borrowed)) {
        continue;
      }
      if (summary.loans.isEmpty) continue;
      results.add(summary);
    }

    results.sort((a, b) {
      final aActive = a.outstandingLentPaise + a.outstandingBorrowedPaise;
      final bActive = b.outstandingLentPaise + b.outstandingBorrowedPaise;
      if (aActive > 0 && bActive == 0) return -1;
      if (aActive == 0 && bActive > 0) return 1;
      if (a.hasOverdue && !b.hasOverdue) return -1;
      if (!a.hasOverdue && b.hasOverdue) return 1;
      return bActive.compareTo(aActive);
    });

    return results;
  }

  @override
  LoansOverviewTotals getOverviewTotals() {
    final actor = _db.requireUser();
    final summaries = _db.loans
        .where((l) => l.ownerId == actor.id && !l.isDeleted)
        .map((l) => LoanCalculator.summarizeLoan(l, _db.loanPayments));
    return LoanCalculator.computeDashboardTotals(summaries);
  }

  @override
  ContactLoanSummary getContactLedger(String contactId) {
    final actor = _db.requireUser();
    final contact = getContact(contactId);
    if (contact == null) {
      throw AppException(AppErrorCode.notFound, 'Contact not found.');
    }
    return LoanCalculator.summarizeContact(
      contact: contact,
      loans: _db.loans.where((l) => l.ownerId == actor.id && !l.isDeleted),
      payments: _db.loanPayments,
    );
  }

  @override
  LoanSummary getLoanDetail(String loanId) {
    final actor = _db.requireUser();
    for (final l in _db.loans) {
      if (l.id == loanId && l.ownerId == actor.id && !l.isDeleted) {
        return LoanCalculator.summarizeLoan(l, _db.loanPayments);
      }
    }
    throw AppException(AppErrorCode.notFound, 'Loan not found.');
  }

  @override
  List<LoanPayment> listLoanPayments(String loanId) {
    getLoanDetail(loanId); // ownership check
    return _db.loanPayments
        .where((p) => p.loanId == loanId && !p.isDeleted)
        .toList()
      ..sort((a, b) => b.paidOn.compareTo(a.paidOn));
  }

  @override
  Future<Loan> createLoan({
    required String contactId,
    required LoanDirection direction,
    required int principalPaise,
    required String openedOn,
    String? dueOn,
    String note = '',
    required String idempotencyKey,
  }) async {
    final actor = _db.requireUser();
    if (principalPaise < Money.minPaise || principalPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount must be between ₹0.01 and ${Money.formatInr(Money.maxPaise)}.',
        field: 'principalPaise',
      );
    }
    CalendarDate.validate(openedOn, field: 'openedOn');
    if (dueOn != null && dueOn.isNotEmpty) {
      CalendarDate.validate(dueOn, field: 'dueOn');
      if (dueOn.compareTo(openedOn) < 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Due date cannot be before loan date.',
          field: 'dueOn',
        );
      }
    }
    final contact = getContact(contactId);
    if (contact == null) {
      throw AppException(AppErrorCode.notFound, 'Contact not found.');
    }

    final scope = 'loan:${actor.id}';
    final payload = {
      'contactId': contactId,
      'direction': direction.name,
      'principalPaise': principalPaise,
      'openedOn': openedOn,
      'dueOn': dueOn,
      'note': note.trim(),
    };

    return _db.runTransaction(() {
      final replayId = _db.findIdempotentResource(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
      );
      if (replayId != null) {
        return _db.loans.firstWhere((l) => l.id == replayId);
      }

      final now = DateTime.now().toUtc();
      final loan = Loan(
        id: _db.newId('loan'),
        ownerId: actor.id,
        contactId: contactId,
        direction: direction,
        principalPaise: principalPaise,
        openedOn: openedOn,
        dueOn: (dueOn == null || dueOn.isEmpty) ? null : dueOn,
        note: note.trim(),
        idempotencyKey: idempotencyKey,
        createdAt: now,
        updatedAt: now,
      );
      _db.loans.add(loan);
      _db.saveIdempotency(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
        resourceId: loan.id,
      );
      return loan;
    });
  }

  @override
  Future<Loan> updateLoan({
    required String loanId,
    required LoanDirection direction,
    required int principalPaise,
    required String openedOn,
    String? dueOn,
    String note = '',
  }) async {
    final actor = _db.requireUser();
    if (principalPaise < Money.minPaise || principalPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount must be between ₹0.01 and ${Money.formatInr(Money.maxPaise)}.',
        field: 'principalPaise',
      );
    }
    CalendarDate.validate(openedOn, field: 'openedOn');
    if (dueOn != null && dueOn.isNotEmpty) {
      CalendarDate.validate(dueOn, field: 'dueOn');
      if (dueOn.compareTo(openedOn) < 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Due date cannot be before loan date.',
          field: 'dueOn',
        );
      }
    }

    return _db.runTransaction(() {
      final idx = _db.loans.indexWhere(
        (l) => l.id == loanId && l.ownerId == actor.id && !l.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Loan not found.');
      }
      final existing = _db.loans[idx];
      final summary = LoanCalculator.summarizeLoan(existing, _db.loanPayments);
      if (principalPaise < summary.repaidPaise) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Principal cannot be lower than already repaid (${Money.formatInr(summary.repaidPaise)}).',
          field: 'principalPaise',
        );
      }

      final updated = existing.copyWith(
        direction: direction,
        principalPaise: principalPaise,
        openedOn: openedOn,
        dueOn: (dueOn == null || dueOn.isEmpty) ? null : dueOn,
        clearDueOn: dueOn == null || dueOn.isEmpty,
        note: note.trim(),
        updatedAt: DateTime.now().toUtc(),
      );
      _db.loans[idx] = updated;
      return updated;
    });
  }

  @override
  Future<void> deleteLoan(String loanId) async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      final idx = _db.loans.indexWhere(
        (l) => l.id == loanId && l.ownerId == actor.id && !l.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Loan not found.');
      }
      final now = DateTime.now().toUtc();
      _db.loans[idx] = _db.loans[idx].copyWith(deletedAt: now, updatedAt: now);
      for (var i = 0; i < _db.loanPayments.length; i++) {
        if (_db.loanPayments[i].loanId == loanId && !_db.loanPayments[i].isDeleted) {
          _db.loanPayments[i] = _db.loanPayments[i].copyWith(deletedAt: now);
        }
      }
    });
  }

  @override
  Future<LoanPayment> recordRepayment({
    required String loanId,
    required int amountPaise,
    required String paidOn,
    String note = '',
    required String idempotencyKey,
  }) async {
    final actor = _db.requireUser();
    if (amountPaise < Money.minPaise || amountPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Repayment must be positive.',
        field: 'amountPaise',
      );
    }
    CalendarDate.validate(paidOn, field: 'paidOn');

    final scope = 'loan_payment:${actor.id}:$loanId';
    final payload = {
      'loanId': loanId,
      'amountPaise': amountPaise,
      'paidOn': paidOn,
      'note': note.trim(),
    };

    return _db.runTransaction(() {
      final replayId = _db.findIdempotentResource(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
      );
      if (replayId != null) {
        return _db.loanPayments.firstWhere((p) => p.id == replayId);
      }

      final loanSummary = getLoanDetail(loanId);
      if (amountPaise > loanSummary.outstandingPaise) {
        throw AppException(
          AppErrorCode.overpayment,
          'Repayment cannot exceed outstanding amount (${Money.formatInr(loanSummary.outstandingPaise)}).',
          field: 'amountPaise',
        );
      }

      final payment = LoanPayment(
        id: _db.newId('lp'),
        loanId: loanId,
        amountPaise: amountPaise,
        paidOn: paidOn,
        note: note.trim(),
        idempotencyKey: idempotencyKey,
        createdAt: DateTime.now().toUtc(),
      );
      _db.loanPayments.add(payment);
      _db.saveIdempotency(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
        resourceId: payment.id,
      );
      return payment;
    });
  }

  @override
  Future<void> deleteRepayment(String paymentId) async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      final idx = _db.loanPayments.indexWhere(
        (p) => p.id == paymentId && !p.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Repayment not found.');
      }
      final payment = _db.loanPayments[idx];
      final ownsLoan = _db.loans.any(
        (l) => l.id == payment.loanId && l.ownerId == actor.id && !l.isDeleted,
      );
      if (!ownsLoan) {
        throw AppException(AppErrorCode.notFound, 'Repayment not found.');
      }
      _db.loanPayments[idx] = payment.copyWith(deletedAt: DateTime.now().toUtc());
    });
  }
}
