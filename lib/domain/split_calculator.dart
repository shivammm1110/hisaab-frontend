import 'errors.dart';
import 'models.dart';
import 'money.dart';

class SplitParticipantInput {
  const SplitParticipantInput({
    required this.memberId,
    this.exactPaise,
    this.percentBp,
    this.shares,
  });

  final String memberId;
  final int? exactPaise;
  final int? percentBp;
  final int? shares;
}

abstract final class SplitCalculator {
  /// Orders members deterministically by (joinedAt, id) per Section F3.1.
  static List<GroupMember> orderMembers(Iterable<GroupMember> members) {
    final sorted = members.toList()
      ..sort((a, b) {
        final cmp = a.joinedAt.compareTo(b.joinedAt);
        if (cmp != 0) return cmp;
        return a.id.compareTo(b.id);
      });
    return sorted;
  }

  /// Validates that payers are non-empty, unique, strictly positive, and sum to [totalPaise].
  static List<ExpensePayer> validatePayers({
    required int totalPaise,
    required List<ExpensePayer> payers,
    required Set<String> validMemberIds,
  }) {
    if (totalPaise < Money.minPaise || totalPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Total amount must be between ₹0.01 and ${Money.formatInr(Money.maxPaise)}.',
        field: 'totalPaise',
      );
    }
    if (payers.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Select at least one payer.',
        field: 'payers',
      );
    }

    final seen = <String>{};
    var sum = 0;
    for (final payer in payers) {
      if (!validMemberIds.contains(payer.memberId)) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Payer must be an active member of this group.',
          field: 'payers',
        );
      }
      if (!seen.add(payer.memberId)) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Duplicate payer selected.',
          field: 'payers',
        );
      }
      if (payer.paidPaise <= 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Each payer amount must be positive.',
          field: 'payers',
        );
      }
      sum += payer.paidPaise;
    }

    if (sum != totalPaise) {
      throw AppException(
        AppErrorCode.splitMismatch,
        'Payer amounts (${Money.formatInr(sum)}) must equal total (${Money.formatInr(totalPaise)}).',
        field: 'payers',
      );
    }
    return payers;
  }

  /// Computes normalized [ExpenseSplit] list in F3 member order.
  /// Always recomputes on the server/service regardless of client-computed values.
  static List<ExpenseSplit> computeSplits({
    required int totalPaise,
    required SplitType splitType,
    required List<SplitParticipantInput> inputs,
    required List<GroupMember> orderedGroupMembers,
  }) {
    if (totalPaise < Money.minPaise || totalPaise > Money.maxPaise) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Total amount must be between ₹0.01 and ${Money.formatInr(Money.maxPaise)}.',
        field: 'totalPaise',
      );
    }
    if (inputs.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Select at least one participant.',
        field: 'splits',
      );
    }

    final inputById = <String, SplitParticipantInput>{};
    for (final input in inputs) {
      if (inputById.containsKey(input.memberId)) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Duplicate participant in split.',
          field: 'splits',
        );
      }
      inputById[input.memberId] = input;
    }

    // Order participants strictly according to F3 (joinedAt, then id).
    final orderedParticipants = <SplitParticipantInput>[];
    for (final member in orderMembers(orderedGroupMembers)) {
      final match = inputById.remove(member.id);
      if (match != null) {
        orderedParticipants.add(match);
      }
    }
    if (inputById.isNotEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'All split participants must be active members of this group.',
        field: 'splits',
      );
    }

    final n = orderedParticipants.length;

    switch (splitType) {
      case SplitType.equal:
        final base = totalPaise ~/ n;
        final remainder = totalPaise - base * n;
        return List<ExpenseSplit>.generate(n, (i) {
          final owed = base + (i < remainder ? 1 : 0);
          return ExpenseSplit(
            memberId: orderedParticipants[i].memberId,
            owedPaise: owed,
          );
        });

      case SplitType.exact:
        var sum = 0;
        var hasPositive = false;
        final result = <ExpenseSplit>[];
        for (final p in orderedParticipants) {
          final exact = p.exactPaise ?? 0;
          if (exact < 0) {
            throw AppException(
              AppErrorCode.validationFailed,
              'Split amount cannot be negative.',
              field: 'splits',
            );
          }
          if (exact > 0) hasPositive = true;
          sum += exact;
          result.add(ExpenseSplit(memberId: p.memberId, owedPaise: exact));
        }
        if (!hasPositive || sum != totalPaise) {
          throw AppException(
            AppErrorCode.splitMismatch,
            'Exact split amounts (${Money.formatInr(sum)}) must add up to ${Money.formatInr(totalPaise)}.',
            field: 'splits',
          );
        }
        return result;

      case SplitType.percentage:
        var totalBp = 0;
        final bpList = <int>[];
        for (final p in orderedParticipants) {
          final bp = p.percentBp ?? 0;
          if (bp < 0 || bp > 10000) {
            throw AppException(
              AppErrorCode.validationFailed,
              'Percentage must be between 0% and 100%.',
              field: 'splits',
            );
          }
          totalBp += bp;
          bpList.add(bp);
        }
        if (totalBp != 10000) {
          throw AppException(
            AppErrorCode.splitMismatch,
            'Percentages (${(totalBp / 100).toStringAsFixed(2)}%) must add up to 100%.',
            field: 'splits',
          );
        }
        final allocated = _largestRemainderAllocate(
          totalPaise: totalPaise,
          weights: bpList,
          divisor: 10000,
        );
        return List<ExpenseSplit>.generate(n, (i) {
          return ExpenseSplit(
            memberId: orderedParticipants[i].memberId,
            owedPaise: allocated[i],
            percentBp: bpList[i],
          );
        });

      case SplitType.shares:
        var totalShares = 0;
        final sharesList = <int>[];
        for (final p in orderedParticipants) {
          final s = p.shares ?? 0;
          if (s < 1 || s > 100) {
            throw AppException(
              AppErrorCode.validationFailed,
              'Shares must be a whole number between 1 and 100.',
              field: 'splits',
            );
          }
          totalShares += s;
          sharesList.add(s);
        }
        if (totalShares <= 0) {
          throw AppException(
            AppErrorCode.splitMismatch,
            'Total shares must be positive.',
            field: 'splits',
          );
        }
        final allocated = _largestRemainderAllocate(
          totalPaise: totalPaise,
          weights: sharesList,
          divisor: totalShares,
        );
        return List<ExpenseSplit>.generate(n, (i) {
          return ExpenseSplit(
            memberId: orderedParticipants[i].memberId,
            owedPaise: allocated[i],
            shares: sharesList[i],
          );
        });
    }
  }

  /// Largest-remainder integer allocation per Section F4.
  static List<int> _largestRemainderAllocate({
    required int totalPaise,
    required List<int> weights,
    required int divisor,
  }) {
    final n = weights.length;
    final floors = List<int>.filled(n, 0);
    final remainders = List<int>.filled(n, 0);
    var sumFloors = 0;

    for (var i = 0; i < n; i++) {
      final numerator = totalPaise * weights[i];
      final floorVal = numerator ~/ divisor;
      floors[i] = floorVal;
      remainders[i] = numerator % divisor;
      sumFloors += floorVal;
    }

    final shortfall = totalPaise - sumFloors;
    if (shortfall > 0) {
      final indices = List<int>.generate(n, (i) => i)
        ..sort((a, b) {
          final remCmp = remainders[b].compareTo(remainders[a]);
          if (remCmp != 0) return remCmp;
          return a.compareTo(b); // Earlier in F3 order breaks ties.
        });
      for (var k = 0; k < shortfall; k++) {
        floors[indices[k]] += 1;
      }
    }
    return floors;
  }
}
