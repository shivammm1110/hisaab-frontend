import 'models.dart';
import 'split_calculator.dart';

class MemberBalance {
  const MemberBalance({
    required this.member,
    required this.paidPaise,
    required this.owedPaise,
    required this.outSettlementPaise,
    required this.inSettlementPaise,
    required this.netPaise,
    required this.contributionPercent,
  });

  final GroupMember member;
  final int paidPaise;
  final int owedPaise;
  final int outSettlementPaise;
  final int inSettlementPaise;
  final int netPaise;
  final double contributionPercent;
}

class GroupBalancesSummary {
  const GroupBalancesSummary({
    required this.groupTotalPaise,
    required this.outstandingPaise,
    required this.members,
  });

  final int groupTotalPaise;
  final int outstandingPaise;
  final List<MemberBalance> members;

  MemberBalance? byMemberId(String memberId) {
    for (final m in members) {
      if (m.member.id == memberId) return m;
    }
    return null;
  }
}

enum ExpenseImpactKind { lent, borrowed, settled, notInvolved }

class ExpenseImpact {
  const ExpenseImpact({
    required this.kind,
    required this.netPaise,
  });

  final ExpenseImpactKind kind;
  final int netPaise;
}

abstract final class BalanceCalculator {
  /// Derives group balances on read from live expenses and settlements (Section F1 & F5).
  static GroupBalancesSummary compute({
    required List<GroupMember> members,
    required List<Expense> expenses,
    required List<Settlement> settlements,
  }) {
    final ordered = SplitCalculator.orderMembers(members);
    final paidBy = <String, int>{};
    final owedBy = <String, int>{};
    final outBy = <String, int>{};
    final inBy = <String, int>{};

    var groupTotal = 0;
    for (final e in expenses) {
      if (e.isDeleted) continue;
      groupTotal += e.totalPaise;
      for (final p in e.payers) {
        paidBy[p.memberId] = (paidBy[p.memberId] ?? 0) + p.paidPaise;
      }
      for (final s in e.splits) {
        owedBy[s.memberId] = (owedBy[s.memberId] ?? 0) + s.owedPaise;
      }
    }

    for (final s in settlements) {
      if (!s.isCompleted) continue;
      outBy[s.fromMemberId] = (outBy[s.fromMemberId] ?? 0) + s.amountPaise;
      inBy[s.toMemberId] = (inBy[s.toMemberId] ?? 0) + s.amountPaise;
    }

    final result = <MemberBalance>[];
    var sumNet = 0;
    var outstanding = 0;

    for (final m in ordered) {
      final paid = paidBy[m.id] ?? 0;
      final owed = owedBy[m.id] ?? 0;
      final outAmt = outBy[m.id] ?? 0;
      final inAmt = inBy[m.id] ?? 0;
      final net = paid - owed + outAmt - inAmt;
      sumNet += net;
      if (net > 0) outstanding += net;

      final contrib =
          groupTotal == 0 ? 0.0 : (paid * 100.0) / groupTotal;

      result.add(
        MemberBalance(
          member: m,
          paidPaise: paid,
          owedPaise: owed,
          outSettlementPaise: outAmt,
          inSettlementPaise: inAmt,
          netPaise: net,
          contributionPercent: contrib,
        ),
      );
    }

    assert(sumNet == 0, 'Invariant failed: sum of member nets must be 0, got $sumNet');

    return GroupBalancesSummary(
      groupTotalPaise: groupTotal,
      outstandingPaise: outstanding,
      members: result,
    );
  }

  /// Computes how a single expense affects [memberId] for display on GR-03.
  static ExpenseImpact impactForMember(Expense expense, String memberId) {
    var paid = 0;
    var owed = 0;
    var involved = false;

    for (final p in expense.payers) {
      if (p.memberId == memberId) {
        paid += p.paidPaise;
        involved = true;
      }
    }
    for (final s in expense.splits) {
      if (s.memberId == memberId) {
        owed += s.owedPaise;
        involved = true;
      }
    }

    if (!involved) {
      return const ExpenseImpact(kind: ExpenseImpactKind.notInvolved, netPaise: 0);
    }
    final net = paid - owed;
    if (net > 0) {
      return ExpenseImpact(kind: ExpenseImpactKind.lent, netPaise: net);
    }
    if (net < 0) {
      return ExpenseImpact(kind: ExpenseImpactKind.borrowed, netPaise: -net);
    }
    return const ExpenseImpact(kind: ExpenseImpactKind.settled, netPaise: 0);
  }
}
