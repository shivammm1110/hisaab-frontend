import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/group_header_shell.dart';

class GroupBalancesScreen extends ConsumerStatefulWidget {
  const GroupBalancesScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupBalancesScreen> createState() =>
      _GroupBalancesScreenState();
}

class _GroupBalancesScreenState extends ConsumerState<GroupBalancesScreen> {
  final Set<String> _busySettlementIds = <String>{};

  Future<void> _respondSettlement(
    Settlement s, {
    required bool accept,
    String? reason,
  }) async {
    if (_busySettlementIds.contains(s.id)) return;
    setState(() => _busySettlementIds.add(s.id));
    try {
      final repo = ref.read(groupRepoProvider);
      if (accept) {
        await repo.confirmSettlement(
          groupId: widget.groupId,
          settlementId: s.id,
        );
      } else {
        await repo.rejectSettlement(
          groupId: widget.groupId,
          settlementId: s.id,
          note: reason,
        );
      }
      await ref.read(notificationRepoProvider).refresh();
      ref.read(dataRevisionProvider.notifier).bump();
      if (mounted) {
        showAppMessage(
          context,
          accept
              ? 'Settlement accepted. Balances updated.'
              : 'Settlement request rejected.',
        );
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _busySettlementIds.remove(s.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final groupId = widget.groupId;

    return GroupHeaderScaffold(
      groupId: groupId,
      activeTab: GroupSectionTab.balances,
      sliverBuilder: (context, detail) {
        final plan = detail.settlementPlan;
        final balances = detail.balances.members;
        final memberById = {for (final m in detail.members) m.id: m};
        final pendingForMe = detail.pendingRequestsForCaller;
        final isReadOnly = detail.group.isArchived || detail.group.isDeleted;

        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pendingForMe.isNotEmpty) ...[
                    Text(
                      'Confirmation requests for you',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    for (final s in pendingForMe)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SoftCard(
                          color: ext.warningSurface,
                          borderColor:
                              ext.warningColor.withValues(alpha: 0.35),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${memberById[s.fromMemberId]?.displayName ?? 'Member'} sent a settlement request',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  Text(
                                    Money.formatInr(s.amountPaise),
                                    style: tabularStyle(
                                      Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${memberById[s.fromMemberId]?.displayName ?? 'Member'} → You (${memberById[s.toMemberId]?.displayName ?? 'You'})${s.note.isNotEmpty ? ' · ${s.note}' : ''} · Verify receipt',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 10),
                              SettlementDecisionActions(
                                settlementId: s.id,
                                isBusy: _busySettlementIds.contains(s.id) ||
                                    isReadOnly,
                                onAccept: () =>
                                    _respondSettlement(s, accept: true),
                                onReject: (reason) => _respondSettlement(
                                  s,
                                  accept: false,
                                  reason: reason,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Suggested settlement plan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            context.push('/groups/$groupId/settle'),
                        icon: const Icon(Icons.history_rounded, size: 17),
                        label: Text('History (${detail.settlements.length})'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (plan.isEmpty)
                    SoftCard(
                      color: ext.positiveSurface,
                      borderColor: ext.positiveColor.withValues(alpha: 0.35),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            color: ext.positiveColor,
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'All settled up',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(color: ext.positiveColor),
                                ),
                                Text(
                                  'Every member’s net balance is ₹0.00.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (!isReadOnly)
                            TextButton(
                              onPressed: () =>
                                  context.push('/groups/$groupId/settle'),
                              child: const Text('Record entry'),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (plan.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              sliver: SliverList.separated(
                itemCount: plan.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  final step = plan[idx];
                  return SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            MemberAvatar(
                              initials: step.fromMember.initials,
                              size: 36,
                              isPlaceholder: step.fromMember.isPlaceholder,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: RichText(
                                text: TextSpan(
                                  style: Theme.of(context).textTheme.bodyLarge,
                                  children: [
                                    TextSpan(
                                      text: step.fromMember.displayName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const TextSpan(text: ' pays '),
                                    TextSpan(
                                      text: step.toMember.displayName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Text(
                              Money.formatInr(step.amountPaise),
                              style: tabularStyle(
                                Theme.of(context).textTheme.titleLarge?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Builder(
                              builder: (context) {
                                final existingPending = detail.settlements
                                    .where(
                                      (s) =>
                                          s.isPending &&
                                          s.fromMemberId ==
                                              step.fromMember.id &&
                                          s.toMemberId == step.toMember.id,
                                    )
                                    .firstOrNull;
                                if (existingPending != null) {
                                  final canConfirmAsRecipient =
                                      existingPending.toMemberId ==
                                              detail.callerMember.id &&
                                          existingPending
                                                  .effectiveRequestedByMemberId !=
                                              detail.callerMember.id &&
                                          !isReadOnly;
                                  if (canConfirmAsRecipient) {
                                    final isBusy = _busySettlementIds
                                        .contains(existingPending.id);
                                    return SettlementDecisionActions(
                                      settlementId: existingPending.id,
                                      compact: true,
                                      isBusy: isBusy,
                                      onAccept: () => _respondSettlement(
                                        existingPending,
                                        accept: true,
                                      ),
                                      onReject: (reason) => _respondSettlement(
                                        existingPending,
                                        accept: false,
                                        reason: reason,
                                      ),
                                    );
                                  }
                                  return PillBadge(
                                    label:
                                        'Pending ${step.toMember.displayName}’s confirmation',
                                    backgroundColor: ext.warningSurface,
                                    textColor: ext.warningColor,
                                    icon: Icons.schedule_rounded,
                                  );
                                }
                                if (!isReadOnly &&
                                    step.fromMember.id ==
                                        detail.callerMember.id) {
                                  return FilledButton.tonalIcon(
                                    onPressed: () {
                                      final uri = Uri(
                                        path: '/groups/$groupId/settle',
                                        queryParameters: {
                                          'from': step.fromMember.id,
                                          'to': step.toMember.id,
                                          'amount': '${step.amountPaise}',
                                        },
                                      );
                                      context.push(uri.toString());
                                    },
                                    icon: const Icon(
                                      Icons.send_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Send settlement'),
                                  );
                                }
                                return const SizedBox.shrink();
                              },
                            ),
                            if (!isReadOnly &&
                                step.fromMember.isActive &&
                                step.fromMember.id != detail.callerMember.id &&
                                !step.fromMember.isPlaceholder)
                              OutlinedButton.icon(
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(groupRepoProvider)
                                        .sendPaymentReminder(
                                          groupId: groupId,
                                          debtorMemberId: step.fromMember.id,
                                          amountPaise: step.amountPaise,
                                        );
                                    ref
                                        .read(dataRevisionProvider.notifier)
                                        .bump();
                                    if (context.mounted) {
                                      showAppMessage(
                                        context,
                                        'Reminder sent to ${step.fromMember.displayName}.',
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) showAppError(context, e);
                                  }
                                },
                                icon: const Icon(
                                  Icons.notifications_active_outlined,
                                  size: 17,
                                ),
                                label: const Text('Remind'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            sliver: SliverToBoxAdapter(
              child: Text(
                'Per-member breakdown',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            sliver: SliverList.separated(
              itemCount: balances.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, idx) {
                final b = balances[idx];
                return SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          MemberAvatar(
                            initials: b.member.initials,
                            size: 38,
                            isPlaceholder: b.member.isPlaceholder,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      b.member.id == detail.callerMember.id
                                          ? '${b.member.displayName} (You)'
                                          : b.member.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    if (!b.member.isActive)
                                      PillBadge(
                                        label:
                                            b.member.status == MemberStatus.left
                                                ? 'Left'
                                                : 'Removed',
                                        backgroundColor: ext.softSurface,
                                        textColor: ext.mutedText,
                                      ),
                                  ],
                                ),
                                Text(
                                  'Contribution ${b.contributionPercent.toStringAsFixed(1)}%',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          BalanceBadge(
                            netPaise: b.netPaise,
                            positivePrefix: '+',
                            negativePrefix: '−',
                            zeroLabel: '₹0.00',
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (b.contributionPercent / 100).clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: ext.softSurface,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          Text(
                            'Paid ${Money.formatInr(b.paidPaise)}',
                            style: tabularStyle(
                              Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          Text(
                            'Share ${Money.formatInr(b.owedPaise)}',
                            style: tabularStyle(
                              Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          if (b.outSettlementPaise > 0 ||
                              b.inSettlementPaise > 0)
                            Text(
                              'Settled ${Money.formatInr(b.outSettlementPaise - b.inSettlementPaise, showSign: true)}',
                              style: tabularStyle(
                                Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ];
      },
    );
  }
}
