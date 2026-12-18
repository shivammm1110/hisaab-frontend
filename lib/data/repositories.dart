import '../domain/balance_calculator.dart';
import '../domain/loan_calculator.dart';
import '../domain/models.dart';
import '../domain/settlement_planner.dart';
import '../domain/split_calculator.dart';

class FoundUserSummary {
  const FoundUserSummary({
    required this.id,
    required this.name,
    this.isSelf = false,
    this.savedContactName,
  });

  final String id;
  final String name;
  final bool isSelf;
  final String? savedContactName;
}

class FoundGuestSummary {
  const FoundGuestSummary({
    required this.id,
    required this.defaultName,
    required this.phoneMasked,
  });

  final String id;
  final String defaultName;
  final String phoneMasked;
}

class PhoneLookupResult {
  const PhoneLookupResult({
    this.user,
    this.guest,
    this.savedContactName,
  });

  final FoundUserSummary? user;
  final FoundGuestSummary? guest;
  final String? savedContactName;

  bool get isFound => user != null || guest != null;
}

class GuestMemberInput {
  const GuestMemberInput({
    required this.name,
    required this.phone,
  });

  final String name;
  final String phone;
}

class AuthResult {
  const AuthResult({
    required this.user,
    this.simulatedOtpCode,
    this.joinedGroupId,
  });

  final UserProfile user;
  final String? simulatedOtpCode;
  final String? joinedGroupId;
}

class InvitePreview {
  const InvitePreview({
    required this.inviteId,
    required this.groupId,
    required this.groupName,
    required this.groupEmoji,
    required this.inviterName,
    required this.activeMemberCount,
    required this.expiresAt,
    required this.isExpired,
    required this.isRevoked,
    required this.isUsedUp,
    required this.isAlreadyMember,
    this.claimMemberName,
    this.unclaimedPlaceholders = const [],
  });

  final String inviteId;
  final String groupId;
  final String groupName;
  final String groupEmoji;
  final String inviterName;
  final int activeMemberCount;
  final DateTime expiresAt;
  final bool isExpired;
  final bool isRevoked;
  final bool isUsedUp;
  final bool isAlreadyMember;
  final String? claimMemberName;
  final List<GroupMember> unclaimedPlaceholders;

  bool get isUsable => !isExpired && !isRevoked && !isUsedUp;
}

class CreatedInviteResult {
  const CreatedInviteResult({
    required this.invite,
    required this.rawToken,
  });

  final GroupInvite invite;
  final String rawToken;
}

class GroupListItem {
  const GroupListItem({
    required this.group,
    required this.callerMember,
    required this.members,
    required this.totalSpentPaise,
    required this.callerNetPaise,
    this.latestExpenseTitle,
    this.latestActivityAt,
  });

  final Group group;
  final GroupMember callerMember;
  final List<GroupMember> members;
  final int totalSpentPaise;
  final int callerNetPaise;
  final String? latestExpenseTitle;
  final DateTime? latestActivityAt;

  GroupMember? get peerMember {
    for (final m in members) {
      if (m.id != callerMember.id && m.isActive) return m;
    }
    for (final m in members) {
      if (m.id != callerMember.id) return m;
    }
    return null;
  }

  int get activeMemberCount => members.where((m) => m.isActive).length;
  bool get isOneToOne => group.isDirect || activeMemberCount == 2;

  String get displayTitle =>
      group.isDirect ? (peerMember?.displayName ?? group.name) : group.name;

  String get peerInitials => peerMember?.initials ?? group.emoji;

  DateTime get effectiveActivityAt => latestActivityAt ?? group.updatedAt;
}

class GroupDetailData {
  const GroupDetailData({
    required this.group,
    required this.callerMember,
    required this.members,
    required this.expenses,
    required this.settlements,
    required this.balances,
    required this.settlementPlan,
    required this.invites,
    required this.activities,
  });

  final Group group;
  final GroupMember callerMember;
  final List<GroupMember> members;
  final List<Expense> expenses;
  final List<Settlement> settlements;
  final GroupBalancesSummary balances;
  final List<SettlementSuggestion> settlementPlan;
  final List<GroupInvite> invites;
  final List<GroupActivity> activities;

  GroupMember? get peerMember {
    for (final m in members) {
      if (m.id != callerMember.id && m.isActive) return m;
    }
    for (final m in members) {
      if (m.id != callerMember.id) return m;
    }
    return null;
  }

  int get activeMemberCount => members.where((m) => m.isActive).length;
  bool get isOneToOne => group.isDirect || activeMemberCount == 2;

  List<Settlement> get pendingRequestsForCaller => settlements
      .where(
        (s) =>
            s.isPending &&
            s.toMemberId == callerMember.id &&
            s.effectiveRequestedByMemberId != callerMember.id,
      )
      .toList();

  String get displayTitle =>
      group.isDirect ? (peerMember?.displayName ?? group.name) : group.name;

  String get peerInitials => peerMember?.initials ?? group.emoji;
}

class PersonalMonthSummary {
  const PersonalMonthSummary({
    required this.monthKey,
    required this.incomePaise,
    required this.expensePaise,
    required this.netPaise,
  });

  final String monthKey;
  final int incomePaise;
  final int expensePaise;
  final int netPaise;
}

class CategorySpendSlice {
  const CategorySpendSlice({
    required this.category,
    required this.amountPaise,
    required this.percentage,
  });

  final Category category;
  final int amountPaise;
  final double percentage;
}

class DailySpendPoint {
  const DailySpendPoint({
    required this.dateYmd,
    required this.expensePaise,
    required this.incomePaise,
  });

  final String dateYmd;
  final int expensePaise;
  final int incomePaise;
}

class PersonalReportData {
  const PersonalReportData({
    required this.startYmd,
    required this.endYmd,
    required this.totalIncomePaise,
    required this.totalExpensePaise,
    required this.netPaise,
    required this.categorySlices,
    required this.monthlyTrend,
    required this.dailySeries,
  });

  final String startYmd;
  final String endYmd;
  final int totalIncomePaise;
  final int totalExpensePaise;
  final int netPaise;
  final List<CategorySpendSlice> categorySlices;
  final List<PersonalMonthSummary> monthlyTrend;
  final List<DailySpendPoint> dailySeries;
}

class GroupReportData {
  const GroupReportData({
    required this.groupId,
    required this.startYmd,
    required this.endYmd,
    required this.totalSpentPaise,
    required this.categorySlices,
    required this.memberBalances,
    required this.dailySpend,
  });

  final String groupId;
  final String startYmd;
  final String endYmd;
  final int totalSpentPaise;
  final List<CategorySpendSlice> categorySlices;
  final List<MemberBalance> memberBalances;
  final List<DailySpendPoint> dailySpend;
}

class DashboardData {
  const DashboardData({
    required this.monthSummary,
    required this.youAreOwedGroupsPaise,
    required this.youOweGroupsPaise,
    required this.loansToReceivePaise,
    required this.loansToPayPaise,
    required this.overdueLoanCount,
    required this.categorySlices,
    required this.sixMonthTrend,
    required this.recentTransactions,
    this.recentGroupActivities = const [],
    required this.topGroups,
    required this.overdueLoans,
    required this.isCompletelyEmpty,
  });

  final PersonalMonthSummary monthSummary;
  final int youAreOwedGroupsPaise;
  final int youOweGroupsPaise;
  final int loansToReceivePaise;
  final int loansToPayPaise;
  final int overdueLoanCount;
  final List<CategorySpendSlice> categorySlices;
  final List<PersonalMonthSummary> sixMonthTrend;
  final List<PersonalTransaction> recentTransactions;
  final List<GroupActivity> recentGroupActivities;
  final List<GroupListItem> topGroups;
  final List<LoanSummary> overdueLoans;
  final bool isCompletelyEmpty;

  int get totalOwedToYouPaise => youAreOwedGroupsPaise + loansToReceivePaise;
  int get totalYouOwePaise => youOweGroupsPaise + loansToPayPaise;
}

abstract interface class AuthRepository {
  UserProfile? get currentUser;
  String? get pendingInviteToken;
  void setPendingInviteToken(String? token);

  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  });

  Future<AuthResult> verifyEmail({
    required String email,
    required String code,
  });

  Future<String?> resendVerificationCode(String email);

  Future<AuthResult> login({
    required String email,
    required String password,
  });

  Future<UserProfile> loginDemoAccount();

  Future<String?> requestPasswordReset(String email);

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  Future<UserProfile> updateProfile({required String name, String? phone});

  Future<UserProfile> updatePreferences({
    AppThemePreference? theme,
    String? timezone,
  });

  List<AuthSessionInfo> listSessions();
  Future<void> refresh();
  Future<void> revokeOtherSessions();
  Future<void> logout();

  Future<void> deleteAccount({required String password});
}

abstract interface class PersonalRepository {
  List<Category> listCategories({TransactionKind? kind, bool includeArchived = false});

  Future<Category> createCategory({
    required TransactionKind kind,
    required String name,
    required String iconKey,
    required int colorValue,
  });

  Future<Category> updateCategory({
    required String categoryId,
    required String name,
    required String iconKey,
    required int colorValue,
  });

  Future<Category> toggleArchiveCategory(String categoryId, {required bool archive});

  List<PersonalTransaction> listTransactions({
    String? monthKey,
    String? search,
    TransactionKind? kind,
    String? categoryId,
    String? startYmd,
    String? endYmd,
  });

  PersonalTransaction? getTransaction(String id);

  PersonalMonthSummary getMonthSummary(String monthKey);

  Future<PersonalTransaction> createTransaction({
    required TransactionKind kind,
    required int amountPaise,
    required String categoryId,
    required String txnDate,
    required String note,
    required String idempotencyKey,
  });

  Future<PersonalTransaction> updateTransaction({
    required String id,
    required TransactionKind kind,
    required int amountPaise,
    required String categoryId,
    required String txnDate,
    required String note,
  });

  Future<void> softDeleteTransaction(String id);
  Future<void> restoreTransaction(String id);
  Future<void> refresh();
}

abstract interface class LoanRepository {
  List<Contact> listContacts({String? search});
  Contact? getContact(String contactId);

  Future<Contact> createContact({
    required String name,
    String? phone,
    String note = '',
  });

  Future<Contact> updateContact({
    required String contactId,
    required String name,
    String? phone,
    String note = '',
  });

  Future<void> deleteContact(String contactId);

  List<ContactLoanSummary> listContactSummaries({
    LoanDirection? filterDirection,
    String? search,
  });

  LoansOverviewTotals getOverviewTotals();
  ContactLoanSummary getContactLedger(String contactId);
  LoanSummary getLoanDetail(String loanId);
  List<LoanPayment> listLoanPayments(String loanId);

  Future<Loan> createLoan({
    required String contactId,
    required LoanDirection direction,
    required int principalPaise,
    required String openedOn,
    String? dueOn,
    String note = '',
    required String idempotencyKey,
  });

  Future<Loan> updateLoan({
    required String loanId,
    required LoanDirection direction,
    required int principalPaise,
    required String openedOn,
    String? dueOn,
    String note = '',
  });

  Future<void> deleteLoan(String loanId);

  Future<LoanPayment> recordRepayment({
    required String loanId,
    required int amountPaise,
    required String paidOn,
    String note = '',
    required String idempotencyKey,
  });

  Future<void> deleteRepayment(String paymentId);
}

abstract interface class GroupRepository {
  List<GroupListItem> listGroups({
    GroupStatus? status,
    GroupKind? kind,
    String? search,
  });
  GroupDetailData getGroupDetail(String groupId);
  Expense getExpenseDetail(String groupId, String expenseId);

  Future<Group> createGroup({
    required String name,
    required GroupType type,
    required String emoji,
    GroupKind kind = GroupKind.group,
    String description = '',
    String? startsOn,
    String? endsOn,
    List<String> memberUserIds = const [],
    List<GuestMemberInput> guestMembers = const [],
    List<String> placeholderMemberNames = const [],
  });

  Future<FoundUserSummary?> searchUserByPhone(String rawPhone);
  Future<PhoneLookupResult> lookupPhoneParticipant(String rawPhone);

  Future<GroupMember> addRegisteredMember({
    required String groupId,
    required String userId,
    String? customName,
  });

  Future<GroupMember> addGuestMember({
    required String groupId,
    required String name,
    required String phone,
  });

  Future<GroupMember> updateMemberContactName({
    required String groupId,
    required String memberId,
    required String name,
  });

  Future<Group> updateGroup({
    required String groupId,
    required String name,
    required GroupType type,
    required String emoji,
    String description = '',
    String? startsOn,
    String? endsOn,
  });

  Future<Group> setArchived(String groupId, {required bool archived});
  Future<void> deleteGroup(String groupId);

  Future<GroupMember> addPlaceholderMember({
    required String groupId,
    required String name,
  });

  Future<GroupMember> changeMemberRole({
    required String groupId,
    required String memberId,
    required MemberRole newRole,
  });

  Future<void> removeMember({
    required String groupId,
    required String memberId,
  });

  Future<void> leaveGroup(String groupId);

  Future<void> transferOwnership({
    required String groupId,
    required String toMemberId,
  });

  Future<CreatedInviteResult> createInvite({
    required String groupId,
    required int expiryDays,
    bool singleUse = false,
    String? claimMemberId,
  });

  Future<void> revokeInvite({
    required String groupId,
    required String inviteId,
  });

  InvitePreview previewInvite(String rawToken);
  Future<InvitePreview> fetchInvitePreview(String rawToken);

  Future<String> acceptInvite({
    required String rawToken,
    String? claimMemberId,
  });

  Future<void> refresh();
  Future<void> refreshGroup(String groupId);

  Future<Expense> createExpense({
    required String groupId,
    required String title,
    required int totalPaise,
    required SplitType splitType,
    required String categoryId,
    required String expenseDate,
    String note = '',
    required List<ExpensePayer> payers,
    required List<SplitParticipantInput> splitInputs,
    required String idempotencyKey,
  });

  Future<Expense> updateExpense({
    required String groupId,
    required String expenseId,
    required int expectedVersion,
    required String title,
    required int totalPaise,
    required SplitType splitType,
    required String categoryId,
    required String expenseDate,
    String note = '',
    required List<ExpensePayer> payers,
    required List<SplitParticipantInput> splitInputs,
  });

  Future<void> softDeleteExpense({
    required String groupId,
    required String expenseId,
  });

  Future<void> restoreExpense({
    required String groupId,
    required String expenseId,
  });

  Future<Settlement> recordSettlement({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required int amountPaise,
    required String settledOn,
    String note = '',
    required String idempotencyKey,
  });

  Future<Settlement> confirmSettlement({
    required String groupId,
    required String settlementId,
  });

  Future<Settlement> rejectSettlement({
    required String groupId,
    required String settlementId,
    String? note,
  });

  Future<void> deleteSettlement({
    required String groupId,
    required String settlementId,
  });

  Future<void> sendPaymentReminder({
    required String groupId,
    required String debtorMemberId,
    required int amountPaise,
  });
}

abstract interface class NotificationRepository {
  List<NotificationItem> listNotifications();
  int unreadCount();
  Future<void> markRead(String notificationId);
  Future<void> markAllRead();
  Future<void> deleteNotification(String notificationId);
  Future<void> refresh();
}

abstract interface class ReportRepository {
  DashboardData getDashboard(String monthKey);
  PersonalReportData getPersonalReport({
    required String startYmd,
    required String endYmd,
  });
  GroupReportData getGroupReport({
    required String groupId,
    required String startYmd,
    required String endYmd,
  });
  String exportPersonalCsv({String? startYmd, String? endYmd});
  String exportGroupCsv(String groupId);
  String exportFullAccountJson();
}
