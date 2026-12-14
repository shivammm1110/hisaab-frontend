import '../domain/dates.dart';
import '../domain/errors.dart';
import '../domain/models.dart';
import '../domain/money.dart';
import 'local_database.dart';
import 'repositories.dart';

class LocalPersonalRepository implements PersonalRepository {
  LocalPersonalRepository(this._db);

  final LocalHisaabDatabase _db;

  @override
  List<Category> listCategories({
    TransactionKind? kind,
    bool includeArchived = false,
  }) {
    final actor = _db.requireUser();
    return _db.categories.where((c) {
      final visibleOwner = c.userId == null || c.userId == actor.id;
      if (!visibleOwner) return false;
      if (kind != null && c.kind != kind) return false;
      if (!includeArchived && c.isArchived) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        final s = a.sortOrder.compareTo(b.sortOrder);
        if (s != 0) return s;
        return a.name.compareTo(b.name);
      });
  }

  @override
  Future<Category> createCategory({
    required TransactionKind kind,
    required String name,
    required String iconKey,
    required int colorValue,
  }) async {
    final actor = _db.requireUser();
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 32) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Category name must be 1–32 characters.',
        field: 'name',
      );
    }

    return _db.runTransaction(() {
      final duplicate = _db.categories.any(
        (c) =>
            (c.userId == null || c.userId == actor.id) &&
            c.kind == kind &&
            c.name.toLowerCase() == cleanName.toLowerCase(),
      );
      if (duplicate) {
        throw AppException(
          AppErrorCode.validationFailed,
          'A ${kind.label.toLowerCase()} category named "$cleanName" already exists.',
          field: 'name',
        );
      }
      final maxOrder = _db.categories
          .where((c) => c.kind == kind)
          .fold<int>(0, (prev, c) => c.sortOrder > prev ? c.sortOrder : prev);

      final cat = Category(
        id: _db.newId('cat'),
        userId: actor.id,
        kind: kind,
        name: cleanName,
        iconKey: iconKey,
        colorValue: colorValue,
        sortOrder: maxOrder + 1,
        createdAt: DateTime.now().toUtc(),
      );
      _db.categories.add(cat);
      return cat;
    });
  }

  @override
  Future<Category> updateCategory({
    required String categoryId,
    required String name,
    required String iconKey,
    required int colorValue,
  }) async {
    final actor = _db.requireUser();
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 32) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Category name must be 1–32 characters.',
        field: 'name',
      );
    }

    return _db.runTransaction(() {
      final idx = _db.categories.indexWhere(
        (c) => c.id == categoryId && c.userId == actor.id,
      );
      if (idx < 0) {
        throw AppException(
          AppErrorCode.forbidden,
          'Only custom categories you created can be edited.',
        );
      }
      final existing = _db.categories[idx];
      final duplicate = _db.categories.any(
        (c) =>
            c.id != categoryId &&
            (c.userId == null || c.userId == actor.id) &&
            c.kind == existing.kind &&
            c.name.toLowerCase() == cleanName.toLowerCase(),
      );
      if (duplicate) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Category "$cleanName" already exists.',
          field: 'name',
        );
      }
      final updated = existing.copyWith(
        name: cleanName,
        iconKey: iconKey,
        colorValue: colorValue,
      );
      _db.categories[idx] = updated;
      return updated;
    });
  }

  @override
  Future<Category> toggleArchiveCategory(
    String categoryId, {
    required bool archive,
  }) async {
    final actor = _db.requireUser();
    return _db.runTransaction(() {
      final idx = _db.categories.indexWhere(
        (c) => c.id == categoryId && c.userId == actor.id,
      );
      if (idx < 0) {
        throw AppException(
          AppErrorCode.forbidden,
          'Default categories cannot be archived.',
        );
      }
      final updated = _db.categories[idx].copyWith(
        archivedAt: archive ? DateTime.now().toUtc() : null,
        clearArchivedAt: !archive,
      );
      _db.categories[idx] = updated;
      return updated;
    });
  }

  @override
  List<PersonalTransaction> listTransactions({
    String? monthKey,
    String? search,
    TransactionKind? kind,
    String? categoryId,
    String? startYmd,
    String? endYmd,
  }) {
    final actor = _db.requireUser();
    final q = search?.trim().toLowerCase() ?? '';
    final catNames = {for (final c in _db.categories) c.id: c.name.toLowerCase()};

    return _db.personalTransactions.where((t) {
      if (t.userId != actor.id || t.isDeleted) return false;
      if (monthKey != null && !t.txnDate.startsWith(monthKey)) return false;
      if (kind != null && t.kind != kind) return false;
      if (categoryId != null && t.categoryId != categoryId) return false;
      if (startYmd != null && t.txnDate.compareTo(startYmd) < 0) return false;
      if (endYmd != null && t.txnDate.compareTo(endYmd) > 0) return false;
      if (q.isNotEmpty) {
        final noteMatch = t.note.toLowerCase().contains(q);
        final catMatch = (catNames[t.categoryId] ?? '').contains(q);
        if (!noteMatch && !catMatch) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final dateCmp = b.txnDate.compareTo(a.txnDate);
        if (dateCmp != 0) return dateCmp;
        return b.createdAt.compareTo(a.createdAt);
      });
  }

  @override
  PersonalTransaction? getTransaction(String id) {
    final actor = _db.requireUser();
    for (final t in _db.personalTransactions) {
      if (t.id == id && t.userId == actor.id && !t.isDeleted) return t;
    }
    return null;
  }

  @override
  PersonalMonthSummary getMonthSummary(String monthKey) {
    final txns = listTransactions(monthKey: monthKey);
    var income = 0;
    var expense = 0;
    for (final t in txns) {
      if (t.kind == TransactionKind.income) {
        income += t.amountPaise;
      } else {
        expense += t.amountPaise;
      }
    }
    return PersonalMonthSummary(
      monthKey: monthKey,
      incomePaise: income,
      expensePaise: expense,
      netPaise: income - expense,
    );
  }

  @override
  Future<PersonalTransaction> createTransaction({
    required TransactionKind kind,
    required int amountPaise,
    required String categoryId,
    required String txnDate,
    required String note,
    required String idempotencyKey,
  }) async {
    final actor = _db.requireUser();
    _validateTransactionFields(
      actorId: actor.id,
      kind: kind,
      amountPaise: amountPaise,
      categoryId: categoryId,
      txnDate: txnDate,
    );

    final scope = 'personal_txn:${actor.id}';
    final payload = {
      'kind': kind.name,
      'amountPaise': amountPaise,
      'categoryId': categoryId,
      'txnDate': txnDate,
      'note': note.trim(),
    };

    return _db.runTransaction(() {
      final replayId = _db.findIdempotentResource(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
      );
      if (replayId != null) {
        return _db.personalTransactions.firstWhere((t) => t.id == replayId);
      }

      final now = DateTime.now().toUtc();
      final txn = PersonalTransaction(
        id: _db.newId('ptx'),
        userId: actor.id,
        kind: kind,
        amountPaise: amountPaise,
        categoryId: categoryId,
        txnDate: txnDate,
        note: note.trim(),
        idempotencyKey: idempotencyKey,
        createdAt: now,
        updatedAt: now,
      );
      _db.personalTransactions.add(txn);
      _db.saveIdempotency(
        scope: scope,
        key: idempotencyKey,
        requestPayload: payload,
        resourceId: txn.id,
      );
      return txn;
    });
  }

  @override
  Future<PersonalTransaction> updateTransaction({
    required String id,
    required TransactionKind kind,
    required int amountPaise,
    required String categoryId,
    required String txnDate,
    required String note,
  }) async {
    final actor = _db.requireUser();
    _validateTransactionFields(
      actorId: actor.id,
      kind: kind,
      amountPaise: amountPaise,
      categoryId: categoryId,
      txnDate: txnDate,
    );

    return _db.runTransaction(() {
      final idx = _db.personalTransactions.indexWhere(
        (t) => t.id == id && t.userId == actor.id && !t.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Transaction not found.');
      }
      final updated = _db.personalTransactions[idx].copyWith(
        kind: kind,
        amountPaise: amountPaise,
        categoryId: categoryId,
        txnDate: txnDate,
        note: note.trim(),
        updatedAt: DateTime.now().toUtc(),
      );
      _db.personalTransactions[idx] = updated;
      return updated;
    });
  }

  @override
  Future<void> softDeleteTransaction(String id) async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      final idx = _db.personalTransactions.indexWhere(
        (t) => t.id == id && t.userId == actor.id && !t.isDeleted,
      );
      if (idx < 0) {
        throw AppException(AppErrorCode.notFound, 'Transaction not found.');
      }
      final now = DateTime.now().toUtc();
      _db.personalTransactions[idx] = _db.personalTransactions[idx].copyWith(
        deletedAt: now,
        updatedAt: now,
      );
    });
  }

  @override
  Future<void> restoreTransaction(String id) async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      final idx = _db.personalTransactions.indexWhere(
        (t) => t.id == id && t.userId == actor.id && t.isDeleted,
      );
      if (idx < 0) return;
      _db.personalTransactions[idx] = _db.personalTransactions[idx].copyWith(
        clearDeletedAt: true,
        updatedAt: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> refresh() async {}

  void _validateTransactionFields({
    required String actorId,
    required TransactionKind kind,
    required int amountPaise,
    required String categoryId,
    required String txnDate,
  }) {
    if (amountPaise < Money.minPaise || amountPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount must be between ₹0.01 and ${Money.formatInr(Money.maxPaise)}.',
        field: 'amountPaise',
      );
    }
    CalendarDate.validate(txnDate, field: 'txnDate');
    final validCat = _db.categories.any(
      (c) =>
          c.id == categoryId &&
          (c.userId == null || c.userId == actorId) &&
          c.kind == kind,
    );
    if (!validCat) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Select a valid category.',
        field: 'categoryId',
      );
    }
  }
}
