import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/money_input_field.dart';

class GroupSettleScreen extends ConsumerStatefulWidget {
  const GroupSettleScreen({
    super.key,
    required this.groupId,
    this.initialFromMemberId,
    this.initialToMemberId,
    this.initialAmountPaise,
  });

  final String groupId;
  final String? initialFromMemberId;
  final String? initialToMemberId;
  final int? initialAmountPaise;

  @override
  ConsumerState<GroupSettleScreen> createState() => _GroupSettleScreenState();
}

class _GroupSettleScreenState extends ConsumerState<GroupSettleScreen> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _idempotencyKey = const Uuid().v4();

  String? _fromMemberId;
  String? _toMemberId;
  String _settledOn = CalendarDate.today();
  bool _saving = false;
  bool _initialized = false;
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
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _init(GroupDetailData detail) {
    if (_initialized) return;
    _initialized = true;
    final active = detail.members.where((m) => m.isActive).toList();
    final callerId = detail.callerMember.id;
    _fromMemberId = callerId;
    final others = active.where((m) => m.id != callerId).toList();
    if (others.isNotEmpty) {
      final preferredTo = widget.initialToMemberId != null &&
              others.any((m) => m.id == widget.initialToMemberId)
          ? widget.initialToMemberId
          : detail.settlementPlan
              .where((s) => s.fromMember.id == callerId)
              .map((s) => s.toMember.id)
              .firstOrNull;
      _toMemberId = preferredTo ?? others.first.id;
    }
    if (widget.initialAmountPaise != null && widget.initialAmountPaise! > 0) {
      _amountCtrl.text = Money.toEditableString(widget.initialAmountPaise!);
    } else {
      final suggested = detail.settlementPlan
          .where((s) => s.fromMember.id == callerId && s.toMember.id == _toMemberId)
          .map((s) => s.amountPaise)
          .firstOrNull;
      if (suggested != null && suggested > 0) {
        _amountCtrl.text = Money.toEditableString(suggested);
      }
    }
  }

  Future<void> _save() async {
    if (_fromMemberId == null || _toMemberId == null) return;
    setState(() => _saving = true);
    try {
      final amountPaise = Money.parsePaise(_amountCtrl.text, field: 'amount');
      await ref.read(groupRepoProvider).recordSettlement(
            groupId: widget.groupId,
            fromMemberId: _fromMemberId!,
            toMemberId: _toMemberId!,
            amountPaise: amountPaise,
            settledOn: _settledOn,
            note: _noteCtrl.text,
            idempotencyKey: _idempotencyKey,
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      _amountCtrl.clear();
      _noteCtrl.clear();
      _idempotencyKey = const Uuid().v4();
      showAppMessage(context, 'Settlement request sent for confirmation.');
      context.go('/groups/${widget.groupId}/balances');
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final groupRepo = ref.watch(groupRepoProvider);
    final detail = groupRepo.getGroupDetail(widget.groupId);
    _init(detail);

    final activeMembers = detail.members.where((m) => m.isActive).toList();
    final otherMembers =
        activeMembers.where((m) => m.id != detail.callerMember.id).toList();
    final memberById = {for (final m in detail.members) m.id: m};
    final ext = context.hisaab;

    final enteredPaise = Money.parseNonNegativePaise(_amountCtrl.text);
    final fromId = _fromMemberId ?? detail.callerMember.id;
    final toId = _toMemberId;
    final fromNet = detail.balances.byMemberId(fromId)?.netPaise ?? 0;
    final toNet = toId != null
        ? (detail.balances.byMemberId(toId)?.netPaise ?? 0)
        : 0;
    final fromOwedPaise = fromNet < 0 ? -fromNet : 0;
    final toOwedPaise = toNet > 0 ? toNet : 0;
    var pendingOutgoing = 0;
    var pendingIncoming = 0;
    for (final st in detail.settlements) {
      if (!st.isPending) continue;
      if (st.fromMemberId == fromId) pendingOutgoing += st.amountPaise;
      if (toId != null && st.toMemberId == toId) {
        pendingIncoming += st.amountPaise;
      }
    }
    final maxAllowedPaise = (fromOwedPaise - pendingOutgoing) <
            (toOwedPaise - pendingIncoming)
        ? (fromOwedPaise - pendingOutgoing)
        : (toOwedPaise - pendingIncoming);
    final clampedMaxPaise = maxAllowedPaise < 0 ? 0 : maxAllowedPaise;
    final String? validationWarning = fromOwedPaise <= 0
        ? 'You do not have an outstanding balance to settle in this group.'
        : toId != null && toOwedPaise <= 0
            ? '${memberById[toId]?.displayName ?? 'This member'} is not owed any balance in this group.'
            : clampedMaxPaise <= 0
                ? 'Your remaining outstanding balance is already committed to pending settlement requests.'
                : enteredPaise > clampedMaxPaise
                    ? 'Amount exceeds remaining outstanding balance (${Money.formatInr(clampedMaxPaise)}).'
                    : null;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/groups/${widget.groupId}/balances');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Settlements'),
      ),
      body: Center(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            if (!detail.group.isArchived &&
                !detail.group.isDeleted &&
                activeMembers.length >= 2)
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Send settlement request',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Send a payment confirmation request to the recipient. Only they can confirm or reject receipt before balances update.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'From (Sender)',
                            ),
                            child: Text(
                              '${detail.callerMember.displayName} (You)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(Icons.arrow_forward_rounded),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: otherMembers.any((m) => m.id == _toMemberId)
                                ? _toMemberId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'To (Recipient)',
                            ),
                            items: [
                              for (final m in otherMembers)
                                DropdownMenuItem(
                                  value: m.id,
                                  child: Text(
                                    m.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() => _toMemberId = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    MoneyInputField(
                      controller: _amountCtrl,
                      large: true,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (validationWarning != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ext.warningSurface,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          validationWarning,
                          style: TextStyle(
                            color: ext.warningColor,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () async {
                              final d = await pickCalendarDate(
                                context,
                                initialYmd: _settledOn,
                              );
                              if (d != null) setState(() => _settledOn = d);
                            },
                            child: InputDecorator(
                              decoration:
                                  const InputDecoration(labelText: 'Date'),
                              child: Text(
                                CalendarDate.formatDisplay(_settledOn),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _noteCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Note (optional)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Builder(
                      builder: (context) {
                        final hasDuplicatePending = _fromMemberId != null &&
                            _toMemberId != null &&
                            detail.settlements.any(
                              (s) =>
                                  s.isPending &&
                                  s.fromMemberId == _fromMemberId &&
                                  s.toMemberId == _toMemberId,
                            );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (hasDuplicatePending) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: ext.warningSurface,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  'A pending settlement request already exists between these members.',
                                  style: TextStyle(
                                    color: ext.warningColor,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            FilledButton(
                              onPressed: (_saving ||
                                      hasDuplicatePending ||
                                      validationWarning != null)
                                  ? null
                                  : _save,
                              child: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Send settlement request'),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            Text(
              'Settlement history',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            if (detail.settlements.isEmpty)
              SoftCard(
                child: Text(
                  'No settlements recorded in this group yet.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: ext.mutedText,
                      ),
                ),
              )
            else
              SoftCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < detail.settlements.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Builder(
                        builder: (context) {
                          final s = detail.settlements[i];
                          final fromName =
                              memberById[s.fromMemberId]?.displayName ??
                                  'Member';
                          final toName =
                              memberById[s.toMemberId]?.displayName ?? 'Member';
                          final isReadOnly =
                              detail.group.isArchived || detail.group.isDeleted;
                          final canDelete = !isReadOnly &&
                              !s.isCompleted &&
                              (detail.callerMember.role != MemberRole.member ||
                                  s.createdById == detail.callerMember.id);
                          final canRespond = !isReadOnly &&
                              s.isPending &&
                              s.toMemberId == detail.callerMember.id &&
                              s.effectiveRequestedByMemberId !=
                                  detail.callerMember.id;
                          final isWaitingForRecipient = s.isPending &&
                              s.fromMemberId == detail.callerMember.id;
                          final isBusy = _busySettlementIds.contains(s.id);

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ListTile(
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '$fromName → $toName',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SettlementStatusBadge(status: s.status),
                                  ],
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${CalendarDate.formatDisplay(s.settledOn)}${s.note.isNotEmpty ? ' · ${s.note}' : ''}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (s.isRejected &&
                                        (s.rejectionReason ?? '').isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text(
                                          'Reason: ${s.rejectionReason}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: ext.negativeColor,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      Money.formatInr(s.amountPaise),
                                      style: tabularStyle(
                                        Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              color: s.isCompleted
                                                  ? ext.positiveColor
                                                  : ext.mutedText,
                                            ),
                                      ),
                                    ),
                                    if (canDelete)
                                      IconButton(
                                        tooltip: 'Delete settlement',
                                        onPressed: () async {
                                          final ok = await showConfirmDialog(
                                            context,
                                            title: 'Delete settlement?',
                                            message:
                                                'Removing this settlement request cancels it.',
                                            confirmLabel: 'Delete',
                                            destructive: true,
                                          );
                                          if (!ok) return;
                                          try {
                                            await groupRepo.deleteSettlement(
                                              groupId: widget.groupId,
                                              settlementId: s.id,
                                            );
                                            ref
                                                .read(dataRevisionProvider
                                                    .notifier)
                                                .bump();
                                          } catch (e) {
                                            if (context.mounted) {
                                              showAppError(context, e);
                                            }
                                          }
                                        },
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 20,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (isWaitingForRecipient)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    12,
                                  ),
                                  child: Text(
                                    'Waiting for $toName to confirm payment receipt',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: ext.warningColor,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                              if (canRespond)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    12,
                                  ),
                                  child: SettlementDecisionActions(
                                    settlementId: s.id,
                                    isBusy: isBusy,
                                    onAccept: () =>
                                        _respondSettlement(s, accept: true),
                                    onReject: (reason) => _respondSettlement(
                                      s,
                                      accept: false,
                                      reason: reason,
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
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
