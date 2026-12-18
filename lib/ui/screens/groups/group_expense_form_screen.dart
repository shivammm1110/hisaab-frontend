import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/dates.dart';
import '../../../domain/errors.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../domain/split_calculator.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/money_input_field.dart';

class GroupExpenseFormScreen extends ConsumerStatefulWidget {
  const GroupExpenseFormScreen({
    super.key,
    required this.groupId,
    this.expenseId,
  });

  final String groupId;
  final String? expenseId;

  bool get isEdit => expenseId != null;

  @override
  ConsumerState<GroupExpenseFormScreen> createState() =>
      _GroupExpenseFormScreenState();
}

class _GroupExpenseFormScreenState
    extends ConsumerState<GroupExpenseFormScreen> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _idempotencyKey = const Uuid().v4();

  late String _expenseDate;
  String? _categoryId;
  SplitType _splitType = SplitType.equal;
  bool _multiPayers = false;
  String? _singlePayerId;
  int _expectedVersion = 1;
  bool _saving = false;
  bool _initialized = false;

  final Map<String, TextEditingController> _payerCtrls = {};
  final Map<String, bool> _included = {};
  final Map<String, TextEditingController> _exactCtrls = {};
  final Map<String, TextEditingController> _percentCtrls = {};
  final Map<String, TextEditingController> _sharesCtrls = {};

  @override
  void initState() {
    super.initState();
    _expenseDate = CalendarDate.today();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    for (final c in _payerCtrls.values) {
      c.dispose();
    }
    for (final c in _exactCtrls.values) {
      c.dispose();
    }
    for (final c in _percentCtrls.values) {
      c.dispose();
    }
    for (final c in _sharesCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _initFromDetail(GroupDetailData detail, List<Category> categories) {
    if (_initialized) return;
    _initialized = true;

    final activeMembers = SplitCalculator.orderMembers(
      detail.members.where((m) => m.isActive),
    );
    _categoryId = categories.isNotEmpty ? categories.first.id : 'cat_food';
    _singlePayerId = detail.callerMember.id;

    for (final m in activeMembers) {
      _payerCtrls[m.id] = TextEditingController();
      _included[m.id] = true;
      _exactCtrls[m.id] = TextEditingController();
      _percentCtrls[m.id] = TextEditingController();
      _sharesCtrls[m.id] = TextEditingController(text: '1');
    }

    if (widget.isEdit) {
      final exp = ref
          .read(groupRepoProvider)
          .getExpenseDetail(widget.groupId, widget.expenseId!);
      _expectedVersion = exp.version;
      _titleCtrl.text = exp.title;
      _amountCtrl.text = Money.toEditableString(exp.totalPaise);
      _expenseDate = exp.expenseDate;
      _categoryId = exp.categoryId;
      _noteCtrl.text = exp.note;
      _splitType = exp.splitType;

      if (exp.payers.length > 1) {
        _multiPayers = true;
        for (final p in exp.payers) {
          _payerCtrls[p.memberId]?.text = Money.toEditableString(p.paidPaise);
        }
      } else if (exp.payers.length == 1) {
        _singlePayerId = exp.payers.first.memberId;
      }

      for (final m in activeMembers) {
        _included[m.id] = false;
      }
      for (final s in exp.splits) {
        _included[s.memberId] = true;
        if (exp.splitType == SplitType.exact) {
          _exactCtrls[s.memberId]?.text = Money.toEditableString(s.owedPaise);
        } else if (exp.splitType == SplitType.percentage &&
            s.percentBp != null) {
          _percentCtrls[s.memberId]?.text =
              _formatBpForInput(s.percentBp!);
        } else if (exp.splitType == SplitType.shares && s.shares != null) {
          _sharesCtrls[s.memberId]?.text = '${s.shares}';
        }
      }
    }
  }

  static String _formatBpForInput(int bp) {
    final whole = bp ~/ 100;
    final dec = bp % 100;
    if (dec == 0) return '$whole';
    return '$whole.${dec.toString().padLeft(2, '0')}';
  }

  static int _parsePercentBp(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return 0;
    if (!RegExp(r'^\d+(?:\.\d{0,2})?$').hasMatch(cleaned)) return -1;
    final parts = cleaned.split('.');
    final whole = int.parse(parts[0]);
    final frac = parts.length > 1 ? int.parse(parts[1].padRight(2, '0')) : 0;
    return whole * 100 + frac;
  }

  int? _tryTotalPaise() {
    try {
      return Money.parsePaise(_amountCtrl.text);
    } catch (_) {
      return null;
    }
  }

  ({
    List<ExpensePayer> payers,
    int payerRemainingPaise,
    bool payersValid,
  }) _evaluatePayers(List<GroupMember> activeMembers, int? totalPaise) {
    if (totalPaise == null) {
      return (payers: const [], payerRemainingPaise: 0, payersValid: false);
    }
    if (!_multiPayers) {
      final pid = _singlePayerId ?? activeMembers.first.id;
      return (
        payers: [ExpensePayer(memberId: pid, paidPaise: totalPaise)],
        payerRemainingPaise: 0,
        payersValid: true,
      );
    }
    var sum = 0;
    final list = <ExpensePayer>[];
    for (final m in activeMembers) {
      final raw = _payerCtrls[m.id]?.text ?? '';
      final amt = Money.parseNonNegativePaise(raw);
      if (amt > 0) {
        list.add(ExpensePayer(memberId: m.id, paidPaise: amt));
        sum += amt;
      }
    }
    return (
      payers: list,
      payerRemainingPaise: totalPaise - sum,
      payersValid: list.isNotEmpty && sum == totalPaise,
    );
  }

  ({
    List<SplitParticipantInput> inputs,
    List<ExpenseSplit> previewSplits,
    String statusText,
    bool splitsValid,
  }) _evaluateSplits(List<GroupMember> activeMembers, int? totalPaise) {
    final selected = activeMembers.where((m) => _included[m.id] == true).toList();
    if (selected.isEmpty) {
      return (
        inputs: const [],
        previewSplits: const [],
        statusText: 'Select at least 1 participant',
        splitsValid: false,
      );
    }
    if (totalPaise == null) {
      return (
        inputs: const [],
        previewSplits: const [],
        statusText: 'Enter total amount',
        splitsValid: false,
      );
    }

    final inputs = <SplitParticipantInput>[];
    switch (_splitType) {
      case SplitType.equal:
        for (final m in selected) {
          inputs.add(SplitParticipantInput(memberId: m.id));
        }
        final preview = SplitCalculator.computeSplits(
          totalPaise: totalPaise,
          splitType: SplitType.equal,
          inputs: inputs,
          orderedGroupMembers: activeMembers,
        );
        return (
          inputs: inputs,
          previewSplits: preview,
          statusText: 'Remaining ₹0.00',
          splitsValid: true,
        );

      case SplitType.exact:
        var sum = 0;
        var hasPos = false;
        for (final m in selected) {
          final amt = Money.parseNonNegativePaise(_exactCtrls[m.id]?.text ?? '');
          if (amt > 0) hasPos = true;
          sum += amt;
          inputs.add(SplitParticipantInput(memberId: m.id, exactPaise: amt));
        }
        final rem = totalPaise - sum;
        final valid = hasPos && rem == 0;
        final preview = selected
            .map(
              (m) => ExpenseSplit(
                memberId: m.id,
                owedPaise:
                    Money.parseNonNegativePaise(_exactCtrls[m.id]?.text ?? ''),
              ),
            )
            .toList();
        return (
          inputs: inputs,
          previewSplits: preview,
          statusText: rem == 0
              ? 'Remaining ₹0.00'
              : rem > 0
                  ? 'Remaining ${Money.formatInr(rem)}'
                  : 'Over by ${Money.formatInr(-rem)}',
          splitsValid: valid,
        );

      case SplitType.percentage:
        var totalBp = 0;
        var invalidInput = false;
        for (final m in selected) {
          final bp = _parsePercentBp(_percentCtrls[m.id]?.text ?? '');
          if (bp < 0 || bp > 10000) {
            invalidInput = true;
          } else {
            totalBp += bp;
          }
          inputs.add(SplitParticipantInput(memberId: m.id, percentBp: bp));
        }
        final remBp = 10000 - totalBp;
        final valid = !invalidInput && remBp == 0;
        final preview = valid
            ? SplitCalculator.computeSplits(
                totalPaise: totalPaise,
                splitType: SplitType.percentage,
                inputs: inputs,
                orderedGroupMembers: activeMembers,
              )
            : const <ExpenseSplit>[];
        return (
          inputs: inputs,
          previewSplits: preview,
          statusText: valid
              ? 'Remaining 0.00% (₹0.00)'
              : remBp > 0
                  ? 'Remaining ${(remBp / 100).toStringAsFixed(2)}%'
                  : 'Over by ${(-remBp / 100).toStringAsFixed(2)}%',
          splitsValid: valid,
        );

      case SplitType.shares:
        var invalidShare = false;
        var sumShares = 0;
        for (final m in selected) {
          final s = int.tryParse((_sharesCtrls[m.id]?.text ?? '').trim()) ?? 0;
          if (s < 1 || s > 100) invalidShare = true;
          sumShares += s;
          inputs.add(SplitParticipantInput(memberId: m.id, shares: s));
        }
        final valid = !invalidShare && sumShares > 0;
        final preview = valid
            ? SplitCalculator.computeSplits(
                totalPaise: totalPaise,
                splitType: SplitType.shares,
                inputs: inputs,
                orderedGroupMembers: activeMembers,
              )
            : const <ExpenseSplit>[];
        return (
          inputs: inputs,
          previewSplits: preview,
          statusText: valid
              ? 'Total $sumShares shares · Remaining ₹0.00'
              : 'Enter shares (1–100) for each participant',
          splitsValid: valid,
        );
    }
  }

  Future<void> _save(
    List<GroupMember> activeMembers,
    List<ExpensePayer> payers,
    List<SplitParticipantInput> splitInputs,
    int totalPaise,
  ) async {
    setState(() => _saving = true);
    try {
      final repo = ref.read(groupRepoProvider);
      if (widget.isEdit) {
        await repo.updateExpense(
          groupId: widget.groupId,
          expenseId: widget.expenseId!,
          expectedVersion: _expectedVersion,
          title: _titleCtrl.text,
          totalPaise: totalPaise,
          splitType: _splitType,
          categoryId: _categoryId ?? 'cat_food',
          expenseDate: _expenseDate,
          note: _noteCtrl.text,
          payers: payers,
          splitInputs: splitInputs,
        );
      } else {
        await repo.createExpense(
          groupId: widget.groupId,
          title: _titleCtrl.text,
          totalPaise: totalPaise,
          splitType: _splitType,
          categoryId: _categoryId ?? 'cat_food',
          expenseDate: _expenseDate,
          note: _noteCtrl.text,
          payers: payers,
          splitInputs: splitInputs,
          idempotencyKey: _idempotencyKey,
        );
      }

      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      showAppMessage(
        context,
        widget.isEdit ? 'Expense updated.' : 'Expense added.',
      );
      context.go('/groups/${widget.groupId}');
    } on AppException catch (e) {
      if (e.code == AppErrorCode.versionConflict && mounted) {
        final reload = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: const Text('Updated by someone else'),
            content: const Text(
              'Another member edited this expense while you were editing it. Reload the latest version so nothing is overwritten.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Reload latest'),
              ),
            ],
          ),
        );
        if (reload == true && mounted) {
          _initialized = false;
          setState(() {});
        }
      } else if (mounted) {
        showAppError(context, e);
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final detail = ref.watch(groupRepoProvider).getGroupDetail(widget.groupId);
    if (widget.isEdit) {
      final exp = ref
          .read(groupRepoProvider)
          .getExpenseDetail(widget.groupId, widget.expenseId!);
      if (exp.createdById != detail.callerMember.id) {
        return Scaffold(
          appBar: AppBar(title: const Text('Edit expense')),
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: ErrorRetryCard(
              message: 'Only the member who added this expense can edit it.',
              onRetry: () => context.go('/groups/${widget.groupId}'),
            ),
          ),
        );
      }
    }
    final categories = ref
        .watch(personalRepoProvider)
        .listCategories(kind: TransactionKind.expense);
    _initFromDetail(detail, categories);

    final activeMembers = SplitCalculator.orderMembers(
      detail.members.where((m) => m.isActive),
    );
    final totalPaise = _tryTotalPaise();
    final payerEval = _evaluatePayers(activeMembers, totalPaise);
    final splitEval = _evaluateSplits(activeMembers, totalPaise);
    final previewMap = {
      for (final s in splitEval.previewSplits) s.memberId: s.owedPaise,
    };

    final canSave = !_saving &&
        _titleCtrl.text.trim().isNotEmpty &&
        totalPaise != null &&
        payerEval.payersValid &&
        splitEval.splitsValid;

    final ext = context.hisaab;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/groups/${widget.groupId}');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(widget.isEdit ? 'Edit expense' : 'Add group expense'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _titleCtrl,
                        onChanged: (_) => setState(() {}),
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          hintText: 'Dinner, cab, villa booking...',
                          prefixIcon: Icon(Icons.edit_note_rounded),
                        ),
                      ),
                      const SizedBox(height: 14),
                      MoneyInputField(
                        controller: _amountCtrl,
                        large: true,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _categoryId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Category',
                              ),
                              items: [
                                if (_categoryId != null &&
                                    !categories.any((c) => c.id == _categoryId))
                                  DropdownMenuItem(
                                    value: _categoryId,
                                    child: const Text(
                                      'Saved category',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                for (final c in categories)
                                  DropdownMenuItem(
                                    value: c.id,
                                    child: Text(
                                      c.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _categoryId = v),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                final d = await pickCalendarDate(
                                  context,
                                  initialYmd: _expenseDate,
                                );
                                if (d != null) {
                                  setState(() => _expenseDate = d);
                                }
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Date',
                                ),
                                child: Text(
                                  CalendarDate.formatDisplay(_expenseDate),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _noteCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Note (optional)',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Paid by section
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            'Paid by',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'Multiple payers',
                                  style: Theme.of(context).textTheme.bodySmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Switch(
                                value: _multiPayers,
                                onChanged: (v) =>
                                    setState(() => _multiPayers = v),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (!_multiPayers)
                        DropdownButtonFormField<String>(
                          initialValue: _singlePayerId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Payer'),
                          items: [
                            for (final m in activeMembers)
                              DropdownMenuItem(
                                value: m.id,
                                child: Text(
                                  m.id == detail.callerMember.id
                                      ? '${m.displayName} (You)'
                                      : m.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => _singlePayerId = v),
                        )
                      else ...[
                        for (final m in activeMembers)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                MemberAvatar(initials: m.initials, size: 34),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    m.id == detail.callerMember.id
                                        ? '${m.displayName} (You)'
                                        : m.displayName,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                                SizedBox(
                                  width: 140,
                                  child: MoneyInputField(
                                    controller: _payerCtrls[m.id]!,
                                    label: 'Paid',
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (totalPaise != null)
                          PillBadge(
                            label: payerEval.payerRemainingPaise == 0
                                ? 'Payers balanced (₹0.00 left)'
                                : payerEval.payerRemainingPaise > 0
                                    ? 'Remaining to cover: ${Money.formatInr(payerEval.payerRemainingPaise)}'
                                    : 'Overpaid by ${Money.formatInr(-payerEval.payerRemainingPaise)}',
                            backgroundColor: payerEval.payersValid
                                ? ext.positiveSurface
                                : ext.warningSurface,
                            textColor: payerEval.payersValid
                                ? ext.positiveColor
                                : ext.warningColor,
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Split between section
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Split between',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth < 230) {
                            return Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final type in SplitType.values)
                                  ChoiceChip(
                                    label: SegmentLabel(
                                      type == SplitType.percentage
                                          ? '%'
                                          : type.label,
                                    ),
                                    selected: _splitType == type,
                                    showCheckmark: false,
                                    onSelected: (_) =>
                                        setState(() => _splitType = type),
                                  ),
                              ],
                            );
                          }
                          return SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<SplitType>(
                              showSelectedIcon: false,
                              style: SegmentedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 10,
                                ),
                                minimumSize: const Size(0, 42),
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              segments: const [
                                ButtonSegment(
                                  value: SplitType.equal,
                                  label: SegmentLabel('Equal'),
                                ),
                                ButtonSegment(
                                  value: SplitType.exact,
                                  label: SegmentLabel('Exact'),
                                ),
                                ButtonSegment(
                                  value: SplitType.percentage,
                                  label: SegmentLabel('%'),
                                ),
                                ButtonSegment(
                                  value: SplitType.shares,
                                  label: SegmentLabel('Shares'),
                                ),
                              ],
                              selected: {_splitType},
                              onSelectionChanged: (s) =>
                                  setState(() => _splitType = s.first),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      PillBadge(
                        label: splitEval.statusText,
                        backgroundColor: splitEval.splitsValid
                            ? ext.positiveSurface
                            : ext.warningSurface,
                        textColor: splitEval.splitsValid
                            ? ext.positiveColor
                            : ext.warningColor,
                      ),
                      const SizedBox(height: 12),
                      for (final m in activeMembers) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Checkbox(
                                value: _included[m.id] == true,
                                onChanged: (v) => setState(
                                  () => _included[m.id] = v ?? false,
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.id == detail.callerMember.id
                                          ? '${m.displayName} (You)'
                                          : m.displayName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    if (_included[m.id] == true &&
                                        previewMap[m.id] != null)
                                      Text(
                                        'Share: ${Money.formatInr(previewMap[m.id]!)}',
                                        style: tabularStyle(
                                          Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (_included[m.id] == true &&
                                  _splitType == SplitType.exact)
                                SizedBox(
                                  width: 135,
                                  child: MoneyInputField(
                                    controller: _exactCtrls[m.id]!,
                                    label: 'Exact',
                                    onChanged: (_) => setState(() {}),
                                  ),
                                )
                              else if (_included[m.id] == true &&
                                  _splitType == SplitType.percentage)
                                SizedBox(
                                  width: 100,
                                  child: TextField(
                                    controller: _percentCtrls[m.id],
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp(r'^\d*\.?\d{0,2}'),
                                      ),
                                    ],
                                    onChanged: (_) => setState(() {}),
                                    decoration: const InputDecoration(
                                      labelText: '%',
                                      suffixText: '%',
                                    ),
                                  ),
                                )
                              else if (_included[m.id] == true &&
                                  _splitType == SplitType.shares)
                                SizedBox(
                                  width: 96,
                                  child: TextField(
                                    controller: _sharesCtrls[m.id],
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    onChanged: (_) => setState(() {}),
                                    decoration: const InputDecoration(
                                      labelText: 'Shares',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: canSave
                      ? () => _save(
                            activeMembers,
                            payerEval.payers,
                            splitEval.inputs,
                            totalPaise,
                          )
                      : null,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(widget.isEdit ? 'Save changes' : 'Save expense'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
