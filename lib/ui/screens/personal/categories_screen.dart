import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/models.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  TransactionKind _kind = TransactionKind.expense;

  static const _iconKeys = <String>[
    'restaurant',
    'shopping_basket',
    'directions_car',
    'home',
    'shopping_bag',
    'flight',
    'movie',
    'favorite',
    'bolt',
    'coffee',
    'pets',
    'school',
    'sports',
    'fitness',
    'account_balance_wallet',
    'laptop_mac',
    'trending_up',
    'card_giftcard',
  ];

  static const _colorPalette = <int>[
    0xFF6741C8,
    0xFFE86A8D,
    0xFF2FA37C,
    0xFF4B84E8,
    0xFFE38B29,
    0xFFB05AE6,
    0xFF2AA7C9,
    0xFFD6456B,
  ];

  Future<void> _openEditor({Category? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategoryEditorSheet(
        existing: existing,
        initialKind: _kind,
      ),
    );
    if (saved == true && mounted) {
      showAppMessage(
        context,
        existing == null ? 'Category created.' : 'Category updated.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final all = ref
        .watch(personalRepoProvider)
        .listCategories(kind: _kind, includeArchived: true);
    final customCats = all.where((c) => !c.isSystem).toList();
    final systemCats = all.where((c) => c.isSystem).toList();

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
        title: const Text('Categories'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New category'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          Center(
            child: SegmentedButton<TransactionKind>(
              segments: const [
                ButtonSegment(
                  value: TransactionKind.expense,
                  label: SegmentLabel('Expense'),
                ),
                ButtonSegment(
                  value: TransactionKind.income,
                  label: SegmentLabel('Income'),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Your custom categories',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          if (customCats.isEmpty)
            SoftCard(
              child: Text(
                'No custom categories yet. Tap "+ New category" to add one.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.hisaab.mutedText,
                    ),
              ),
            )
          else
            SoftCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < customCats.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _CategoryRow(
                      category: customCats[i],
                      onEdit: () => _openEditor(existing: customCats[i]),
                      onToggleArchive: () async {
                        try {
                          await ref
                              .read(personalRepoProvider)
                              .toggleArchiveCategory(
                                customCats[i].id,
                                archive: !customCats[i].isArchived,
                              );
                          ref.read(dataRevisionProvider.notifier).bump();
                        } catch (e) {
                          if (context.mounted) showAppError(context, e);
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 20),
          Text(
            'Default categories',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          SoftCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < systemCats.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _CategoryRow(category: systemCats[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    this.onEdit,
    this.onToggleArchive,
  });

  final Category category;
  final VoidCallback? onEdit;
  final VoidCallback? onToggleArchive;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          categoryIconData(category.iconKey),
          color: color,
          size: 20,
        ),
      ),
      title: Text(
        category.name,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          decoration:
              category.isArchived ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text(
        category.isSystem
            ? 'Built-in'
            : (category.isArchived ? 'Archived' : 'Custom'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      trailing: category.isSystem
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Edit',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  tooltip: category.isArchived ? 'Unarchive' : 'Archive',
                  onPressed: onToggleArchive,
                  icon: Icon(
                    category.isArchived
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                    size: 20,
                  ),
                ),
              ],
            ),
    );
  }
}

class _CategoryEditorSheet extends ConsumerStatefulWidget {
  const _CategoryEditorSheet({
    required this.existing,
    required this.initialKind,
  });

  final Category? existing;
  final TransactionKind initialKind;

  @override
  ConsumerState<_CategoryEditorSheet> createState() =>
      _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends ConsumerState<_CategoryEditorSheet> {
  late final TextEditingController _nameCtrl;
  late String _iconKey;
  late int _colorVal;
  late TransactionKind _kind;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _iconKey =
        widget.existing?.iconKey ?? _CategoriesScreenState._iconKeys.first;
    _colorVal = widget.existing?.colorValue ??
        _CategoriesScreenState._colorPalette.first;
    _kind = widget.existing?.kind ?? widget.initialKind;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      final repo = ref.read(personalRepoProvider);
      if (widget.existing == null) {
        await repo.createCategory(
          kind: _kind,
          name: _nameCtrl.text,
          iconKey: _iconKey,
          colorValue: _colorVal,
        );
      } else {
        await repo.updateCategory(
          categoryId: widget.existing!.id,
          name: _nameCtrl.text,
          iconKey: _iconKey,
          colorValue: _colorVal,
        );
      }
      ref.read(dataRevisionProvider.notifier).bump();
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = formatAppError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return Container(
      decoration: BoxDecoration(
        color: ext.cardSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? 'New category' : 'Edit category',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 14),
            if (widget.existing == null)
              SegmentedButton<TransactionKind>(
                segments: const [
                  ButtonSegment(
                    value: TransactionKind.expense,
                    label: SegmentLabel('Expense'),
                  ),
                  ButtonSegment(
                    value: TransactionKind.income,
                    label: SegmentLabel('Income'),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              enabled: !_saving,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: const InputDecoration(
                labelText: 'Category name',
                hintText: 'e.g. Subscriptions, Pet Care',
              ),
            ),
            const SizedBox(height: 14),
            Text('Color', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in _CategoriesScreenState._colorPalette)
                  GestureDetector(
                    onTap: _saving ? null : () => setState(() => _colorVal = c),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: _colorVal == c
                            ? Border.all(
                                color: Theme.of(context).colorScheme.onSurface,
                                width: 3,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Icon', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in _CategoriesScreenState._iconKeys)
                  GestureDetector(
                    onTap: _saving ? null : () => setState(() => _iconKey = k),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: _iconKey == k
                            ? Color(_colorVal).withValues(alpha: 0.2)
                            : ext.softSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _iconKey == k
                              ? Color(_colorVal)
                              : Colors.transparent,
                        ),
                      ),
                      child: Icon(
                        categoryIconData(k),
                        color: Color(_colorVal),
                        size: 20,
                      ),
                    ),
                  ),
              ],
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ext.negativeSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: ext.negativeColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: ext.negativeColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorText!,
                        style: TextStyle(
                          color: ext.negativeColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(widget.existing == null ? 'Create category' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
