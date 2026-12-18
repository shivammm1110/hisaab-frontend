enum AppThemePreference {
  light,
  dark,
  system;

  String get label => switch (this) {
        light => 'Light',
        dark => 'Dark',
        system => 'System',
      };
}

enum TransactionKind {
  expense,
  income;

  String get label => switch (this) {
        expense => 'Expense',
        income => 'Income',
      };
}

enum GroupType {
  trip('Trip', '✈️'),
  friends('Friends', '🎉'),
  family('Family', '🏡'),
  home('Home', '🛋️'),
  event('Event', '🎊'),
  other('Other', '✨');

  const GroupType(this.label, this.defaultEmoji);
  final String label;
  final String defaultEmoji;
}

enum GroupKind { group, direct }

enum GroupStatus { active, archived, deleted }

enum MemberRole {
  owner('Owner'),
  admin('Admin'),
  member('Member');

  const MemberRole(this.label);
  final String label;
}

enum MemberStatus { active, left, removed }

enum SplitType {
  equal('Equal'),
  exact('Exact'),
  percentage('Percent'),
  shares('Shares');

  const SplitType(this.label);
  final String label;
}

enum LoanDirection {
  lent('I lent'),
  borrowed('I borrowed');

  const LoanDirection(this.label);
  final String label;
}

enum NotificationType {
  expenseAdded,
  expenseUpdated,
  expenseDeleted,
  settlementRequest,
  settlementConfirmed,
  settlementRejected,
  settlementRecorded,
  settlementDeleted,
  memberJoined,
  memberRoleChanged,
  memberRemoved,
  ownershipTransferred,
  paymentReminder,
  guestLinked,
}

enum GroupActivityAction {
  groupCreated('Group'),
  groupUpdated('Group'),
  groupArchived('Group'),
  groupUnarchived('Group'),
  groupDeleted('Group'),
  expenseAdded('Expense'),
  expenseUpdated('Expense'),
  expenseDeleted('Expense'),
  settlementRequested('Settlement'),
  settlementConfirmed('Settlement'),
  settlementRejected('Settlement'),
  settlementRecorded('Settlement'),
  settlementDeleted('Settlement'),
  memberAdded('Member'),
  memberJoined('Member'),
  memberLeft('Member'),
  memberRemoved('Member'),
  memberRoleChanged('Member'),
  ownershipTransferred('Member'),
  inviteCreated('Invite'),
  inviteRevoked('Invite');

  const GroupActivityAction(this.filterGroup);
  final String filterGroup;
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    required this.emailVerified,
    required this.passwordHash,
    required this.timezone,
    required this.theme,
    required this.currency,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final String email;
  final String? phone;
  final bool emailVerified;
  final String passwordHash;
  final String timezone;
  final AppThemePreference theme;
  final String currency;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  UserProfile copyWith({
    String? name,
    String? email,
    String? phone,
    bool clearPhone = false,
    bool? emailVerified,
    String? passwordHash,
    String? timezone,
    AppThemePreference? theme,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return UserProfile(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: clearPhone ? null : (phone ?? this.phone),
      emailVerified: emailVerified ?? this.emailVerified,
      passwordHash: passwordHash ?? this.passwordHash,
      timezone: timezone ?? this.timezone,
      theme: theme ?? this.theme,
      currency: currency,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'emailVerified': emailVerified,
        'passwordHash': passwordHash,
        'timezone': timezone,
        'theme': theme.name,
        'currency': currency,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'] as String,
        name: json['name'] as String,
        email: json['email'] as String,
        phone: json['phone'] as String?,
        emailVerified: json['emailVerified'] as bool,
        passwordHash: json['passwordHash'] as String,
        timezone: (json['timezone'] as String?) ?? 'Asia/Kolkata',
        theme: AppThemePreference.values.byName((json['theme'] as String?) ?? 'light'),
        currency: (json['currency'] as String?) ?? 'INR',
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
        deletedAt: json['deletedAt'] != null
            ? DateTime.parse(json['deletedAt'] as String).toUtc()
            : null,
      );
}

class OtpChallenge {
  const OtpChallenge({
    required this.email,
    required this.purpose,
    required this.code,
    required this.expiresAt,
    required this.attempts,
    required this.lastSentAt,
  });

  final String email;
  final String purpose; // 'verify_email' | 'reset_password'
  final String code;
  final DateTime expiresAt;
  final int attempts;
  final DateTime lastSentAt;

  OtpChallenge copyWith({
    String? code,
    DateTime? expiresAt,
    int? attempts,
    DateTime? lastSentAt,
  }) =>
      OtpChallenge(
        email: email,
        purpose: purpose,
        code: code ?? this.code,
        expiresAt: expiresAt ?? this.expiresAt,
        attempts: attempts ?? this.attempts,
        lastSentAt: lastSentAt ?? this.lastSentAt,
      );

  Map<String, dynamic> toJson() => {
        'email': email,
        'purpose': purpose,
        'code': code,
        'expiresAt': expiresAt.toUtc().toIso8601String(),
        'attempts': attempts,
        'lastSentAt': lastSentAt.toUtc().toIso8601String(),
      };

  factory OtpChallenge.fromJson(Map<String, dynamic> json) => OtpChallenge(
        email: json['email'] as String,
        purpose: json['purpose'] as String,
        code: json['code'] as String,
        expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
        attempts: (json['attempts'] as num).toInt(),
        lastSentAt: DateTime.parse(json['lastSentAt'] as String).toUtc(),
      );
}

class AuthSessionInfo {
  const AuthSessionInfo({
    required this.id,
    required this.userId,
    required this.deviceLabel,
    required this.createdAt,
    required this.lastActiveAt,
    required this.isCurrent,
  });

  final String id;
  final String userId;
  final String deviceLabel;
  final DateTime createdAt;
  final DateTime lastActiveAt;
  final bool isCurrent;

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'deviceLabel': deviceLabel,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'lastActiveAt': lastActiveAt.toUtc().toIso8601String(),
        'isCurrent': isCurrent,
      };

  factory AuthSessionInfo.fromJson(Map<String, dynamic> json) => AuthSessionInfo(
        id: json['id'] as String,
        userId: json['userId'] as String,
        deviceLabel: json['deviceLabel'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        lastActiveAt: DateTime.parse(json['lastActiveAt'] as String).toUtc(),
        isCurrent: (json['isCurrent'] as bool?) ?? false,
      );
}

class Category {
  const Category({
    required this.id,
    required this.userId,
    required this.kind,
    required this.name,
    required this.iconKey,
    required this.colorValue,
    required this.sortOrder,
    required this.createdAt,
    this.archivedAt,
  });

  final String id;
  final String? userId; // null => system category
  final TransactionKind kind;
  final String name;
  final String iconKey;
  final int colorValue;
  final int sortOrder;
  final DateTime? archivedAt;
  final DateTime createdAt;

  bool get isSystem => userId == null;
  bool get isArchived => archivedAt != null;

  Category copyWith({
    String? name,
    String? iconKey,
    int? colorValue,
    int? sortOrder,
    DateTime? archivedAt,
    bool clearArchivedAt = false,
  }) =>
      Category(
        id: id,
        userId: userId,
        kind: kind,
        name: name ?? this.name,
        iconKey: iconKey ?? this.iconKey,
        colorValue: colorValue ?? this.colorValue,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
        archivedAt: clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'kind': kind.name,
        'name': name,
        'iconKey': iconKey,
        'colorValue': colorValue,
        'sortOrder': sortOrder,
        'archivedAt': archivedAt?.toUtc().toIso8601String(),
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: json['id'] as String,
        userId: json['userId'] as String?,
        kind: TransactionKind.values.byName(json['kind'] as String),
        name: json['name'] as String,
        iconKey: json['iconKey'] as String,
        colorValue: (json['colorValue'] as num).toInt(),
        sortOrder: (json['sortOrder'] as num).toInt(),
        archivedAt: json['archivedAt'] != null
            ? DateTime.parse(json['archivedAt'] as String).toUtc()
            : null,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      );
}

class PersonalTransaction {
  const PersonalTransaction({
    required this.id,
    required this.userId,
    required this.kind,
    required this.amountPaise,
    required this.categoryId,
    required this.txnDate,
    required this.note,
    required this.idempotencyKey,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String userId;
  final TransactionKind kind;
  final int amountPaise;
  final String categoryId;
  final String txnDate; // YYYY-MM-DD
  final String note;
  final String idempotencyKey;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  PersonalTransaction copyWith({
    TransactionKind? kind,
    int? amountPaise,
    String? categoryId,
    String? txnDate,
    String? note,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) =>
      PersonalTransaction(
        id: id,
        userId: userId,
        kind: kind ?? this.kind,
        amountPaise: amountPaise ?? this.amountPaise,
        categoryId: categoryId ?? this.categoryId,
        txnDate: txnDate ?? this.txnDate,
        note: note ?? this.note,
        idempotencyKey: idempotencyKey,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'kind': kind.name,
        'amountPaise': amountPaise,
        'categoryId': categoryId,
        'txnDate': txnDate,
        'note': note,
        'idempotencyKey': idempotencyKey,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
      };

  factory PersonalTransaction.fromJson(Map<String, dynamic> json) =>
      PersonalTransaction(
        id: json['id'] as String,
        userId: json['userId'] as String,
        kind: TransactionKind.values.byName(json['kind'] as String),
        amountPaise: (json['amountPaise'] as num).toInt(),
        categoryId: json['categoryId'] as String,
        txnDate: json['txnDate'] as String,
        note: (json['note'] as String?) ?? '',
        idempotencyKey: json['idempotencyKey'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
        deletedAt: json['deletedAt'] != null
            ? DateTime.parse(json['deletedAt'] as String).toUtc()
            : null,
      );
}

class Contact {
  const Contact({
    required this.id,
    required this.ownerId,
    required this.name,
    this.phone,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String ownerId;
  final String name;
  final String? phone;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Contact copyWith({
    String? name,
    String? phone,
    bool clearPhone = false,
    String? note,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) =>
      Contact(
        id: id,
        ownerId: ownerId,
        name: name ?? this.name,
        phone: clearPhone ? null : (phone ?? this.phone),
        note: note ?? this.note,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ownerId': ownerId,
        'name': name,
        'phone': phone,
        'note': note,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
      };

  factory Contact.fromJson(Map<String, dynamic> json) => Contact(
        id: json['id'] as String,
        ownerId: json['ownerId'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String?,
        note: (json['note'] as String?) ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
        deletedAt: json['deletedAt'] != null
            ? DateTime.parse(json['deletedAt'] as String).toUtc()
            : null,
      );
}

class Loan {
  const Loan({
    required this.id,
    required this.ownerId,
    required this.contactId,
    required this.direction,
    required this.principalPaise,
    required this.openedOn,
    this.dueOn,
    this.note = '',
    required this.idempotencyKey,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String ownerId;
  final String contactId;
  final LoanDirection direction;
  final int principalPaise;
  final String openedOn; // YYYY-MM-DD
  final String? dueOn; // YYYY-MM-DD
  final String note;
  final String idempotencyKey;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  Loan copyWith({
    LoanDirection? direction,
    int? principalPaise,
    String? openedOn,
    String? dueOn,
    bool clearDueOn = false,
    String? note,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) =>
      Loan(
        id: id,
        ownerId: ownerId,
        contactId: contactId,
        direction: direction ?? this.direction,
        principalPaise: principalPaise ?? this.principalPaise,
        openedOn: openedOn ?? this.openedOn,
        dueOn: clearDueOn ? null : (dueOn ?? this.dueOn),
        note: note ?? this.note,
        idempotencyKey: idempotencyKey,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ownerId': ownerId,
        'contactId': contactId,
        'direction': direction.name,
        'principalPaise': principalPaise,
        'openedOn': openedOn,
        'dueOn': dueOn,
        'note': note,
        'idempotencyKey': idempotencyKey,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
      };

  factory Loan.fromJson(Map<String, dynamic> json) => Loan(
        id: json['id'] as String,
        ownerId: json['ownerId'] as String,
        contactId: json['contactId'] as String,
        direction: LoanDirection.values.byName(json['direction'] as String),
        principalPaise: (json['principalPaise'] as num).toInt(),
        openedOn: json['openedOn'] as String,
        dueOn: json['dueOn'] as String?,
        note: (json['note'] as String?) ?? '',
        idempotencyKey: json['idempotencyKey'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
        deletedAt: json['deletedAt'] != null
            ? DateTime.parse(json['deletedAt'] as String).toUtc()
            : null,
      );
}

class LoanPayment {
  const LoanPayment({
    required this.id,
    required this.loanId,
    required this.amountPaise,
    required this.paidOn,
    this.note = '',
    required this.idempotencyKey,
    required this.createdAt,
    this.deletedAt,
  });

  final String id;
  final String loanId;
  final int amountPaise;
  final String paidOn; // YYYY-MM-DD
  final String note;
  final String idempotencyKey;
  final DateTime createdAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  LoanPayment copyWith({DateTime? deletedAt, bool clearDeletedAt = false}) =>
      LoanPayment(
        id: id,
        loanId: loanId,
        amountPaise: amountPaise,
        paidOn: paidOn,
        note: note,
        idempotencyKey: idempotencyKey,
        createdAt: createdAt,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'loanId': loanId,
        'amountPaise': amountPaise,
        'paidOn': paidOn,
        'note': note,
        'idempotencyKey': idempotencyKey,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
      };

  factory LoanPayment.fromJson(Map<String, dynamic> json) => LoanPayment(
        id: json['id'] as String,
        loanId: json['loanId'] as String,
        amountPaise: (json['amountPaise'] as num).toInt(),
        paidOn: json['paidOn'] as String,
        note: (json['note'] as String?) ?? '',
        idempotencyKey: json['idempotencyKey'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        deletedAt: json['deletedAt'] != null
            ? DateTime.parse(json['deletedAt'] as String).toUtc()
            : null,
      );
}

class Group {
  const Group({
    required this.id,
    required this.name,
    this.kind = GroupKind.group,
    required this.type,
    required this.emoji,
    this.description = '',
    this.currency = 'INR',
    required this.status,
    this.startsOn,
    this.endsOn,
    required this.createdById,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.deletedByName,
  });

  final String id;
  final String name;
  final GroupKind kind;
  final GroupType type;
  final String emoji;
  final String description;
  final String currency;
  final GroupStatus status;
  final String? startsOn; // YYYY-MM-DD
  final String? endsOn; // YYYY-MM-DD
  final String createdById;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? deletedByName;

  bool get isDirect => kind == GroupKind.direct;
  bool get isArchived => status == GroupStatus.archived;
  bool get isDeleted => status == GroupStatus.deleted || deletedAt != null;

  Group copyWith({
    String? name,
    GroupKind? kind,
    GroupType? type,
    String? emoji,
    String? description,
    GroupStatus? status,
    String? startsOn,
    bool clearStartsOn = false,
    String? endsOn,
    bool clearEndsOn = false,
    DateTime? updatedAt,
    DateTime? deletedAt,
    String? deletedByName,
  }) =>
      Group(
        id: id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        type: type ?? this.type,
        emoji: emoji ?? this.emoji,
        description: description ?? this.description,
        currency: currency,
        status: status ?? this.status,
        startsOn: clearStartsOn ? null : (startsOn ?? this.startsOn),
        endsOn: clearEndsOn ? null : (endsOn ?? this.endsOn),
        createdById: createdById,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
        deletedByName: deletedByName ?? this.deletedByName,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'name': name,
        'type': type.name,
        'emoji': emoji,
        'description': description,
        'currency': currency,
        'status': status.name,
        'startsOn': startsOn,
        'endsOn': endsOn,
        'createdById': createdById,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
        'deletedByName': deletedByName,
      };

  factory Group.fromJson(Map<String, dynamic> json) => Group(
        id: json['id'] as String,
        kind: GroupKind.values.asNameMap()[json['kind'] as String?] ??
            GroupKind.group,
        name: json['name'] as String,
        type: GroupType.values.byName(json['type'] as String),
        emoji: json['emoji'] as String,
        description: (json['description'] as String?) ?? '',
        currency: (json['currency'] as String?) ?? 'INR',
        status: GroupStatus.values.asNameMap()[json['status'] as String?] ??
            GroupStatus.active,
        startsOn: json['startsOn'] as String?,
        endsOn: json['endsOn'] as String?,
        createdById: json['createdById'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
        deletedAt: json['deletedAt'] != null
            ? DateTime.parse(json['deletedAt'] as String).toUtc()
            : null,
        deletedByName: json['deletedByName'] as String?,
      );
}

class GroupMember {
  const GroupMember({
    required this.id,
    required this.groupId,
    this.userId,
    this.guestUserId,
    this.guestPhone,
    this.guestPhoneMasked,
    this.isGuestFlag = false,
    this.customDisplayName,
    this.hasCustomName = false,
    this.placeholderName,
    required this.displayNameSnapshot,
    required this.role,
    required this.status,
    required this.joinedAt,
    this.leftAt,
    this.joinedViaInviteId,
    this.addedByUserId,
  });

  final String id;
  final String groupId;
  final String? userId; // null => guest or name-only placeholder
  final String? guestUserId;
  final String? guestPhone;
  final String? guestPhoneMasked;
  final bool isGuestFlag;
  final String? customDisplayName;
  final bool hasCustomName;
  final String? placeholderName;
  final String displayNameSnapshot;
  final MemberRole role;
  final MemberStatus status;
  final DateTime joinedAt;
  final DateTime? leftAt;
  final String? joinedViaInviteId;
  final String? addedByUserId;

  bool get isGuest =>
      userId == null &&
      (isGuestFlag ||
          guestUserId != null ||
          guestPhone != null ||
          guestPhoneMasked != null);
  bool get isPlaceholder => userId == null;
  bool get isActive => status == MemberStatus.active;

  String get displayName {
    final custom = customDisplayName?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return userId == null
        ? (placeholderName ?? displayNameSnapshot)
        : displayNameSnapshot;
  }

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  GroupMember copyWith({
    String? userId,
    bool clearUserId = false,
    String? guestUserId,
    bool clearGuestUserId = false,
    String? guestPhone,
    bool clearGuestPhone = false,
    String? guestPhoneMasked,
    bool? isGuestFlag,
    String? customDisplayName,
    bool clearCustomDisplayName = false,
    bool? hasCustomName,
    String? placeholderName,
    bool clearPlaceholderName = false,
    String? displayNameSnapshot,
    MemberRole? role,
    MemberStatus? status,
    DateTime? joinedAt,
    DateTime? leftAt,
    bool clearLeftAt = false,
    String? joinedViaInviteId,
  }) =>
      GroupMember(
        id: id,
        groupId: groupId,
        userId: clearUserId ? null : (userId ?? this.userId),
        guestUserId: clearGuestUserId ? null : (guestUserId ?? this.guestUserId),
        guestPhone: clearGuestPhone ? null : (guestPhone ?? this.guestPhone),
        guestPhoneMasked: guestPhoneMasked ?? this.guestPhoneMasked,
        isGuestFlag: isGuestFlag ?? this.isGuestFlag,
        customDisplayName: clearCustomDisplayName
            ? null
            : (customDisplayName ?? this.customDisplayName),
        hasCustomName: hasCustomName ?? this.hasCustomName,
        placeholderName:
            clearPlaceholderName ? null : (placeholderName ?? this.placeholderName),
        displayNameSnapshot: displayNameSnapshot ?? this.displayNameSnapshot,
        role: role ?? this.role,
        status: status ?? this.status,
        joinedAt: joinedAt ?? this.joinedAt,
        leftAt: clearLeftAt ? null : (leftAt ?? this.leftAt),
        joinedViaInviteId: joinedViaInviteId ?? this.joinedViaInviteId,
        addedByUserId: addedByUserId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'userId': userId,
        'guestUserId': guestUserId,
        'guestPhone': guestPhone,
        'guestPhoneMasked': guestPhoneMasked,
        'isGuest': isGuest,
        'customDisplayName': customDisplayName,
        'hasCustomName': hasCustomName,
        'placeholderName': placeholderName,
        'displayNameSnapshot': displayNameSnapshot,
        'role': role.name,
        'status': status.name,
        'joinedAt': joinedAt.toUtc().toIso8601String(),
        'leftAt': leftAt?.toUtc().toIso8601String(),
        'joinedViaInviteId': joinedViaInviteId,
        'addedByUserId': addedByUserId,
      };

  factory GroupMember.fromJson(Map<String, dynamic> json) => GroupMember(
        id: json['id'] as String,
        groupId: json['groupId'] as String,
        userId: json['userId'] as String?,
        guestUserId: json['guestUserId'] as String?,
        guestPhone: json['guestPhone'] as String?,
        guestPhoneMasked: json['guestPhoneMasked'] as String?,
        isGuestFlag: (json['isGuest'] as bool?) ?? false,
        customDisplayName: json['customDisplayName'] as String?,
        hasCustomName: (json['hasCustomName'] as bool?) ?? false,
        placeholderName: json['placeholderName'] as String?,
        displayNameSnapshot: (json['displayNameSnapshot'] as String?) ??
            (json['placeholderName'] as String?) ??
            'Member',
        role: MemberRole.values.byName(json['role'] as String),
        status: MemberStatus.values.byName(json['status'] as String),
        joinedAt: DateTime.parse(json['joinedAt'] as String).toUtc(),
        leftAt: json['leftAt'] != null
            ? DateTime.parse(json['leftAt'] as String).toUtc()
            : null,
        joinedViaInviteId: json['joinedViaInviteId'] as String?,
        addedByUserId: json['addedByUserId'] as String?,
      );
}

class GroupInvite {
  const GroupInvite({
    required this.id,
    required this.groupId,
    required this.tokenHash,
    required this.createdById,
    this.claimMemberId,
    required this.expiresAt,
    this.maxUses,
    required this.useCount,
    this.revokedAt,
    required this.createdAt,
  });

  final String id;
  final String groupId;
  final String tokenHash;
  final String createdById;
  final String? claimMemberId;
  final DateTime expiresAt;
  final int? maxUses;
  final int useCount;
  final DateTime? revokedAt;
  final DateTime createdAt;

  bool isExpiredAt(DateTime now) => now.isAfter(expiresAt);
  bool get isRevoked => revokedAt != null;
  bool get isUsedUp => maxUses != null && useCount >= maxUses!;
  bool isUsableAt(DateTime now) => !isRevoked && !isExpiredAt(now) && !isUsedUp;

  GroupInvite copyWith({
    int? useCount,
    DateTime? revokedAt,
  }) =>
      GroupInvite(
        id: id,
        groupId: groupId,
        tokenHash: tokenHash,
        createdById: createdById,
        claimMemberId: claimMemberId,
        expiresAt: expiresAt,
        maxUses: maxUses,
        useCount: useCount ?? this.useCount,
        revokedAt: revokedAt ?? this.revokedAt,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'tokenHash': tokenHash,
        'createdById': createdById,
        'claimMemberId': claimMemberId,
        'expiresAt': expiresAt.toUtc().toIso8601String(),
        'maxUses': maxUses,
        'useCount': useCount,
        'revokedAt': revokedAt?.toUtc().toIso8601String(),
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory GroupInvite.fromJson(Map<String, dynamic> json) => GroupInvite(
        id: json['id'] as String,
        groupId: json['groupId'] as String,
        tokenHash: json['tokenHash'] as String,
        createdById: json['createdById'] as String,
        claimMemberId: json['claimMemberId'] as String?,
        expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
        maxUses: (json['maxUses'] as num?)?.toInt(),
        useCount: (json['useCount'] as num).toInt(),
        revokedAt: json['revokedAt'] != null
            ? DateTime.parse(json['revokedAt'] as String).toUtc()
            : null,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      );
}

class ExpensePayer {
  const ExpensePayer({
    required this.memberId,
    required this.paidPaise,
  });

  final String memberId;
  final int paidPaise;

  Map<String, dynamic> toJson() => {
        'memberId': memberId,
        'paidPaise': paidPaise,
      };

  factory ExpensePayer.fromJson(Map<String, dynamic> json) => ExpensePayer(
        memberId: json['memberId'] as String,
        paidPaise: (json['paidPaise'] as num).toInt(),
      );
}

class ExpenseSplit {
  const ExpenseSplit({
    required this.memberId,
    required this.owedPaise,
    this.shares,
    this.percentBp,
  });

  final String memberId;
  final int owedPaise;
  final int? shares;
  final int? percentBp; // basis points: 100% = 10,000

  Map<String, dynamic> toJson() => {
        'memberId': memberId,
        'owedPaise': owedPaise,
        if (shares != null) 'shares': shares,
        if (percentBp != null) 'percentBp': percentBp,
      };

  factory ExpenseSplit.fromJson(Map<String, dynamic> json) => ExpenseSplit(
        memberId: json['memberId'] as String,
        owedPaise: (json['owedPaise'] as num).toInt(),
        shares: (json['shares'] as num?)?.toInt(),
        percentBp: (json['percentBp'] as num?)?.toInt(),
      );
}

class ExpenseFieldChange {
  const ExpenseFieldChange({
    required this.field,
    required this.label,
    required this.fromValue,
    required this.toValue,
  });

  final String field;
  final String label;
  final String fromValue;
  final String toValue;

  Map<String, dynamic> toJson() => {
        'field': field,
        'label': label,
        'fromValue': fromValue,
        'toValue': toValue,
      };

  factory ExpenseFieldChange.fromJson(Map<String, dynamic> json) =>
      ExpenseFieldChange(
        field: (json['field'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        fromValue: (json['fromValue'] as String?) ?? '',
        toValue: (json['toValue'] as String?) ?? '',
      );
}

class ExpenseEditEntry {
  const ExpenseEditEntry({
    required this.version,
    required this.editedByMemberId,
    required this.editedByName,
    required this.editedAt,
    required this.changes,
  });

  final int version;
  final String editedByMemberId;
  final String editedByName;
  final DateTime editedAt;
  final List<ExpenseFieldChange> changes;

  Map<String, dynamic> toJson() => {
        'version': version,
        'editedByMemberId': editedByMemberId,
        'editedByName': editedByName,
        'editedAt': editedAt.toUtc().toIso8601String(),
        'changes': changes.map((c) => c.toJson()).toList(),
      };

  factory ExpenseEditEntry.fromJson(Map<String, dynamic> json) =>
      ExpenseEditEntry(
        version: (json['version'] as num?)?.toInt() ?? 1,
        editedByMemberId: (json['editedByMemberId'] as String?) ?? '',
        editedByName: (json['editedByName'] as String?) ?? 'Member',
        editedAt: DateTime.parse(json['editedAt'] as String).toUtc(),
        changes: (json['changes'] as List? ?? const [])
            .map(
              (c) => ExpenseFieldChange.fromJson(
                Map<String, dynamic>.from(c as Map),
              ),
            )
            .toList(),
      );
}

class Expense {
  const Expense({
    required this.id,
    required this.groupId,
    required this.title,
    required this.totalPaise,
    required this.splitType,
    required this.categoryId,
    required this.expenseDate,
    this.note = '',
    required this.createdById,
    this.updatedById,
    required this.version,
    required this.idempotencyKey,
    required this.payers,
    required this.splits,
    this.editHistory = const [],
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String groupId;
  final String title;
  final int totalPaise;
  final SplitType splitType;
  final String categoryId;
  final String expenseDate; // YYYY-MM-DD
  final String note;
  final String createdById; // GroupMember.id
  final String? updatedById; // GroupMember.id
  final int version;
  final String idempotencyKey;
  final List<ExpensePayer> payers;
  final List<ExpenseSplit> splits;
  final List<ExpenseEditEntry> editHistory;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
  int get editCount =>
      editHistory.isNotEmpty ? editHistory.length : (version > 1 ? version - 1 : 0);

  List<({String memberId, String name, int count})> get editorEditCounts {
    final counts = <String, ({String name, int count})>{};
    for (final entry in editHistory) {
      final prev = counts[entry.editedByMemberId];
      counts[entry.editedByMemberId] = (
        name: entry.editedByName,
        count: (prev?.count ?? 0) + 1,
      );
    }
    final list = counts.entries
        .map(
          (e) => (
            memberId: e.key,
            name: e.value.name,
            count: e.value.count,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.count.compareTo(a.count);
        return cmp != 0 ? cmp : a.name.compareTo(b.name);
      });
    return list;
  }

  Expense copyWith({
    String? title,
    int? totalPaise,
    SplitType? splitType,
    String? categoryId,
    String? expenseDate,
    String? note,
    String? updatedById,
    int? version,
    List<ExpensePayer>? payers,
    List<ExpenseSplit>? splits,
    List<ExpenseEditEntry>? editHistory,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) =>
      Expense(
        id: id,
        groupId: groupId,
        title: title ?? this.title,
        totalPaise: totalPaise ?? this.totalPaise,
        splitType: splitType ?? this.splitType,
        categoryId: categoryId ?? this.categoryId,
        expenseDate: expenseDate ?? this.expenseDate,
        note: note ?? this.note,
        createdById: createdById,
        updatedById: updatedById ?? this.updatedById,
        version: version ?? this.version,
        idempotencyKey: idempotencyKey,
        payers: payers ?? this.payers,
        splits: splits ?? this.splits,
        editHistory: editHistory ?? this.editHistory,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'title': title,
        'totalPaise': totalPaise,
        'splitType': splitType.name,
        'categoryId': categoryId,
        'expenseDate': expenseDate,
        'note': note,
        'createdById': createdById,
        'updatedById': updatedById,
        'version': version,
        'idempotencyKey': idempotencyKey,
        'payers': payers.map((p) => p.toJson()).toList(),
        'splits': splits.map((s) => s.toJson()).toList(),
        'editHistory': editHistory.map((e) => e.toJson()).toList(),
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
      };

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
        id: json['id'] as String,
        groupId: json['groupId'] as String,
        title: json['title'] as String,
        totalPaise: (json['totalPaise'] as num).toInt(),
        splitType: SplitType.values.byName(json['splitType'] as String),
        categoryId: json['categoryId'] as String,
        expenseDate: json['expenseDate'] as String,
        note: (json['note'] as String?) ?? '',
        createdById: json['createdById'] as String,
        updatedById: json['updatedById'] as String?,
        version: (json['version'] as num).toInt(),
        idempotencyKey: json['idempotencyKey'] as String,
        payers: (json['payers'] as List)
            .map((e) => ExpensePayer.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        splits: (json['splits'] as List)
            .map((e) => ExpenseSplit.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        editHistory: (json['editHistory'] as List? ?? const [])
            .map(
              (e) => ExpenseEditEntry.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
        deletedAt: json['deletedAt'] != null
            ? DateTime.parse(json['deletedAt'] as String).toUtc()
            : null,
      );
}

enum SettlementStatus {
  pending('Pending'),
  completed('Completed'),
  rejected('Rejected');

  const SettlementStatus(this.label);
  final String label;
}

class Settlement {
  const Settlement({
    required this.id,
    required this.groupId,
    required this.fromMemberId,
    required this.toMemberId,
    this.fromUserId,
    this.toUserId,
    required this.amountPaise,
    this.note = '',
    this.rejectionReason,
    required this.settledOn,
    this.status = SettlementStatus.completed,
    this.requestedByMemberId,
    this.respondedByMemberId,
    this.respondedAt,
    required this.createdById,
    required this.idempotencyKey,
    required this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String groupId;
  final String fromMemberId;
  final String toMemberId;
  final String? fromUserId;
  final String? toUserId;
  final int amountPaise;
  final String note;
  final String? rejectionReason;
  final String settledOn; // YYYY-MM-DD
  final SettlementStatus status;
  final String? requestedByMemberId;
  final String? respondedByMemberId;
  final DateTime? respondedAt;
  final String createdById; // GroupMember.id
  final String idempotencyKey;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
  bool get isPending => !isDeleted && status == SettlementStatus.pending;
  bool get isCompleted => !isDeleted && status == SettlementStatus.completed;
  bool get isRejected => !isDeleted && status == SettlementStatus.rejected;
  String get effectiveRequestedByMemberId => requestedByMemberId ?? createdById;

  Settlement copyWith({
    String? fromMemberId,
    String? toMemberId,
    String? fromUserId,
    String? toUserId,
    SettlementStatus? status,
    String? rejectionReason,
    bool clearRejectionReason = false,
    String? requestedByMemberId,
    String? respondedByMemberId,
    DateTime? respondedAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) =>
      Settlement(
        id: id,
        groupId: groupId,
        fromMemberId: fromMemberId ?? this.fromMemberId,
        toMemberId: toMemberId ?? this.toMemberId,
        fromUserId: fromUserId ?? this.fromUserId,
        toUserId: toUserId ?? this.toUserId,
        amountPaise: amountPaise,
        note: note,
        rejectionReason: clearRejectionReason
            ? null
            : (rejectionReason ?? this.rejectionReason),
        settledOn: settledOn,
        status: status ?? this.status,
        requestedByMemberId: requestedByMemberId ?? this.requestedByMemberId,
        respondedByMemberId: respondedByMemberId ?? this.respondedByMemberId,
        respondedAt: respondedAt ?? this.respondedAt,
        createdById: createdById,
        idempotencyKey: idempotencyKey,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'fromMemberId': fromMemberId,
        'toMemberId': toMemberId,
        'fromUserId': fromUserId,
        'toUserId': toUserId,
        'amountPaise': amountPaise,
        'note': note,
        'rejectionReason': rejectionReason,
        'settledOn': settledOn,
        'status': status.name,
        'requestedByMemberId': effectiveRequestedByMemberId,
        'respondedByMemberId': respondedByMemberId,
        'respondedAt': respondedAt?.toUtc().toIso8601String(),
        'createdById': createdById,
        'idempotencyKey': idempotencyKey,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': (updatedAt ?? respondedAt ?? createdAt)
            .toUtc()
            .toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
      };

  static SettlementStatus parseStatus(Object? raw) {
    if (raw is String) {
      for (final val in SettlementStatus.values) {
        if (val.name == raw) return val;
      }
    }
    return SettlementStatus.completed;
  }

  factory Settlement.fromJson(Map<String, dynamic> json) => Settlement(
        id: json['id'] as String,
        groupId: json['groupId'] as String,
        fromMemberId: json['fromMemberId'] as String,
        toMemberId: json['toMemberId'] as String,
        fromUserId: json['fromUserId'] as String?,
        toUserId: json['toUserId'] as String?,
        amountPaise: (json['amountPaise'] as num).toInt(),
        note: (json['note'] as String?) ?? '',
        rejectionReason: json['rejectionReason'] as String?,
        settledOn: json['settledOn'] as String,
        status: parseStatus(json['status']),
        requestedByMemberId: json['requestedByMemberId'] as String?,
        respondedByMemberId: json['respondedByMemberId'] as String?,
        respondedAt: json['respondedAt'] != null
            ? DateTime.parse(json['respondedAt'] as String).toUtc()
            : null,
        createdById: json['createdById'] as String,
        idempotencyKey: (json['idempotencyKey'] as String?) ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: json['updatedAt'] != null
            ? DateTime.parse(json['updatedAt'] as String).toUtc()
            : null,
        deletedAt: json['deletedAt'] != null
            ? DateTime.parse(json['deletedAt'] as String).toUtc()
            : null,
      );
}

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    this.groupId,
    this.entityType,
    this.entityId,
    this.metadata,
    this.readAt,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final NotificationType type;
  final String title;
  final String body;
  final String? groupId;
  final String? entityType; // 'expense' | 'balances' | 'members' | 'settlement'
  final String? entityId;
  final Map<String, dynamic>? metadata;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get isUnread => readAt == null;

  NotificationItem copyWith({
    DateTime? readAt,
    Map<String, dynamic>? metadata,
  }) =>
      NotificationItem(
        id: id,
        userId: userId,
        type: type,
        title: title,
        body: body,
        groupId: groupId,
        entityType: entityType,
        entityId: entityId,
        metadata: metadata ?? this.metadata,
        readAt: readAt ?? this.readAt,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'type': type.name,
        'title': title,
        'body': body,
        'groupId': groupId,
        'entityType': entityType,
        'entityId': entityId,
        'metadata': metadata,
        'readAt': readAt?.toUtc().toIso8601String(),
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory NotificationItem.fromJson(Map<String, dynamic> json) => NotificationItem(
        id: json['id'] as String,
        userId: json['userId'] as String,
        type: NotificationType.values.asNameMap()[json['type'] as String?] ??
            NotificationType.expenseAdded,
        title: json['title'] as String,
        body: json['body'] as String,
        groupId: json['groupId'] as String?,
        entityType: json['entityType'] as String?,
        entityId: json['entityId'] as String?,
        metadata: json['metadata'] is Map
            ? Map<String, dynamic>.from(json['metadata'] as Map)
            : null,
        readAt: json['readAt'] != null
            ? DateTime.parse(json['readAt'] as String).toUtc()
            : null,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      );
}

class GroupActivity {
  const GroupActivity({
    required this.id,
    required this.groupId,
    required this.actorMemberId,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.summary,
    this.metadata,
    required this.createdAt,
  });

  final String id;
  final String groupId;
  final String actorMemberId;
  final GroupActivityAction action;
  final String entityType; // 'group' | 'expense' | 'settlement' | 'member' | 'invite'
  final String entityId;
  final String summary;
  final Map<String, dynamic>? metadata;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'actorMemberId': actorMemberId,
        'action': action.name,
        'entityType': entityType,
        'entityId': entityId,
        'summary': summary,
        'metadata': metadata,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory GroupActivity.fromJson(Map<String, dynamic> json) => GroupActivity(
        id: json['id'] as String,
        groupId: json['groupId'] as String,
        actorMemberId: json['actorMemberId'] as String,
        action: GroupActivityAction.values.asNameMap()[json['action'] as String?] ??
            GroupActivityAction.groupUpdated,
        entityType: json['entityType'] as String,
        entityId: json['entityId'] as String,
        summary: json['summary'] as String,
        metadata: json['metadata'] is Map
            ? Map<String, dynamic>.from(json['metadata'] as Map)
            : null,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      );
}

class IdempotencyRecord {
  const IdempotencyRecord({
    required this.scope,
    required this.key,
    required this.requestHash,
    required this.resourceId,
    required this.createdAt,
  });

  final String scope;
  final String key;
  final String requestHash;
  final String resourceId;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'scope': scope,
        'key': key,
        'requestHash': requestHash,
        'resourceId': resourceId,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory IdempotencyRecord.fromJson(Map<String, dynamic> json) => IdempotencyRecord(
        scope: json['scope'] as String,
        key: json['key'] as String,
        requestHash: json['requestHash'] as String,
        resourceId: json['resourceId'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      );
}

class GuestUser {
  const GuestUser({
    required this.id,
    required this.phone,
    required this.defaultName,
    this.linkedUserId,
    this.linkedAt,
    required this.createdByUserId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String phone;
  final String defaultName;
  final String? linkedUserId;
  final DateTime? linkedAt;
  final String createdByUserId;
  final DateTime createdAt;
  final DateTime updatedAt;

  GuestUser copyWith({
    String? linkedUserId,
    DateTime? linkedAt,
    DateTime? updatedAt,
  }) =>
      GuestUser(
        id: id,
        phone: phone,
        defaultName: defaultName,
        linkedUserId: linkedUserId ?? this.linkedUserId,
        linkedAt: linkedAt ?? this.linkedAt,
        createdByUserId: createdByUserId,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'defaultName': defaultName,
        'linkedUserId': linkedUserId,
        'linkedAt': linkedAt?.toUtc().toIso8601String(),
        'createdByUserId': createdByUserId,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  factory GuestUser.fromJson(Map<String, dynamic> json) => GuestUser(
        id: json['id'] as String,
        phone: json['phone'] as String,
        defaultName: json['defaultName'] as String,
        linkedUserId: json['linkedUserId'] as String?,
        linkedAt: json['linkedAt'] != null
            ? DateTime.parse(json['linkedAt'] as String).toUtc()
            : null,
        createdByUserId: json['createdByUserId'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      );
}

class UserContact {
  const UserContact({
    required this.id,
    required this.ownerUserId,
    this.targetPhone,
    this.targetGuestId,
    this.targetUserId,
    required this.customName,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerUserId;
  final String? targetPhone;
  final String? targetGuestId;
  final String? targetUserId;
  final String customName;
  final DateTime createdAt;
  final DateTime updatedAt;

  UserContact copyWith({
    String? targetPhone,
    String? targetGuestId,
    String? targetUserId,
    String? customName,
    DateTime? updatedAt,
  }) =>
      UserContact(
        id: id,
        ownerUserId: ownerUserId,
        targetPhone: targetPhone ?? this.targetPhone,
        targetGuestId: targetGuestId ?? this.targetGuestId,
        targetUserId: targetUserId ?? this.targetUserId,
        customName: customName ?? this.customName,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ownerUserId': ownerUserId,
        'targetPhone': targetPhone,
        'targetGuestId': targetGuestId,
        'targetUserId': targetUserId,
        'customName': customName,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  factory UserContact.fromJson(Map<String, dynamic> json) => UserContact(
        id: json['id'] as String,
        ownerUserId: json['ownerUserId'] as String,
        targetPhone: json['targetPhone'] as String?,
        targetGuestId: json['targetGuestId'] as String?,
        targetUserId: json['targetUserId'] as String?,
        customName: json['customName'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      );
}
