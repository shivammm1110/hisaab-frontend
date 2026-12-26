import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  static const int _pageSize = 30;

  final Set<String> _busySettlementIds = <String>{};
  int _visibleLimit = _pageSize;

  Future<void> _respondToSettlementRequest(
    NotificationItem n, {
    required bool confirm,
    String? reason,
  }) async {
    final groupId = n.groupId;
    final settlementId =
        n.metadata?['settlementId'] as String? ?? n.entityId;
    if (groupId == null || settlementId == null) return;
    if (_busySettlementIds.contains(settlementId)) return;

    setState(() => _busySettlementIds.add(settlementId));
    try {
      final groupRepo = ref.read(groupRepoProvider);
      if (confirm) {
        await groupRepo.confirmSettlement(
          groupId: groupId,
          settlementId: settlementId,
        );
      } else {
        await groupRepo.rejectSettlement(
          groupId: groupId,
          settlementId: settlementId,
          note: reason,
        );
      }
      await ref.read(notificationRepoProvider).refresh();
      ref.read(dataRevisionProvider.notifier).bump();
      if (mounted) {
        showAppMessage(
          context,
          confirm
              ? 'Settlement accepted. Balances and totals updated.'
              : 'Settlement request rejected.',
        );
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _busySettlementIds.remove(settlementId));
    }
  }

  bool _isPendingSettlementForUser(NotificationItem item) {
    if (item.type != NotificationType.settlementRequest) return false;
    final groupId = item.groupId;
    final settlementId =
        item.metadata?['settlementId'] as String? ?? item.entityId;
    if (groupId != null && settlementId != null) {
      try {
        final detail = ref.read(groupRepoProvider).getGroupDetail(groupId);
        final match =
            detail.settlements.where((s) => s.id == settlementId).firstOrNull;
        if (match != null) {
          return match.isPending &&
              match.toMemberId == detail.callerMember.id &&
              match.effectiveRequestedByMemberId != detail.callerMember.id;
        }
      } catch (_) {
        // Group may not be cached locally yet; fall back to notification metadata.
      }
    }
    if (item.metadata?['status'] != 'pending') return false;
    final currentUser = ref.read(authRepoProvider).currentUser;
    final fromUserId = item.metadata?['fromUserId'] as String?;
    final toUserId = item.metadata?['toUserId'] as String?;
    if (currentUser != null && fromUserId == currentUser.id) return false;
    if (currentUser != null && toUserId != null) {
      return toUserId == currentUser.id;
    }
    return true;
  }

  SettlementStatus? _resolveSettlementBadge(NotificationItem item) {
    if (item.type == NotificationType.settlementConfirmed) {
      return SettlementStatus.completed;
    }
    if (item.type == NotificationType.settlementRejected) {
      return SettlementStatus.rejected;
    }
    if (item.type == NotificationType.settlementRequest) {
      final groupId = item.groupId;
      final settlementId =
          item.metadata?['settlementId'] as String? ?? item.entityId;
      if (groupId != null && settlementId != null) {
        try {
          final detail = ref.read(groupRepoProvider).getGroupDetail(groupId);
          final match = detail.settlements
              .where((s) => s.id == settlementId)
              .firstOrNull;
          if (match != null) return match.status;
        } catch (_) {}
      }
      return SettlementStatusBadge.fromRaw(item.metadata?['status']) ??
          SettlementStatus.pending;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(tabSyncProvider.notifier).syncTab(
            AppTabSyncTarget.notifications,
            skipIfTriggeredRecently: true,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final repo = ref.watch(notificationRepoProvider);
    final items = repo.listNotifications();
    final unreadCount = items.where((n) => n.isUnread).length;
    final ext = context.hisaab;

    final visibleCount =
        items.length < _visibleLimit ? items.length : _visibleLimit;
    final visibleItems = items.take(visibleCount).toList();
    final remainingCount = items.length - visibleItems.length;

    final grouped = <String, List<NotificationItem>>{};
    for (final n in visibleItems) {
      final day = CalendarDate.fromDateTime(n.createdAt.toLocal());
      grouped.putIfAbsent(day, () => []).add(n);
    }
    final days = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    final flatRows = <({
      String? dayHeader,
      NotificationItem? item,
      bool isFirst,
      bool isLast,
    })>[];
    for (final day in days) {
      flatRows.add((dayHeader: day, item: null, isFirst: false, isLast: false));
      final dayItems = grouped[day]!;
      for (var i = 0; i < dayItems.length; i++) {
        flatRows.add((
          dayHeader: null,
          item: dayItems[i],
          isFirst: i == 0,
          isLast: i == dayItems.length - 1,
        ));
      }
    }

    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (remainingCount > 0 &&
              notification.metrics.pixels >=
                  notification.metrics.maxScrollExtent - 320) {
            setState(() => _visibleLimit += _pageSize);
          }
          return false;
        },
        child: RefreshIndicator(
          onRefresh: () => ref
              .read(tabSyncProvider.notifier)
              .syncTab(AppTabSyncTarget.notifications),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                sliver: SliverToBoxAdapter(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Notifications',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      if (unreadCount > 0)
                        TextButton.icon(
                          onPressed: () async {
                            try {
                              await repo.markAllRead();
                              ref.read(dataRevisionProvider.notifier).bump();
                            } catch (e) {
                              if (context.mounted) showAppError(context, e);
                            }
                          },
                          icon: const Icon(Icons.done_all_rounded, size: 18),
                          label: const Text('Mark all read'),
                        ),
                    ],
                  ),
                ),
              ),
              if (items.isEmpty)
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 40),
                  sliver: SliverToBoxAdapter(
                    child: EmptyStateCard(
                      icon: Icons.notifications_none_rounded,
                      title: 'All caught up',
                      subtitle:
                          'Group expenses, settlements, and member updates appear here.',
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    remainingCount > 0 ? 12 : 40,
                  ),
                  sliver: SliverList.builder(
                    itemCount: flatRows.length,
                    itemBuilder: (context, index) {
                      final row = flatRows[index];
                      if (row.dayHeader != null) {
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            4,
                            index == 0 ? 6 : 16,
                            4,
                            6,
                          ),
                          child: Text(
                            CalendarDate.formatFriendlyDay(row.dayHeader!),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(color: ext.mutedText),
                          ),
                        );
                      }
                      final n = row.item!;
                      final settlementId =
                          n.metadata?['settlementId'] as String? ??
                              n.entityId ??
                              '';
                      final canRespond = _isPendingSettlementForUser(n);
                      return GroupedCardItemSlot(
                        key: ValueKey(n.id),
                        isFirst: row.isFirst,
                        isLast: row.isLast,
                        child: _NotificationRow(
                          item: n,
                          settlementStatus: _resolveSettlementBadge(n),
                          canRespond: canRespond,
                          isBusy: _busySettlementIds.contains(settlementId),
                          onConfirm: () => _respondToSettlementRequest(
                            n,
                            confirm: true,
                          ),
                          onReject: (reason) => _respondToSettlementRequest(
                            n,
                            confirm: false,
                            reason: reason,
                          ),
                          onTap: canRespond
                              ? null
                              : () async {
                                  try {
                                    await repo.deleteNotification(n.id);
                                    ref
                                        .read(dataRevisionProvider.notifier)
                                        .bump();
                                  } catch (e) {
                                    if (context.mounted) {
                                      showAppError(context, e);
                                    }
                                  }
                                  if (!context.mounted) return;
                                  _deepLink(context, n);
                                },
                        ),
                      );
                    },
                  ),
                ),
              if (remainingCount > 0)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  sliver: SliverToBoxAdapter(
                    child: LoadMoreListFooter(
                      remainingCount: remainingCount,
                      onLoadMore: () =>
                          setState(() => _visibleLimit += _pageSize),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _deepLink(BuildContext context, NotificationItem n) {
    if (n.groupId == null) return;
    if (n.entityType == 'expense' && n.entityId != null) {
      context.push('/groups/${n.groupId}/expenses/${n.entityId}');
    } else if (n.entityType == 'settlement') {
      context.go('/groups/${n.groupId}/settle');
    } else if (n.entityType == 'balances') {
      context.go('/groups/${n.groupId}/balances');
    } else if (n.entityType == 'members') {
      context.go('/groups/${n.groupId}/members');
    } else {
      context.go('/groups/${n.groupId}');
    }
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required this.item,
    required this.settlementStatus,
    required this.canRespond,
    required this.isBusy,
    required this.onConfirm,
    required this.onReject,
    required this.onTap,
  });

  final NotificationItem item;
  final SettlementStatus? settlementStatus;
  final bool canRespond;
  final bool isBusy;
  final Future<void> Function() onConfirm;
  final Future<void> Function(String reason) onReject;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final meta = item.metadata;
    final iconData = switch (item.type) {
      NotificationType.paymentReminder => Icons.notifications_active_rounded,
      NotificationType.settlementRequest => Icons.pending_actions_rounded,
      NotificationType.settlementConfirmed => Icons.check_circle_rounded,
      NotificationType.settlementRejected => Icons.cancel_outlined,
      _ => Icons.receipt_long_rounded,
    };

    final amountPaise = (meta?['amountPaise'] as num?)?.toInt();
    final requestedBy = meta?['requestedByName'] as String?;
    final payerName = meta?['payerName'] as String?;
    final receiverName = meta?['receiverName'] as String?;
    final groupName = meta?['groupName'] as String?;
    final rejectionReason = meta?['rejectionReason'] as String?;
    final settlementId =
        meta?['settlementId'] as String? ?? item.entityId ?? item.id;

    return InkWell(
      onTap: onTap,
      child: Container(
        color: item.isUnread ? primary.withValues(alpha: 0.06) : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: item.isUnread
                  ? Theme.of(context).colorScheme.secondary
                  : context.hisaab.softSurface,
              child: Icon(
                iconData,
                size: 19,
                color: item.isUnread ? primary : context.hisaab.mutedText,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                fontWeight: item.isUnread
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                        ),
                      ),
                      if (settlementStatus != null) ...[
                        const SizedBox(width: 6),
                        SettlementStatusBadge(status: settlementStatus!),
                      ],
                      if (item.isUnread) ...[
                        const SizedBox(width: 6),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(item.body, style: Theme.of(context).textTheme.bodyMedium),
                  if (item.type == NotificationType.settlementRequest &&
                      meta != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.hisaab.softSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          if (requestedBy != null)
                            Text(
                              'Requested by: $requestedBy',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (payerName != null)
                            Text(
                              'Payer: $payerName',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (receiverName != null)
                            Text(
                              'Receiver: $receiverName',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (amountPaise != null)
                            Text(
                              'Amount: ${Money.formatInr(amountPaise)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          if (groupName != null)
                            Text(
                              'Group: $groupName',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (item.type == NotificationType.settlementRejected &&
                      rejectionReason != null &&
                      rejectionReason.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: context.hisaab.negativeSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Rejection reason: ${rejectionReason.trim()}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.hisaab.negativeColor,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ],
                  if (canRespond) ...[
                    const SizedBox(height: 10),
                    SettlementDecisionActions(
                      settlementId: settlementId,
                      isBusy: isBusy,
                      onAccept: onConfirm,
                      onReject: onReject,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
