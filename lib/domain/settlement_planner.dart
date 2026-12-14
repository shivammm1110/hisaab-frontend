import 'dart:math';

import 'balance_calculator.dart';
import 'models.dart';

class SettlementSuggestion {
  const SettlementSuggestion({
    required this.fromMember,
    required this.toMember,
    required this.amountPaise,
  });

  final GroupMember fromMember;
  final GroupMember toMember;
  final int amountPaise;
}

class _PartyBalance {
  _PartyBalance({
    required this.member,
    required this.f3Index,
    required this.amountPaise,
  });

  final GroupMember member;
  final int f3Index;
  int amountPaise;
}

abstract final class SettlementPlanner {
  /// Computes the minimal "who pays whom" settlement plan (Section F6).
  /// Guarantees <= (nonZeroMembers - 1) transfers and clears every net to 0.
  static List<SettlementSuggestion> buildPlan(List<MemberBalance> orderedBalances) {
    final creditors = <_PartyBalance>[];
    final debtors = <_PartyBalance>[];

    for (var i = 0; i < orderedBalances.length; i++) {
      final b = orderedBalances[i];
      if (b.netPaise > 0) {
        creditors.add(
          _PartyBalance(member: b.member, f3Index: i, amountPaise: b.netPaise),
        );
      } else if (b.netPaise < 0) {
        debtors.add(
          _PartyBalance(member: b.member, f3Index: i, amountPaise: -b.netPaise),
        );
      }
    }

    int compareParties(_PartyBalance a, _PartyBalance b) {
      final amtCmp = b.amountPaise.compareTo(a.amountPaise);
      if (amtCmp != 0) return amtCmp;
      return a.f3Index.compareTo(b.f3Index); // Tie-break by F3 order.
    }

    creditors.sort(compareParties);
    debtors.sort(compareParties);

    final plan = <SettlementSuggestion>[];
    while (creditors.isNotEmpty && debtors.isNotEmpty) {
      final debtor = debtors.first;
      final creditor = creditors.first;
      final transfer = min(debtor.amountPaise, creditor.amountPaise);

      plan.add(
        SettlementSuggestion(
          fromMember: debtor.member,
          toMember: creditor.member,
          amountPaise: transfer,
        ),
      );

      debtor.amountPaise -= transfer;
      creditor.amountPaise -= transfer;

      if (debtor.amountPaise == 0) {
        debtors.removeAt(0);
      }
      if (creditor.amountPaise == 0) {
        creditors.removeAt(0);
      }

      if (debtors.isNotEmpty) debtors.sort(compareParties);
      if (creditors.isNotEmpty) creditors.sort(compareParties);
    }

    return plan;
  }
}
