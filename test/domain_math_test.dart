import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/domain/balance_calculator.dart';
import 'package:hisaab/domain/errors.dart';
import 'package:hisaab/domain/loan_calculator.dart';
import 'package:hisaab/domain/models.dart';
import 'package:hisaab/domain/money.dart';
import 'package:hisaab/domain/settlement_planner.dart';
import 'package:hisaab/domain/split_calculator.dart';

GroupMember _member(String id, String name, int joinOffsetHours) {
  return GroupMember(
    id: id,
    groupId: 'grp_1',
    userId: 'usr_$id',
    displayNameSnapshot: name,
    role: MemberRole.member,
    status: MemberStatus.active,
    joinedAt: DateTime.utc(2026, 1, 1).add(Duration(hours: joinOffsetHours)),
  );
}

void main() {
  group('Money parsing and en-IN formatting (Section F2)', () {
    test('parses rupee inputs cleanly without float drift', () {
      expect(Money.parsePaise('1833.33'), 183333);
      expect(Money.parsePaise('₹5,500'), 550000);
      expect(Money.parsePaise('100.5'), 10050);
      expect(Money.parsePaise('.25'), 25);
      expect(Money.parsePaise('0.01'), 1);
      expect(Money.parsePaise('10000000'), 1000000000);
    });

    test('rejects invalid, zero, negative, and >1Cr values', () {
      expect(() => Money.parsePaise('0'), throwsA(isA<AppException>()));
      expect(() => Money.parsePaise('-50'), throwsA(isA<AppException>()));
      expect(() => Money.parsePaise('12.345'), throwsA(isA<AppException>()));
      expect(() => Money.parsePaise('10000000.01'), throwsA(isA<AppException>()));
    });

    test('formats en-IN grouping and signs accurately', () {
      expect(Money.formatInr(12345678), '₹1,23,456.78');
      expect(Money.formatInr(183334), '₹1,833.34');
      expect(Money.formatInr(116666, showSign: true), '+₹1,166.66');
      expect(Money.formatInr(-33333, showSign: true), '−₹333.33');
    });
  });

  group('Worked examples from Blueprint Section F', () {
    test('F3 Equal split + Multi-payer example (₹5,500 trip)', () {
      final asha = _member('m1', 'Asha', 1);
      final bilal = _member('m2', 'Bilal', 2);
      final chen = _member('m3', 'Chen', 3);
      final members = [chen, asha, bilal]; // shuffled to test F3 ordering

      final splits = SplitCalculator.computeSplits(
        totalPaise: 550000,
        splitType: SplitType.equal,
        inputs: const [
          SplitParticipantInput(memberId: 'm1'),
          SplitParticipantInput(memberId: 'm2'),
          SplitParticipantInput(memberId: 'm3'),
        ],
        orderedGroupMembers: members,
      );

      expect(splits.map((s) => s.memberId).toList(), ['m1', 'm2', 'm3']);
      expect(splits.map((s) => s.owedPaise).toList(), [183334, 183333, 183333]);

      final exp = Expense(
        id: 'e1',
        groupId: 'grp_1',
        title: 'Trip',
        totalPaise: 550000,
        splitType: SplitType.equal,
        categoryId: 'cat_travel',
        expenseDate: '2026-12-10',
        createdById: 'm1',
        version: 1,
        idempotencyKey: 'k1',
        payers: const [
          ExpensePayer(memberId: 'm1', paidPaise: 300000),
          ExpensePayer(memberId: 'm2', paidPaise: 150000),
          ExpensePayer(memberId: 'm3', paidPaise: 100000),
        ],
        splits: splits,
        createdAt: DateTime.utc(2026, 12, 10),
        updatedAt: DateTime.utc(2026, 12, 10),
      );

      final summary = BalanceCalculator.compute(
        members: members,
        expenses: [exp],
        settlements: const [],
      );

      expect(summary.groupTotalPaise, 550000);
      expect(summary.byMemberId('m1')!.netPaise, 116666);
      expect(summary.byMemberId('m2')!.netPaise, -33333);
      expect(summary.byMemberId('m3')!.netPaise, -83333);
      expect(
        summary.byMemberId('m1')!.contributionPercent.toStringAsFixed(1),
        '54.5',
      );
      expect(
        summary.byMemberId('m2')!.contributionPercent.toStringAsFixed(1),
        '27.3',
      );
      expect(
        summary.byMemberId('m3')!.contributionPercent.toStringAsFixed(1),
        '18.2',
      );

      final plan = SettlementPlanner.buildPlan(summary.members);
      expect(plan.length, 2);
      expect(plan[0].fromMember.id, 'm3');
      expect(plan[0].toMember.id, 'm1');
      expect(plan[0].amountPaise, 83333);
      expect(plan[1].fromMember.id, 'm2');
      expect(plan[1].toMember.id, 'm1');
      expect(plan[1].amountPaise, 33333);
    });

    test('F4 Percentage largest-remainder example (₹1,000.01 @ 50/30/20)', () {
      final members = [
        _member('m1', 'Asha', 1),
        _member('m2', 'Bilal', 2),
        _member('m3', 'Chen', 3),
      ];
      final splits = SplitCalculator.computeSplits(
        totalPaise: 100001,
        splitType: SplitType.percentage,
        inputs: const [
          SplitParticipantInput(memberId: 'm1', percentBp: 5000),
          SplitParticipantInput(memberId: 'm2', percentBp: 3000),
          SplitParticipantInput(memberId: 'm3', percentBp: 2000),
        ],
        orderedGroupMembers: members,
      );
      expect(splits.map((s) => s.owedPaise).toList(), [50001, 30000, 20000]);
    });

    test('F4 Shares largest-remainder example (₹1,000 @ 3:2:2)', () {
      final members = [
        _member('m1', 'Asha', 1),
        _member('m2', 'Bilal', 2),
        _member('m3', 'Chen', 3),
      ];
      final splits = SplitCalculator.computeSplits(
        totalPaise: 100000,
        splitType: SplitType.shares,
        inputs: const [
          SplitParticipantInput(memberId: 'm1', shares: 3),
          SplitParticipantInput(memberId: 'm2', shares: 2),
          SplitParticipantInput(memberId: 'm3', shares: 2),
        ],
        orderedGroupMembers: members,
      );
      expect(splits.map((s) => s.owedPaise).toList(), [42857, 28572, 28571]);
    });

    test('F6 Greedy settlement plan 4-person worked example', () {
      final a = _member('a', 'A', 1);
      final b = _member('b', 'B', 2);
      final c = _member('c', 'C', 3);
      final d = _member('d', 'D', 4);
      final balances = [
        MemberBalance(
          member: a,
          paidPaise: 150000,
          owedPaise: 0,
          outSettlementPaise: 0,
          inSettlementPaise: 0,
          netPaise: 150000,
          contributionPercent: 100,
        ),
        MemberBalance(
          member: b,
          paidPaise: 50000,
          owedPaise: 0,
          outSettlementPaise: 0,
          inSettlementPaise: 0,
          netPaise: 50000,
          contributionPercent: 0,
        ),
        MemberBalance(
          member: c,
          paidPaise: 0,
          owedPaise: 70000,
          outSettlementPaise: 0,
          inSettlementPaise: 0,
          netPaise: -70000,
          contributionPercent: 0,
        ),
        MemberBalance(
          member: d,
          paidPaise: 0,
          owedPaise: 130000,
          outSettlementPaise: 0,
          inSettlementPaise: 0,
          netPaise: -130000,
          contributionPercent: 0,
        ),
      ];

      final plan = SettlementPlanner.buildPlan(balances);
      expect(plan.length, 3);
      expect(
        plan.map((s) => '${s.fromMember.id}->${s.toMember.id}:${s.amountPaise}').toList(),
        ['d->a:130000', 'c->b:50000', 'c->a:20000'],
      );
    });
  });

  group('Property-based invariants (Section F10)', () {
    test('250 randomized scenarios satisfy all 7 invariants', () {
      final rng = Random(20261211);

      for (var trial = 0; trial < 250; trial++) {
        final memberCount = 1 + rng.nextInt(50);
        final members = List<GroupMember>.generate(
          memberCount,
          (i) => _member('m_$i', 'Member $i', i),
        );

        final expenseCount = 1 + rng.nextInt(6);
        final expenses = <Expense>[];

        for (var eIdx = 0; eIdx < expenseCount; eIdx++) {
          final total = 1 + rng.nextInt(50000000);
          final splitType = SplitType.values[rng.nextInt(SplitType.values.length)];

          // Generate random payers summing to total.
          final payerCount = 1 + rng.nextInt(min(memberCount, 4));
          final chosenPayers = (members.toList()..shuffle(rng)).take(payerCount).toList();
          final payers = <ExpensePayer>[];
          var remainingPay = total;
          for (var p = 0; p < chosenPayers.length; p++) {
            if (p == chosenPayers.length - 1) {
              if (remainingPay > 0) {
                payers.add(ExpensePayer(memberId: chosenPayers[p].id, paidPaise: remainingPay));
              }
            } else {
              final maxTake = remainingPay - (chosenPayers.length - p - 1);
              if (maxTake >= 1) {
                final take = 1 + rng.nextInt(maxTake);
                payers.add(ExpensePayer(memberId: chosenPayers[p].id, paidPaise: take));
                remainingPay -= take;
              }
            }
          }
          // Fallback if random draw skipped
          if (payers.fold<int>(0, (a, b) => a + b.paidPaise) != total) {
            payers
              ..clear()
              ..add(ExpensePayer(memberId: members.first.id, paidPaise: total));
          }

          // Generate random participants & inputs
          final partCount = 1 + rng.nextInt(memberCount);
          final chosenParts = (members.toList()..shuffle(rng)).take(partCount).toList();
          final inputs = <SplitParticipantInput>[];

          switch (splitType) {
            case SplitType.equal:
              for (final m in chosenParts) {
                inputs.add(SplitParticipantInput(memberId: m.id));
              }
            case SplitType.exact:
              var rem = total;
              for (var i = 0; i < chosenParts.length; i++) {
                final amt = i == chosenParts.length - 1 ? rem : rng.nextInt(rem + 1);
                rem -= amt;
                inputs.add(SplitParticipantInput(memberId: chosenParts[i].id, exactPaise: amt));
              }
            case SplitType.percentage:
              var remBp = 10000;
              for (var i = 0; i < chosenParts.length; i++) {
                final bp = i == chosenParts.length - 1 ? remBp : rng.nextInt(remBp + 1);
                remBp -= bp;
                inputs.add(SplitParticipantInput(memberId: chosenParts[i].id, percentBp: bp));
              }
            case SplitType.shares:
              for (final m in chosenParts) {
                inputs.add(SplitParticipantInput(memberId: m.id, shares: 1 + rng.nextInt(100)));
              }
          }

          final splits = SplitCalculator.computeSplits(
            totalPaise: total,
            splitType: splitType,
            inputs: inputs,
            orderedGroupMembers: members,
          );

          // Invariant 1 & 2 & 4 & 5
          expect(splits.fold<int>(0, (a, s) => a + s.owedPaise), total);
          expect(payers.fold<int>(0, (a, p) => a + p.paidPaise), total);
          for (final s in splits) {
            expect(s.owedPaise >= 0, isTrue);
          }
          for (final p in payers) {
            expect(p.paidPaise > 0, isTrue);
          }
          if (splitType == SplitType.equal) {
            final owedVals = splits.map((s) => s.owedPaise).toList();
            expect(owedVals.reduce(max) - owedVals.reduce(min) <= 1, isTrue);
          }

          expenses.add(
            Expense(
              id: 'exp_$eIdx',
              groupId: 'grp_1',
              title: 'E$eIdx',
              totalPaise: total,
              splitType: splitType,
              categoryId: 'cat_food',
              expenseDate: '2026-12-10',
              createdById: members.first.id,
              version: 1,
              idempotencyKey: 'k_$eIdx',
              payers: payers,
              splits: splits,
              createdAt: DateTime.utc(2026, 12, 10),
              updatedAt: DateTime.utc(2026, 12, 10),
            ),
          );
        }

        // Compute balances in entry order and reversed order (Invariant 7)
        final balA = BalanceCalculator.compute(
          members: members,
          expenses: expenses,
          settlements: const [],
        );
        final balB = BalanceCalculator.compute(
          members: members,
          expenses: expenses.reversed.toList(),
          settlements: const [],
        );

        // Invariant 3: sum of nets == 0
        expect(balA.members.fold<int>(0, (a, b) => a + b.netPaise), 0);
        for (var i = 0; i < members.length; i++) {
          expect(balA.members[i].netPaise, balB.members[i].netPaise);
        }

        // Invariant 6: applying settlement plan drives every net to 0 in <= nonZero - 1 transfers
        final nonZeroCount = balA.members.where((m) => m.netPaise != 0).length;
        final plan = SettlementPlanner.buildPlan(balA.members);
        if (nonZeroCount == 0) {
          expect(plan, isEmpty);
        } else {
          expect(plan.length <= nonZeroCount - 1, isTrue);
        }

        final simulatedSettlements = [
          for (var i = 0; i < plan.length; i++)
            Settlement(
              id: 'stl_$i',
              groupId: 'grp_1',
              fromMemberId: plan[i].fromMember.id,
              toMemberId: plan[i].toMember.id,
              amountPaise: plan[i].amountPaise,
              settledOn: '2026-12-11',
              createdById: plan[i].fromMember.id,
              idempotencyKey: 'sk_$i',
              createdAt: DateTime.utc(2026, 12, 11),
            ),
        ];

        final afterSettled = BalanceCalculator.compute(
          members: members,
          expenses: expenses,
          settlements: simulatedSettlements,
        );
        for (final m in afterSettled.members) {
          expect(m.netPaise, 0);
        }
      }
    });
  });

  group('Loan calculations (Section F8)', () {
    test('calculates outstanding, overdue, and person net position', () {
      final contact = Contact(
        id: 'c1',
        ownerId: 'u1',
        name: 'Rohan',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      final loans = [
        Loan(
          id: 'l1',
          ownerId: 'u1',
          contactId: 'c1',
          direction: LoanDirection.lent,
          principalPaise: 500000,
          openedOn: '2026-12-01',
          dueOn: '2026-12-05',
          idempotencyKey: 'lk1',
          createdAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
        Loan(
          id: 'l2',
          ownerId: 'u1',
          contactId: 'c1',
          direction: LoanDirection.borrowed,
          principalPaise: 120000,
          openedOn: '2026-12-02',
          idempotencyKey: 'lk2',
          createdAt: DateTime.utc(2026, 12, 2),
          updatedAt: DateTime.utc(2026, 12, 2),
        ),
      ];
      final payments = [
        LoanPayment(
          id: 'p1',
          loanId: 'l1',
          amountPaise: 150000,
          paidOn: '2026-12-04',
          idempotencyKey: 'pk1',
          createdAt: DateTime.utc(2026, 12, 4),
        ),
      ];

      final summary = LoanCalculator.summarizeContact(
        contact: contact,
        loans: loans,
        payments: payments,
        todayYmd: '2026-12-11',
      );
      expect(summary.outstandingLentPaise, 350000);
      expect(summary.outstandingBorrowedPaise, 120000);
      expect(summary.netPositionPaise, 230000);
      expect(summary.hasOverdue, isTrue);
    });
  });
}
