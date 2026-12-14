import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../domain/dates.dart';
import '../../../domain/models.dart';
import '../../../domain/money.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/money_input_field.dart';

class PersonalFormScreen extends ConsumerStatefulWidget {
  const PersonalFormScreen({
    super.key,
    this.transactionId,
  });

  final String? transactionId;

  bool get isEdit => transactionId != null;

  @override
  ConsumerState<PersonalFormScreen> createState() => _PersonalFormScreenState();
}

class _PersonalFormScreenState extends ConsumerState<PersonalFormScreen> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  late String _idempotencyKey;

  TransactionKind _kind = TransactionKind.expense;
  String? _categoryId;
  String _dateYmd = CalendarDate.today();
  PersonalTransaction? _loaded;
  bool _saving = false;
  bool _notFound = false;

  @override
  void initState() {
    super.initState();
    _idempotencyKey = const Uuid().v4();
    if (widget.isEdit) {
      final txn =
          ref.read(personalRepoProvider).getTransaction(widget.transactionId!);
      if (txn == null) {
        _notFound = true;
      } else {
        _loaded = txn;
        _kind = txn.kind;
        _categoryId = txn.categoryId;
        _dateYmd = txn.txnDate;
        _amountCtrl.text = Money.toEditableString(txn.amountPaise);
        _noteCtrl.text = txn.note;
      }
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({bool addAnother = false}) async {
    setState(() => _saving = true);
    try {
      final amountPaise = Money.parsePaise(_amountCtrl.text, field: 'amount');
      final repo = ref.read(personalRepoProvider);
      final categories = repo.listCategories(kind: _kind);
      final selectedCat = _categoryId ??
          (categories.isNotEmpty ? categories.first.id : null);
      if (selectedCat == null) {
        throw Exception('Create a category first.');
      }

      if (widget.isEdit) {
        await repo.updateTransaction(
          id: widget.transactionId!,
          kind: _kind,
          amountPaise: amountPaise,
          categoryId: selectedCat,
          txnDate: _dateYmd,
          note: _noteCtrl.text,
        );
      } else {
        await repo.createTransaction(
          kind: _kind,
          amountPaise: amountPaise,
          categoryId: selectedCat,
          txnDate: _dateYmd,
          note: _noteCtrl.text,
          idempotencyKey: _idempotencyKey,
        );
      }

      ref.read(dataRevisionProvider.notifier).bump();

      if (!mounted) return;
      if (addAnother) {
        _amountCtrl.clear();
        _noteCtrl.clear();
        _idempotencyKey = const Uuid().v4();
        setState(() {});
        showAppMessage(context, 'Saved! Ready for next entry.');
      } else {
        showAppMessage(
          context,
          widget.isEdit ? 'Entry updated.' : 'Entry saved.',
        );
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/personal');
        }
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete entry?',
      message: 'This personal transaction will be moved to trash.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final repo = ref.read(personalRepoProvider);
    final id = widget.transactionId!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final errBg = context.hisaab.negativeColor;
    try {
      await repo.softDeleteTransaction(id);
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;

      showUndoSnackBar(
        context,
        message: 'Entry deleted',
        onUndo: () async {
          try {
            await repo.restoreTransaction(id);
            ref.read(dataRevisionProvider.notifier).bump();
          } catch (e) {
            showMessengerError(messenger, e, backgroundColor: errBg);
          }
        },
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/personal');
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_notFound) {
      return Scaffold(
        appBar: AppBar(title: const Text('Entry')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: ErrorRetryCard(
            message: 'Transaction not found.',
            onRetry: () => context.go('/personal'),
          ),
        ),
      );
    }

    ref.watch(dataRevisionProvider);
    final categories =
        ref.watch(personalRepoProvider).listCategories(kind: _kind);
    if (_categoryId == null ||
        !categories.any((c) => c.id == _categoryId)) {
      _categoryId = categories.isNotEmpty ? categories.first.id : null;
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/personal');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(widget.isEdit ? 'Edit entry' : 'Add personal entry'),
        actions: [
          if (widget.isEdit)
            IconButton(
              tooltip: 'Delete entry',
              onPressed: _delete,
              icon: Icon(
                Icons.delete_outline_rounded,
                color: context.hisaab.negativeColor,
              ),
            ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Expense / Income switch
                SoftCard(
                  padding: const EdgeInsets.all(6),
                  radius: 999,
                  child: Row(
                    children: [
                      Expanded(
                        child: _KindPill(
                          label: 'Expense',
                          selected: _kind == TransactionKind.expense,
                          activeColor: context.hisaab.negativeColor,
                          onTap: () => setState(() {
                            _kind = TransactionKind.expense;
                            _categoryId = null;
                          }),
                        ),
                      ),
                      Expanded(
                        child: _KindPill(
                          label: 'Income',
                          selected: _kind == TransactionKind.income,
                          activeColor: context.hisaab.positiveColor,
                          onTap: () => setState(() {
                            _kind = TransactionKind.income;
                            _categoryId = null;
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Amount',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      MoneyInputField(
                        controller: _amountCtrl,
                        large: true,
                        showQuickChips: !widget.isEdit,
                        autofocus: !widget.isEdit,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Category',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          TextButton(
                            onPressed: () =>
                                context.push('/personal/categories'),
                            child: const Text('Manage'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final cat in categories)
                            _CategoryChoiceChip(
                              category: cat,
                              selected: cat.id == _categoryId,
                              onTap: () => setState(() => _categoryId = cat.id),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () async {
                          final picked = await pickCalendarDate(
                            context,
                            initialYmd: _dateYmd,
                          );
                          if (picked != null) {
                            setState(() => _dateYmd = picked);
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Date',
                            prefixIcon: Icon(Icons.calendar_today_rounded),
                          ),
                          child: Text(CalendarDate.formatDisplay(_dateYmd)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _noteCtrl,
                        maxLength: 140,
                        decoration: const InputDecoration(
                          labelText: 'Note (optional)',
                          hintText: 'Lunch, metro, groceries...',
                          prefixIcon: Icon(Icons.notes_rounded),
                          counterText: '',
                        ),
                      ),
                    ],
                  ),
                ),
                if (_loaded != null) ...[
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      'Created ${CalendarDate.formatTimestamp(_loaded!.createdAt)} · Updated ${CalendarDate.formatTimestamp(_loaded!.updatedAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (widget.isEdit)
                  FilledButton(
                    onPressed: _saving ? null : () => _save(),
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Save changes'),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed:
                              _saving ? null : () => _save(addAnother: true),
                          child: const Text('Save & add another'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: _saving ? null : () => _save(),
                          child: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Save'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KindPill extends StatelessWidget {
  const _KindPill({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : context.hisaab.mutedText,
          ),
        ),
      ),
    );
  }
}

class _CategoryChoiceChip extends StatelessWidget {
  const _CategoryChoiceChip({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.18)
              : context.hisaab.softSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 1.6,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              categoryIconData(category.iconKey),
              size: 18,
              color: color,
            ),
            const SizedBox(width: 7),
            Text(
              category.name,
              style: TextStyle(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
