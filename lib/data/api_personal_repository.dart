import '../domain/dates.dart';
import '../domain/errors.dart';
import '../domain/models.dart';
import '../domain/money.dart';
import 'api_client.dart';
import 'local_api_cache.dart';
import 'repositories.dart';

class ApiPersonalRepository implements PersonalRepository {
  ApiPersonalRepository({
    required this._client,
    required this._getCurrentUser,
    this.cache,
  });

  final HisaabApiClient _client;
  final UserProfile? Function() _getCurrentUser;
  final LocalApiCache? cache;

  List<Category> _categories = [];
  List<PersonalTransaction> _transactions = [];

  void clear() {
    _categories = [];
    _transactions = [];
  }

  bool loadFromCache() {
    final user = _getCurrentUser();
    if (user == null || cache == null) return false;
    final cached = cache!.loadPersonal(user.id);
    if (cached == null) return false;
    _categories = List<Category>.from(cached.categories);
    _transactions = List<PersonalTransaction>.from(cached.transactions);
    return true;
  }

  void _persistCache() {
    final user = _getCurrentUser();
    if (user == null || cache == null) return;
    cache!.savePersonal(user.id, _categories, _transactions);
  }

  @override
  Future<void> refresh() => syncFromServer();

  Future<void> syncFromServer() async {
    final user = _getCurrentUser();
    if (user == null) {
      clear();
      return;
    }

    final initialResults = await Future.wait([
      _client.getJson(
        '/api/v1/categories',
        query: {'includeArchived': 'true'},
      ),
      _client.getJson(
        '/api/v1/personal/transactions',
        query: {'limit': '100'},
      ),
    ]);

    final catsRes = initialResults[0];
    final rawCats = catsRes['data'] as List? ?? const [];
    _categories = rawCats
        .map((c) => _categoryFromDto(c as Map<String, dynamic>, user.id))
        .toList();

    final loadedTxns = <PersonalTransaction>[];
    var pageRes = initialResults[1];
    while (true) {
      final data = pageRes['data'] as Map<String, dynamic>? ?? const {};
      final items = data['items'] as List? ?? const [];
      for (final raw in items) {
        loadedTxns.add(_txFromDto(raw as Map<String, dynamic>, user.id));
      }
      final meta = pageRes['meta'] as Map<String, dynamic>? ?? const {};
      final cursor = meta['nextCursor'] as String?;
      if (cursor == null) break;
      pageRes = await _client.getJson(
        '/api/v1/personal/transactions',
        query: {
          'limit': '100',
          'cursor': cursor,
        },
      );
    }

    _transactions = loadedTxns;
    final currentUser = _getCurrentUser();
    if (currentUser != null && cache != null) {
      await cache!.savePersonalAsync(currentUser.id, _categories, _transactions);
    }
  }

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
  List<Category> listCategories({
    TransactionKind? kind,
    bool includeArchived = false,
  }) {
    _requireActor();
    return _categories.where((c) {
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
    final actor = _requireActor();
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 40) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Category name must be 1–40 characters.',
        field: 'name',
      );
    }

    final res = await _client.postJson(
      '/api/v1/categories',
      body: {
        'kind': kind.name,
        'name': cleanName,
        'icon': iconKey,
        'color': _formatColorHex(colorValue),
      },
    );
    final created =
        _categoryFromDto(res['data'] as Map<String, dynamic>, actor.id);
    _upsertCategoryCache(created);
    return created;
  }

  @override
  Future<Category> updateCategory({
    required String categoryId,
    required String name,
    required String iconKey,
    required int colorValue,
  }) async {
    final actor = _requireActor();
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 40) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Category name must be 1–40 characters.',
        field: 'name',
      );
    }

    final res = await _client.patchJson(
      '/api/v1/categories/$categoryId',
      body: {
        'name': cleanName,
        'icon': iconKey,
        'color': _formatColorHex(colorValue),
      },
    );
    final updated =
        _categoryFromDto(res['data'] as Map<String, dynamic>, actor.id);
    _upsertCategoryCache(updated);
    return updated;
  }

  @override
  Future<Category> toggleArchiveCategory(
    String categoryId, {
    required bool archive,
  }) async {
    final actor = _requireActor();
    final res = await _client.postJson(
      '/api/v1/categories/$categoryId/archive',
      body: {'archived': archive},
    );
    final updated =
        _categoryFromDto(res['data'] as Map<String, dynamic>, actor.id);
    _upsertCategoryCache(updated);
    return updated;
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
    _requireActor();
    final q = search?.trim().toLowerCase() ?? '';
    final catNames = {for (final c in _categories) c.id: c.name.toLowerCase()};

    return _transactions.where((t) {
      if (t.isDeleted) return false;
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
    _requireActor();
    for (final t in _transactions) {
      if (t.id == id && !t.isDeleted) return t;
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
    final actor = _requireActor();
    if (amountPaise < Money.minPaise || amountPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount must be between ₹0.01 and ${Money.formatInr(Money.maxPaise)}.',
        field: 'amountPaise',
      );
    }
    CalendarDate.validate(txnDate, field: 'txnDate');

    final res = await _client.postJson(
      '/api/v1/personal/transactions',
      headers: {'Idempotency-Key': idempotencyKey},
      body: {
        'kind': kind.name,
        'amountPaise': amountPaise,
        'categoryId': categoryId,
        'txnDate': txnDate,
        'note': note.trim(),
      },
    );
    final created = _txFromDto(
      res['data'] as Map<String, dynamic>,
      actor.id,
      idempotencyKey: idempotencyKey,
    );
    _upsertTxCache(created);
    return created;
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
    final actor = _requireActor();
    if (amountPaise < Money.minPaise || amountPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount must be between ₹0.01 and ${Money.formatInr(Money.maxPaise)}.',
        field: 'amountPaise',
      );
    }
    CalendarDate.validate(txnDate, field: 'txnDate');

    final res = await _client.patchJson(
      '/api/v1/personal/transactions/$id',
      body: {
        'kind': kind.name,
        'amountPaise': amountPaise,
        'categoryId': categoryId,
        'txnDate': txnDate,
        'note': note.trim(),
      },
    );
    final updated = _txFromDto(res['data'] as Map<String, dynamic>, actor.id);
    _upsertTxCache(updated);
    return updated;
  }

  @override
  Future<void> softDeleteTransaction(String id) async {
    _requireActor();
    await _client.deleteJson('/api/v1/personal/transactions/$id');
    _transactions.removeWhere((t) => t.id == id);
    _persistCache();
  }

  @override
  Future<void> restoreTransaction(String id) async {
    final actor = _requireActor();
    final res = await _client.postJson('/api/v1/personal/transactions/$id/restore');
    final restored = _txFromDto(res['data'] as Map<String, dynamic>, actor.id);
    _upsertTxCache(restored);
  }

  void _upsertCategoryCache(Category cat) {
    final idx = _categories.indexWhere((c) => c.id == cat.id);
    if (idx >= 0) {
      _categories[idx] = cat;
    } else {
      _categories.add(cat);
    }
    _persistCache();
  }

  void _upsertTxCache(PersonalTransaction tx) {
    final idx = _transactions.indexWhere((t) => t.id == tx.id);
    if (idx >= 0) {
      _transactions[idx] = tx;
    } else {
      _transactions.insert(0, tx);
    }
    _persistCache();
  }

  static Category _categoryFromDto(Map<String, dynamic> json, String actorId) {
    final isSystem = (json['isSystem'] as bool?) ?? false;
    return Category(
      id: json['id'] as String,
      userId: isSystem ? null : actorId,
      kind: TransactionKind.values.byName(json['kind'] as String),
      name: json['name'] as String,
      iconKey: (json['icon'] as String?) ?? 'category',
      colorValue: _parseColorHex((json['color'] as String?) ?? '#6741C8'),
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 100,
      archivedAt: json['archivedAt'] != null
          ? DateTime.parse(json['archivedAt'] as String).toUtc()
          : null,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
    );
  }

  static PersonalTransaction _txFromDto(
    Map<String, dynamic> json,
    String actorId, {
    String idempotencyKey = '',
  }) {
    return PersonalTransaction(
      id: json['id'] as String,
      userId: actorId,
      kind: TransactionKind.values.byName(json['kind'] as String),
      amountPaise: (json['amountPaise'] as num).toInt(),
      categoryId: json['categoryId'] as String,
      txnDate: json['txnDate'] as String,
      note: (json['note'] as String?) ?? '',
      idempotencyKey: idempotencyKey,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deletedAt: json['deletedAt'] != null
          ? DateTime.parse(json['deletedAt'] as String).toUtc()
          : null,
    );
  }

  static int _parseColorHex(String hex) {
    final clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) return parsed;
    }
    return 0xFF6741C8;
  }

  static String _formatColorHex(int colorValue) {
    final rgb = (colorValue & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '#${rgb.toUpperCase()}';
  }
}
