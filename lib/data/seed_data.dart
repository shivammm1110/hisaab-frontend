import '../domain/dates.dart';
import '../domain/models.dart';
import '../domain/password_policy.dart';
import '../domain/split_calculator.dart';

abstract final class SeedData {
  static const demoUserId = 'usr_demo_aarav';
  static const demoEmail = 'aarav@hisaab.in';
  static const demoPassword = 'HisaabDemo@2026';
  static const demoInviteRawToken = 'goa-trip-2026-invite';

  static List<Category> systemCategories() {
    final epoch = DateTime.utc(2026, 1, 1);
    return [
      Category(
        id: 'cat_food',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Food & Dining',
        iconKey: 'restaurant',
        colorValue: 0xFFE86A8D,
        sortOrder: 1,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_groceries',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Groceries',
        iconKey: 'shopping_basket',
        colorValue: 0xFF2FA37C,
        sortOrder: 2,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_transport',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Transport',
        iconKey: 'directions_car',
        colorValue: 0xFF4B84E8,
        sortOrder: 3,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_housing',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Rent & Bills',
        iconKey: 'home',
        colorValue: 0xFF6741C8,
        sortOrder: 4,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_shopping',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Shopping',
        iconKey: 'shopping_bag',
        colorValue: 0xFFB05AE6,
        sortOrder: 5,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_travel',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Travel & Stay',
        iconKey: 'flight',
        colorValue: 0xFF2AA7C9,
        sortOrder: 6,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_entertainment',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Entertainment',
        iconKey: 'movie',
        colorValue: 0xFFE38B29,
        sortOrder: 7,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_health',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Health',
        iconKey: 'favorite',
        colorValue: 0xFFD6456B,
        sortOrder: 8,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_utilities',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Utilities',
        iconKey: 'bolt',
        colorValue: 0xFF8C6CE6,
        sortOrder: 9,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_other_exp',
        userId: null,
        kind: TransactionKind.expense,
        name: 'Other',
        iconKey: 'category',
        colorValue: 0xFF7B7096,
        sortOrder: 10,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_salary',
        userId: null,
        kind: TransactionKind.income,
        name: 'Salary',
        iconKey: 'account_balance_wallet',
        colorValue: 0xFF138A63,
        sortOrder: 1,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_freelance',
        userId: null,
        kind: TransactionKind.income,
        name: 'Freelance',
        iconKey: 'laptop_mac',
        colorValue: 0xFF6741C8,
        sortOrder: 2,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_investment',
        userId: null,
        kind: TransactionKind.income,
        name: 'Investments',
        iconKey: 'trending_up',
        colorValue: 0xFF2A9D8F,
        sortOrder: 3,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_gift',
        userId: null,
        kind: TransactionKind.income,
        name: 'Gifts & Cashback',
        iconKey: 'card_giftcard',
        colorValue: 0xFFC77DFF,
        sortOrder: 4,
        createdAt: epoch,
      ),
      Category(
        id: 'cat_other_inc',
        userId: null,
        kind: TransactionKind.income,
        name: 'Other Income',
        iconKey: 'attach_money',
        colorValue: 0xFF6E6488,
        sortOrder: 5,
        createdAt: epoch,
      ),
    ];
  }

  static SeedWorkspace buildDemoWorkspace() {
    final now = DateTime.now().toUtc();
    final today = DateTime.now();
    String ymdDaysAgo(int days) =>
        CalendarDate.fromDateTime(today.subtract(Duration(days: days)));
    String ymdInMonth(int monthsAgo, int day) {
      final dt = DateTime(today.year, today.month - monthsAgo, day.clamp(1, 28));
      return CalendarDate.fromDateTime(dt);
    }

    final aarav = UserProfile(
      id: demoUserId,
      name: 'Aarav Sharma',
      email: demoEmail,
      emailVerified: true,
      passwordHash: PasswordPolicy.hashPassword(demoPassword, demoUserId),
      timezone: 'Asia/Kolkata',
      theme: AppThemePreference.light,
      currency: 'INR',
      createdAt: now.subtract(const Duration(days: 120)),
      updatedAt: now.subtract(const Duration(days: 1)),
    );

    const ashaId = 'usr_demo_asha';
    final asha = UserProfile(
      id: ashaId,
      name: 'Asha Patel',
      email: 'asha@hisaab.in',
      phone: '+919876500010',
      emailVerified: true,
      passwordHash: PasswordPolicy.hashPassword(demoPassword, ashaId),
      timezone: 'Asia/Kolkata',
      theme: AppThemePreference.light,
      currency: 'INR',
      createdAt: now.subtract(const Duration(days: 110)),
      updatedAt: now.subtract(const Duration(days: 2)),
    );

    const bilalId = 'usr_demo_bilal';
    final bilal = UserProfile(
      id: bilalId,
      name: 'Bilal Khan',
      email: 'bilal@hisaab.in',
      phone: '+919876500011',
      emailVerified: true,
      passwordHash: PasswordPolicy.hashPassword(demoPassword, bilalId),
      timezone: 'Asia/Kolkata',
      theme: AppThemePreference.light,
      currency: 'INR',
      createdAt: now.subtract(const Duration(days: 90)),
      updatedAt: now.subtract(const Duration(days: 3)),
    );

    // Personal Transactions across 6 months + current month
    final txns = <PersonalTransaction>[
      PersonalTransaction(
        id: 'ptx_1',
        userId: demoUserId,
        kind: TransactionKind.income,
        amountPaise: 9500000, // ₹95,000
        categoryId: 'cat_salary',
        txnDate: ymdInMonth(0, 1),
        note: 'Monthly salary credit',
        idempotencyKey: 'seed_ptx_1',
        createdAt: now.subtract(const Duration(days: 10)),
        updatedAt: now.subtract(const Duration(days: 10)),
      ),
      PersonalTransaction(
        id: 'ptx_2',
        userId: demoUserId,
        kind: TransactionKind.expense,
        amountPaise: 1850000, // ₹18,500
        categoryId: 'cat_housing',
        txnDate: ymdInMonth(0, 2),
        note: 'Apartment maintenance & rent share',
        idempotencyKey: 'seed_ptx_2',
        createdAt: now.subtract(const Duration(days: 9)),
        updatedAt: now.subtract(const Duration(days: 9)),
      ),
      PersonalTransaction(
        id: 'ptx_3',
        userId: demoUserId,
        kind: TransactionKind.expense,
        amountPaise: 148500, // ₹1,485
        categoryId: 'cat_groceries',
        txnDate: ymdDaysAgo(3),
        note: 'Weekly fresh produce & pantry',
        idempotencyKey: 'seed_ptx_3',
        createdAt: now.subtract(const Duration(days: 3)),
        updatedAt: now.subtract(const Duration(days: 3)),
      ),
      PersonalTransaction(
        id: 'ptx_4',
        userId: demoUserId,
        kind: TransactionKind.expense,
        amountPaise: 78000, // ₹780
        categoryId: 'cat_food',
        txnDate: ymdDaysAgo(2),
        note: 'Filter coffee & dosa brunch',
        idempotencyKey: 'seed_ptx_4',
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      PersonalTransaction(
        id: 'ptx_5',
        userId: demoUserId,
        kind: TransactionKind.expense,
        amountPaise: 42000, // ₹420
        categoryId: 'cat_transport',
        txnDate: ymdDaysAgo(1),
        note: 'Metro card top-up & cab',
        idempotencyKey: 'seed_ptx_5',
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
      PersonalTransaction(
        id: 'ptx_6',
        userId: demoUserId,
        kind: TransactionKind.income,
        amountPaise: 1200000, // ₹12,000
        categoryId: 'cat_freelance',
        txnDate: ymdDaysAgo(4),
        note: 'UI consulting sprint',
        idempotencyKey: 'seed_ptx_6',
        createdAt: now.subtract(const Duration(days: 4)),
        updatedAt: now.subtract(const Duration(days: 4)),
      ),
      PersonalTransaction(
        id: 'ptx_7',
        userId: demoUserId,
        kind: TransactionKind.expense,
        amountPaise: 269900, // ₹2,699
        categoryId: 'cat_shopping',
        txnDate: ymdDaysAgo(0),
        note: 'Running shoes',
        idempotencyKey: 'seed_ptx_7',
        createdAt: now,
        updatedAt: now,
      ),
      PersonalTransaction(
        id: 'ptx_8',
        userId: demoUserId,
        kind: TransactionKind.expense,
        amountPaise: 65000, // ₹650
        categoryId: 'cat_entertainment',
        txnDate: ymdDaysAgo(0),
        note: 'IMAX movie tickets',
        idempotencyKey: 'seed_ptx_8',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    // Previous 5 months for rich 6-month trend bars
    for (var m = 1; m <= 5; m++) {
      txns.addAll([
        PersonalTransaction(
          id: 'ptx_hist_inc_$m',
          userId: demoUserId,
          kind: TransactionKind.income,
          amountPaise: 9200000 + (m % 2) * 500000,
          categoryId: 'cat_salary',
          txnDate: ymdInMonth(m, 1),
          note: 'Salary',
          idempotencyKey: 'seed_inc_$m',
          createdAt: now.subtract(Duration(days: m * 30)),
          updatedAt: now.subtract(Duration(days: m * 30)),
        ),
        PersonalTransaction(
          id: 'ptx_hist_rent_$m',
          userId: demoUserId,
          kind: TransactionKind.expense,
          amountPaise: 1850000,
          categoryId: 'cat_housing',
          txnDate: ymdInMonth(m, 3),
          note: 'Rent & utilities',
          idempotencyKey: 'seed_rent_$m',
          createdAt: now.subtract(Duration(days: m * 29)),
          updatedAt: now.subtract(Duration(days: m * 29)),
        ),
        PersonalTransaction(
          id: 'ptx_hist_food_$m',
          userId: demoUserId,
          kind: TransactionKind.expense,
          amountPaise: 780000 + m * 120000,
          categoryId: 'cat_food',
          txnDate: ymdInMonth(m, 14),
          note: 'Dining & groceries',
          idempotencyKey: 'seed_food_$m',
          createdAt: now.subtract(Duration(days: m * 20)),
          updatedAt: now.subtract(Duration(days: m * 20)),
        ),
      ]);
    }

    // Contacts & Loans
    final contacts = [
      Contact(
        id: 'cnt_rohan',
        ownerId: demoUserId,
        name: 'Rohan Mehta',
        phone: '+91 98765 43210',
        note: 'College friend',
        createdAt: now.subtract(const Duration(days: 40)),
        updatedAt: now.subtract(const Duration(days: 10)),
      ),
      Contact(
        id: 'cnt_kavya',
        ownerId: demoUserId,
        name: 'Kavya Nair',
        phone: '+91 98111 22334',
        note: 'Design teammate',
        createdAt: now.subtract(const Duration(days: 35)),
        updatedAt: now.subtract(const Duration(days: 5)),
      ),
      Contact(
        id: 'cnt_vikram',
        ownerId: demoUserId,
        name: 'Vikram Joshi',
        note: 'Neighbor',
        createdAt: now.subtract(const Duration(days: 20)),
        updatedAt: now.subtract(const Duration(days: 20)),
      ),
    ];

    final loans = [
      Loan(
        id: 'loan_1',
        ownerId: demoUserId,
        contactId: 'cnt_rohan',
        direction: LoanDirection.lent,
        principalPaise: 450000, // ₹4,500
        openedOn: ymdDaysAgo(25),
        dueOn: CalendarDate.fromDateTime(today.add(const Duration(days: 10))),
        note: 'Concert tickets advance',
        idempotencyKey: 'seed_loan_1',
        createdAt: now.subtract(const Duration(days: 25)),
        updatedAt: now.subtract(const Duration(days: 10)),
      ),
      Loan(
        id: 'loan_2',
        ownerId: demoUserId,
        contactId: 'cnt_kavya',
        direction: LoanDirection.lent,
        principalPaise: 220000, // ₹2,200 (overdue)
        openedOn: ymdDaysAgo(22),
        dueOn: ymdDaysAgo(3),
        note: 'Camera lens deposit',
        idempotencyKey: 'seed_loan_2',
        createdAt: now.subtract(const Duration(days: 22)),
        updatedAt: now.subtract(const Duration(days: 22)),
      ),
      Loan(
        id: 'loan_3',
        ownerId: demoUserId,
        contactId: 'cnt_vikram',
        direction: LoanDirection.borrowed,
        principalPaise: 300000, // ₹3,000
        openedOn: ymdDaysAgo(8),
        dueOn: CalendarDate.fromDateTime(today.add(const Duration(days: 14))),
        note: 'Parking pass reimbursement',
        idempotencyKey: 'seed_loan_3',
        createdAt: now.subtract(const Duration(days: 8)),
        updatedAt: now.subtract(const Duration(days: 8)),
      ),
    ];

    final loanPayments = [
      LoanPayment(
        id: 'lp_1',
        loanId: 'loan_1',
        amountPaise: 150000, // ₹1,500 repaid -> ₹3,000 outstanding
        paidOn: ymdDaysAgo(10),
        note: 'First installment',
        idempotencyKey: 'seed_lp_1',
        createdAt: now.subtract(const Duration(days: 10)),
      ),
    ];

    // Groups
    final goaGroup = Group(
      id: 'grp_goa',
      name: 'Goa Beach Trip',
      type: GroupType.trip,
      emoji: '🏖️',
      description: 'Baga & Anjuna long weekend getaway',
      status: GroupStatus.active,
      startsOn: ymdDaysAgo(12),
      endsOn: ymdDaysAgo(8),
      createdById: demoUserId,
      createdAt: now.subtract(const Duration(days: 15)),
      updatedAt: now.subtract(const Duration(days: 1)),
    );

    final flatGroup = Group(
      id: 'grp_flat',
      name: 'Flat 402 · Indiranagar',
      type: GroupType.home,
      emoji: '🛋️',
      description: 'Monthly shared apartment bills',
      status: GroupStatus.active,
      createdById: demoUserId,
      createdAt: now.subtract(const Duration(days: 60)),
      updatedAt: now.subtract(const Duration(days: 2)),
    );

    final potluckGroup = Group(
      id: 'grp_potluck',
      name: 'Diwali Potluck',
      type: GroupType.event,
      emoji: '🪔',
      description: 'Archived celebration ledger',
      status: GroupStatus.archived,
      createdById: demoUserId,
      createdAt: now.subtract(const Duration(days: 50)),
      updatedAt: now.subtract(const Duration(days: 30)),
    );

    final directAsha = Group(
      id: 'grp_direct_asha',
      kind: GroupKind.direct,
      name: 'Aarav Sharma & Asha Patel',
      type: GroupType.friends,
      emoji: '💬',
      description: '',
      status: GroupStatus.active,
      createdById: demoUserId,
      createdAt: now.subtract(const Duration(days: 5)),
      updatedAt: now.subtract(const Duration(hours: 2)),
    );

    final directBilal = Group(
      id: 'grp_direct_bilal',
      kind: GroupKind.direct,
      name: 'Aarav Sharma & Bilal Khan',
      type: GroupType.friends,
      emoji: '💬',
      description: '',
      status: GroupStatus.active,
      createdById: demoUserId,
      createdAt: now.subtract(const Duration(days: 7)),
      updatedAt: now.subtract(const Duration(days: 1)),
    );

    final members = [
      // Goa members (ordered deterministically by joinedAt)
      GroupMember(
        id: 'gm_goa_aarav',
        groupId: 'grp_goa',
        userId: demoUserId,
        displayNameSnapshot: 'Aarav Sharma',
        role: MemberRole.owner,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 15)),
      ),
      GroupMember(
        id: 'gm_goa_asha',
        groupId: 'grp_goa',
        userId: ashaId,
        displayNameSnapshot: 'Asha Patel',
        role: MemberRole.admin,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 14)),
      ),
      GroupMember(
        id: 'gm_goa_bilal',
        groupId: 'grp_goa',
        userId: bilalId,
        displayNameSnapshot: 'Bilal Khan',
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 13)),
      ),
      GroupMember(
        id: 'gm_goa_chen',
        groupId: 'grp_goa',
        userId: null,
        placeholderName: 'Chen Wei',
        displayNameSnapshot: 'Chen Wei',
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 12)),
        addedByUserId: demoUserId,
      ),

      // Flat 402 members
      GroupMember(
        id: 'gm_flat_aarav',
        groupId: 'grp_flat',
        userId: demoUserId,
        displayNameSnapshot: 'Aarav Sharma',
        role: MemberRole.owner,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 60)),
      ),
      GroupMember(
        id: 'gm_flat_bilal',
        groupId: 'grp_flat',
        userId: bilalId,
        displayNameSnapshot: 'Bilal Khan',
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 59)),
      ),

      // Archived group
      GroupMember(
        id: 'gm_pot_aarav',
        groupId: 'grp_potluck',
        userId: demoUserId,
        displayNameSnapshot: 'Aarav Sharma',
        role: MemberRole.owner,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 50)),
      ),
      GroupMember(
        id: 'gm_pot_asha',
        groupId: 'grp_potluck',
        userId: ashaId,
        displayNameSnapshot: 'Asha Patel',
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 49)),
      ),

      // 1-to-1 Direct Split: Aarav <-> Asha
      GroupMember(
        id: 'gm_dir_asha_aarav',
        groupId: 'grp_direct_asha',
        userId: demoUserId,
        displayNameSnapshot: 'Aarav Sharma',
        role: MemberRole.owner,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 5)),
      ),
      GroupMember(
        id: 'gm_dir_asha_asha',
        groupId: 'grp_direct_asha',
        userId: ashaId,
        displayNameSnapshot: 'Asha Patel',
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 5)),
      ),

      // 1-to-1 Direct Split: Aarav <-> Bilal
      GroupMember(
        id: 'gm_dir_bilal_aarav',
        groupId: 'grp_direct_bilal',
        userId: demoUserId,
        displayNameSnapshot: 'Aarav Sharma',
        role: MemberRole.owner,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 7)),
      ),
      GroupMember(
        id: 'gm_dir_bilal_bilal',
        groupId: 'grp_direct_bilal',
        userId: bilalId,
        displayNameSnapshot: 'Bilal Khan',
        role: MemberRole.member,
        status: MemberStatus.active,
        joinedAt: now.subtract(const Duration(days: 7)),
      ),
    ];

    final goaOrdered = SplitCalculator.orderMembers(
      members.where((m) => m.groupId == 'grp_goa'),
    );

    final goaExp1Splits = SplitCalculator.computeSplits(
      totalPaise: 840000, // ₹8,400 villa stay
      splitType: SplitType.equal,
      inputs: goaOrdered.map((m) => SplitParticipantInput(memberId: m.id)).toList(),
      orderedGroupMembers: goaOrdered,
    );

    final goaExp2Splits = SplitCalculator.computeSplits(
      totalPaise: 550000, // ₹5,500 seafood & shack dinner (multi-payer!)
      splitType: SplitType.equal,
      inputs: goaOrdered.map((m) => SplitParticipantInput(memberId: m.id)).toList(),
      orderedGroupMembers: goaOrdered,
    );

    final goaExp3Splits = SplitCalculator.computeSplits(
      totalPaise: 320000, // ₹3,200 scooter rentals (shares 2:2:1:1)
      splitType: SplitType.shares,
      inputs: const [
        SplitParticipantInput(memberId: 'gm_goa_aarav', shares: 2),
        SplitParticipantInput(memberId: 'gm_goa_asha', shares: 2),
        SplitParticipantInput(memberId: 'gm_goa_bilal', shares: 1),
        SplitParticipantInput(memberId: 'gm_goa_chen', shares: 1),
      ],
      orderedGroupMembers: goaOrdered,
    );

    final flatOrdered = SplitCalculator.orderMembers(
      members.where((m) => m.groupId == 'grp_flat'),
    );
    final flatExp1Splits = SplitCalculator.computeSplits(
      totalPaise: 240000, // ₹2,400 Fiber + Electricity
      splitType: SplitType.percentage,
      inputs: const [
        SplitParticipantInput(memberId: 'gm_flat_aarav', percentBp: 5000),
        SplitParticipantInput(memberId: 'gm_flat_bilal', percentBp: 5000),
      ],
      orderedGroupMembers: flatOrdered,
    );

    final directAshaOrdered = SplitCalculator.orderMembers(
      members.where((m) => m.groupId == 'grp_direct_asha'),
    );
    final directAshaExpSplits = SplitCalculator.computeSplits(
      totalPaise: 120000, // ₹1,200 Dinner split -> Aarav owes ₹600
      splitType: SplitType.equal,
      inputs: directAshaOrdered
          .map((m) => SplitParticipantInput(memberId: m.id))
          .toList(),
      orderedGroupMembers: directAshaOrdered,
    );

    final directBilalOrdered = SplitCalculator.orderMembers(
      members.where((m) => m.groupId == 'grp_direct_bilal'),
    );
    final directBilalExpSplits = SplitCalculator.computeSplits(
      totalPaise: 90000, // ₹900 Movie & snacks -> Aarav is owed ₹450
      splitType: SplitType.equal,
      inputs: directBilalOrdered
          .map((m) => SplitParticipantInput(memberId: m.id))
          .toList(),
      orderedGroupMembers: directBilalOrdered,
    );

    final expenses = [
      Expense(
        id: 'exp_goa_1',
        groupId: 'grp_goa',
        title: 'Anjuna Beach Villa',
        totalPaise: 840000,
        splitType: SplitType.equal,
        categoryId: 'cat_travel',
        expenseDate: ymdDaysAgo(11),
        note: '2 nights booking',
        createdById: 'gm_goa_aarav',
        version: 1,
        idempotencyKey: 'seed_exp_goa_1',
        payers: const [ExpensePayer(memberId: 'gm_goa_aarav', paidPaise: 840000)],
        splits: goaExp1Splits,
        createdAt: now.subtract(const Duration(days: 11)),
        updatedAt: now.subtract(const Duration(days: 11)),
      ),
      Expense(
        id: 'exp_goa_2',
        groupId: 'grp_goa',
        title: 'Sunset Shack Dinner',
        totalPaise: 550000,
        splitType: SplitType.equal,
        categoryId: 'cat_food',
        expenseDate: ymdDaysAgo(10),
        note: 'Split bill at checkout',
        createdById: 'gm_goa_asha',
        version: 1,
        idempotencyKey: 'seed_exp_goa_2',
        payers: const [
          ExpensePayer(memberId: 'gm_goa_asha', paidPaise: 350000),
          ExpensePayer(memberId: 'gm_goa_bilal', paidPaise: 200000),
        ],
        splits: goaExp2Splits,
        createdAt: now.subtract(const Duration(days: 10)),
        updatedAt: now.subtract(const Duration(days: 10)),
      ),
      Expense(
        id: 'exp_goa_3',
        groupId: 'grp_goa',
        title: 'Scooters & Fuel',
        totalPaise: 320000,
        splitType: SplitType.shares,
        categoryId: 'cat_transport',
        expenseDate: ymdDaysAgo(9),
        note: '2 full-day scooters + petrol',
        createdById: 'gm_goa_bilal',
        version: 1,
        idempotencyKey: 'seed_exp_goa_3',
        payers: const [ExpensePayer(memberId: 'gm_goa_bilal', paidPaise: 320000)],
        splits: goaExp3Splits,
        createdAt: now.subtract(const Duration(days: 9)),
        updatedAt: now.subtract(const Duration(days: 9)),
      ),
      Expense(
        id: 'exp_flat_1',
        groupId: 'grp_flat',
        title: 'Fiber Internet & Power',
        totalPaise: 240000,
        splitType: SplitType.percentage,
        categoryId: 'cat_utilities',
        expenseDate: ymdDaysAgo(4),
        note: 'December billing cycle',
        createdById: 'gm_flat_bilal',
        version: 1,
        idempotencyKey: 'seed_exp_flat_1',
        payers: const [ExpensePayer(memberId: 'gm_flat_bilal', paidPaise: 240000)],
        splits: flatExp1Splits,
        createdAt: now.subtract(const Duration(days: 4)),
        updatedAt: now.subtract(const Duration(days: 4)),
      ),
      Expense(
        id: 'exp_dir_asha_1',
        groupId: 'grp_direct_asha',
        title: 'Dinner at Spice Route',
        totalPaise: 120000,
        splitType: SplitType.equal,
        categoryId: 'cat_food',
        expenseDate: ymdDaysAgo(0),
        note: 'Evening catch-up',
        createdById: 'gm_dir_asha_asha',
        version: 1,
        idempotencyKey: 'seed_exp_dir_asha_1',
        payers: const [
          ExpensePayer(memberId: 'gm_dir_asha_asha', paidPaise: 120000),
        ],
        splits: directAshaExpSplits,
        createdAt: now.subtract(const Duration(hours: 2)),
        updatedAt: now.subtract(const Duration(hours: 2)),
      ),
      Expense(
        id: 'exp_dir_bilal_1',
        groupId: 'grp_direct_bilal',
        title: 'Movie tickets & snacks',
        totalPaise: 90000,
        splitType: SplitType.equal,
        categoryId: 'cat_entertainment',
        expenseDate: ymdDaysAgo(1),
        note: 'Weekend show',
        createdById: 'gm_dir_bilal_aarav',
        version: 1,
        idempotencyKey: 'seed_exp_dir_bilal_1',
        payers: const [
          ExpensePayer(memberId: 'gm_dir_bilal_aarav', paidPaise: 90000),
        ],
        splits: directBilalExpSplits,
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
    ];

    final settlements = [
      Settlement(
        id: 'stl_goa_1',
        groupId: 'grp_goa',
        fromMemberId: 'gm_goa_asha',
        toMemberId: 'gm_goa_aarav',
        amountPaise: 100000, // ₹1,000 partial settlement confirmed
        note: 'Settled part of villa share',
        settledOn: ymdDaysAgo(6),
        status: SettlementStatus.completed,
        requestedByMemberId: 'gm_goa_aarav',
        respondedByMemberId: 'gm_goa_asha',
        respondedAt: now.subtract(const Duration(days: 6)),
        createdById: 'gm_goa_aarav',
        idempotencyKey: 'seed_stl_goa_1',
        createdAt: now.subtract(const Duration(days: 6)),
      ),
    ];

    final invites = [
      GroupInvite(
        id: 'inv_goa_1',
        groupId: 'grp_goa',
        tokenHash: PasswordPolicy.sha256Hex(demoInviteRawToken),
        createdById: demoUserId,
        claimMemberId: 'gm_goa_chen',
        expiresAt: now.add(const Duration(days: 7)),
        maxUses: 5,
        useCount: 0,
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ];

    final activities = [
      GroupActivity(
        id: 'act_1',
        groupId: 'grp_goa',
        actorMemberId: 'gm_goa_aarav',
        action: GroupActivityAction.groupCreated,
        entityType: 'group',
        entityId: 'grp_goa',
        summary: 'Aarav Sharma created Goa Beach Trip',
        createdAt: now.subtract(const Duration(days: 15)),
      ),
      GroupActivity(
        id: 'act_2',
        groupId: 'grp_goa',
        actorMemberId: 'gm_goa_aarav',
        action: GroupActivityAction.expenseAdded,
        entityType: 'expense',
        entityId: 'exp_goa_1',
        summary: 'Aarav Sharma added Anjuna Beach Villa · ₹8,400.00',
        createdAt: now.subtract(const Duration(days: 11)),
      ),
      GroupActivity(
        id: 'act_3',
        groupId: 'grp_goa',
        actorMemberId: 'gm_goa_asha',
        action: GroupActivityAction.expenseAdded,
        entityType: 'expense',
        entityId: 'exp_goa_2',
        summary: 'Asha Patel added Sunset Shack Dinner · ₹5,500.00',
        createdAt: now.subtract(const Duration(days: 10)),
      ),
      GroupActivity(
        id: 'act_4',
        groupId: 'grp_goa',
        actorMemberId: 'gm_goa_bilal',
        action: GroupActivityAction.expenseAdded,
        entityType: 'expense',
        entityId: 'exp_goa_3',
        summary: 'Bilal Khan added Scooters & Fuel · ₹3,200.00',
        createdAt: now.subtract(const Duration(days: 9)),
      ),
      GroupActivity(
        id: 'act_5',
        groupId: 'grp_goa',
        actorMemberId: 'gm_goa_asha',
        action: GroupActivityAction.settlementConfirmed,
        entityType: 'settlement',
        entityId: 'stl_goa_1',
        summary: 'Asha Patel paid ₹1,000.00 to Aarav Sharma (Completed)',
        metadata: const {
          'type': 'settlement',
          'status': 'completed',
          'amountPaise': 100000,
          'fromMemberId': 'gm_goa_asha',
          'fromName': 'Asha Patel',
          'toMemberId': 'gm_goa_aarav',
          'toName': 'Aarav Sharma',
        },
        createdAt: now.subtract(const Duration(days: 6)),
      ),
      GroupActivity(
        id: 'act_6',
        groupId: 'grp_flat',
        actorMemberId: 'gm_flat_bilal',
        action: GroupActivityAction.expenseAdded,
        entityType: 'expense',
        entityId: 'exp_flat_1',
        summary: 'Bilal Khan added Fiber Internet & Power · ₹2,400.00',
        createdAt: now.subtract(const Duration(days: 4)),
      ),
    ];

    final notifications = [
      NotificationItem(
        id: 'ntf_1',
        userId: demoUserId,
        type: NotificationType.expenseAdded,
        title: 'New expense in Flat 402 · Indiranagar',
        body: 'Bilal Khan added Fiber Internet & Power (₹2,400.00)',
        groupId: 'grp_flat',
        entityType: 'expense',
        entityId: 'exp_flat_1',
        createdAt: now.subtract(const Duration(days: 4)),
      ),
      NotificationItem(
        id: 'ntf_2',
        userId: demoUserId,
        type: NotificationType.settlementConfirmed,
        title: 'Settlement confirmed in Goa Beach Trip',
        body: 'Asha Patel confirmed paying ₹1,000.00 to Aarav Sharma',
        groupId: 'grp_goa',
        entityType: 'settlement',
        entityId: 'stl_goa_1',
        createdAt: now.subtract(const Duration(days: 6)),
      ),
      NotificationItem(
        id: 'ntf_3',
        userId: demoUserId,
        type: NotificationType.expenseAdded,
        title: 'New expense in Goa Beach Trip',
        body: 'Asha Patel added Sunset Shack Dinner (₹5,500.00)',
        groupId: 'grp_goa',
        entityType: 'expense',
        entityId: 'exp_goa_2',
        readAt: now.subtract(const Duration(days: 5)),
        createdAt: now.subtract(const Duration(days: 10)),
      ),
    ];

    return SeedWorkspace(
      users: [aarav, asha, bilal],
      personalTransactions: txns,
      contacts: contacts,
      loans: loans,
      loanPayments: loanPayments,
      groups: [goaGroup, flatGroup, potluckGroup, directAsha, directBilal],
      groupMembers: members,
      groupInvites: invites,
      expenses: expenses,
      settlements: settlements,
      notifications: notifications,
      activities: activities,
    );
  }
}

class SeedWorkspace {
  const SeedWorkspace({
    required this.users,
    required this.personalTransactions,
    required this.contacts,
    required this.loans,
    required this.loanPayments,
    required this.groups,
    required this.groupMembers,
    required this.groupInvites,
    required this.expenses,
    required this.settlements,
    required this.notifications,
    required this.activities,
  });

  final List<UserProfile> users;
  final List<PersonalTransaction> personalTransactions;
  final List<Contact> contacts;
  final List<Loan> loans;
  final List<LoanPayment> loanPayments;
  final List<Group> groups;
  final List<GroupMember> groupMembers;
  final List<GroupInvite> groupInvites;
  final List<Expense> expenses;
  final List<Settlement> settlements;
  final List<NotificationItem> notifications;
  final List<GroupActivity> activities;
}
