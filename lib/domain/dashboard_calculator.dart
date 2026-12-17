import '../data/repositories.dart';
import 'dates.dart';
import 'models.dart';

/// Pure domain calculation for Home tab totals, 6-month trend, category slices,
/// and recent group activities. Matches backend `computeDashboardGroupContribution`:
/// - Income = active personal income + confirmed incoming group settlements
/// - Expenses = active personal expenses + actual group expense amounts paid
///   by the user (`payers[].paidPaise`), without counting outgoing settlements or
///   double-counting activity entries; pending/rejected settlements are excluded.
abstract final class DashboardCalculator {
  static DashboardData compute({
    required String monthKey,
    required PersonalRepository personalRepo,
    required GroupRepository groupRepo,
  }) {
    final allPersonal = personalRepo.listTransactions();
    final activeGroups = groupRepo.listGroups(status: GroupStatus.active);
    final allGroups = groupRepo.listGroups();

    final catById = {
      for (final c in personalRepo.listCategories(includeArchived: true))
        c.id: c,
    };

    var groupOwedToYou = 0;
    var groupYouOwe = 0;
    for (final g in activeGroups) {
      if (g.callerNetPaise > 0) {
        groupOwedToYou += g.callerNetPaise;
      } else if (g.callerNetPaise < 0) {
        groupYouOwe += -g.callerNetPaise;
      }
    }

    final groupDetails = <GroupDetailData>[];
    for (final g in allGroups) {
      try {
        groupDetails.add(groupRepo.getGroupDetail(g.group.id));
      } catch (_) {
        // Group detail might not be hydrated yet during initial boot cache restore.
      }
    }

    final userMemberIds = {for (final d in groupDetails) d.callerMember.id};
    final trendMonths = CalendarDate.lastNMonths(monthKey, 6);
    final trendSet = trendMonths.toSet();

    final incomeByMonth = <String, int>{for (final mk in trendMonths) mk: 0};
    final expenseByMonth = <String, int>{for (final mk in trendMonths) mk: 0};
    final monthCatTotals = <String, int>{};

    for (final tx in allPersonal) {
      if (tx.isDeleted) continue;
      final ym = CalendarDate.monthKeyOf(tx.txnDate);
      if (tx.kind == TransactionKind.income) {
        if (trendSet.contains(ym)) {
          incomeByMonth[ym] = (incomeByMonth[ym] ?? 0) + tx.amountPaise;
        }
      } else {
        if (trendSet.contains(ym)) {
          expenseByMonth[ym] = (expenseByMonth[ym] ?? 0) + tx.amountPaise;
        }
        if (ym == monthKey) {
          monthCatTotals[tx.categoryId] =
              (monthCatTotals[tx.categoryId] ?? 0) + tx.amountPaise;
        }
      }
    }

    final allActivities = <GroupActivity>[];
    for (final detail in groupDetails) {
      for (final exp in detail.expenses) {
        if (exp.isDeleted) continue;
        var userPaid = 0;
        for (final payer in exp.payers) {
          if (userMemberIds.contains(payer.memberId)) {
            userPaid += payer.paidPaise;
          }
        }
        if (userPaid <= 0) continue;

        final ym = CalendarDate.monthKeyOf(exp.expenseDate);
        if (trendSet.contains(ym)) {
          expenseByMonth[ym] = (expenseByMonth[ym] ?? 0) + userPaid;
        }
        if (ym == monthKey) {
          monthCatTotals[exp.categoryId] =
              (monthCatTotals[exp.categoryId] ?? 0) + userPaid;
        }
      }

      for (final stl in detail.settlements) {
        if (!stl.isCompleted) continue;
        if (!userMemberIds.contains(stl.toMemberId)) continue;

        final ym = CalendarDate.monthKeyOf(stl.settledOn);
        if (trendSet.contains(ym)) {
          incomeByMonth[ym] = (incomeByMonth[ym] ?? 0) + stl.amountPaise;
        }
      }

      for (final act in detail.activities) {
        final mergedMeta = <String, dynamic>{
          if (act.metadata != null) ...act.metadata!,
          'groupName': detail.group.isDirect
              ? detail.displayTitle
              : (act.metadata?['groupName'] ?? detail.group.name),
        };
        allActivities.add(
          GroupActivity(
            id: act.id,
            groupId: act.groupId,
            actorMemberId: act.actorMemberId,
            action: act.action,
            entityType: act.entityType,
            entityId: act.entityId,
            summary: act.summary,
            metadata: mergedMeta,
            createdAt: act.createdAt,
          ),
        );
      }
    }

    allActivities.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final monthInc = incomeByMonth[monthKey] ?? 0;
    final monthExp = expenseByMonth[monthKey] ?? 0;
    final monthSummary = PersonalMonthSummary(
      monthKey: monthKey,
      incomePaise: monthInc,
      expensePaise: monthExp,
      netPaise: monthInc - monthExp,
    );

    final sixMonthTrend = trendMonths.map((mk) {
      final inc = incomeByMonth[mk] ?? 0;
      final exp = expenseByMonth[mk] ?? 0;
      return PersonalMonthSummary(
        monthKey: mk,
        incomePaise: inc,
        expensePaise: exp,
        netPaise: inc - exp,
      );
    }).toList();

    final categorySlices = monthCatTotals.entries.map((e) {
      final cat = catById[e.key] ?? fallbackCategory(e.key);
      final pct = monthExp == 0 ? 0.0 : (e.value * 100.0) / monthExp;
      return CategorySpendSlice(
        category: cat,
        amountPaise: e.value,
        percentage: pct,
      );
    }).toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));

    return DashboardData(
      monthSummary: monthSummary,
      youAreOwedGroupsPaise: groupOwedToYou,
      youOweGroupsPaise: groupYouOwe,
      loansToReceivePaise: 0,
      loansToPayPaise: 0,
      overdueLoanCount: 0,
      categorySlices: categorySlices,
      sixMonthTrend: sixMonthTrend,
      recentTransactions: allPersonal.take(5).toList(),
      recentGroupActivities: allActivities.take(15).toList(),
      topGroups: activeGroups.take(3).toList(),
      overdueLoans: const [],
      isCompletelyEmpty: allPersonal.isEmpty && allGroups.isEmpty,
    );
  }

  static List<CategorySpendSlice> buildPersonalCategorySlices(
    List<PersonalTransaction> txns,
    Map<String, Category> catById,
  ) {
    final totals = <String, int>{};
    var totalExp = 0;
    for (final t in txns) {
      if (t.isDeleted || t.kind != TransactionKind.expense) continue;
      totals[t.categoryId] = (totals[t.categoryId] ?? 0) + t.amountPaise;
      totalExp += t.amountPaise;
    }
    return totals.entries.map((e) {
      final cat = catById[e.key] ?? fallbackCategory(e.key);
      final pct = totalExp == 0 ? 0.0 : (e.value * 100.0) / totalExp;
      return CategorySpendSlice(
        category: cat,
        amountPaise: e.value,
        percentage: pct,
      );
    }).toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
  }

  static Category fallbackCategory(String id) => Category(
        id: id,
        userId: null,
        kind: TransactionKind.expense,
        name: 'Other',
        iconKey: 'category',
        colorValue: 0xFF7B7096,
        sortOrder: 99,
        createdAt: DateTime.utc(2026),
      );
}
