import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app/theme.dart';
import '../../domain/money.dart';

class MoneyInputField extends StatelessWidget {
  const MoneyInputField({
    super.key,
    required this.controller,
    this.label = 'Amount',
    this.hintText = '0.00',
    this.errorText,
    this.large = false,
    this.showQuickChips = false,
    this.onChanged,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String hintText;
  final String? errorText;
  final bool large;
  final bool showQuickChips;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  void _addPreset(int rupees) {
    final current = Money.parseNonNegativePaise(controller.text);
    final next = (current + rupees * 100).clamp(0, Money.maxPaise);
    final formatted = Money.toEditableString(next);
    controller.text = formatted;
    controller.selection = TextSelection.collapsed(offset: formatted.length);
    onChanged?.call(formatted);
  }

  Future<void> _openKeypadSheet(BuildContext context) async {
    final res = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _NumericKeypadSheet(initialText: controller.text),
    );
    if (res != null) {
      controller.text = res;
      controller.selection = TextSelection.collapsed(offset: res.length);
      onChanged?.call(res);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = large
        ? tabularStyle(
            Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                ),
          )
        : tabularStyle(Theme.of(context).textTheme.titleMedium);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          autofocus: autofocus,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
          ],
          style: textStyle,
          onChanged: onChanged,
          decoration: InputDecoration(
            labelText: large ? null : label,
            hintText: hintText,
            errorText: errorText,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '₹',
                    style: TextStyle(
                      fontSize: large ? 28 : 18,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            suffixIcon: IconButton(
              tooltip: 'Open numeric keypad',
              onPressed: () => _openKeypadSheet(context),
              icon: Icon(
                Icons.dialpad_rounded,
                size: 20,
                color: context.hisaab.mutedText,
              ),
            ),
            contentPadding: large
                ? const EdgeInsets.symmetric(horizontal: 18, vertical: 18)
                : null,
          ),
        ),
        if (showQuickChips) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final amt in const [100, 250, 500, 1000, 2500])
                ActionChip(
                  label: Text('+₹$amt'),
                  onPressed: () => _addPreset(amt),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _NumericKeypadSheet extends StatefulWidget {
  const _NumericKeypadSheet({required this.initialText});

  final String initialText;

  @override
  State<_NumericKeypadSheet> createState() => _NumericKeypadSheetState();
}

class _NumericKeypadSheetState extends State<_NumericKeypadSheet> {
  late String _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initialText.trim();
  }

  void _tapKey(String key) {
    setState(() {
      if (key == 'DEL') {
        if (_value.isNotEmpty) {
          _value = _value.substring(0, _value.length - 1);
        }
        return;
      }
      if (key == '.') {
        if (_value.contains('.')) return;
        _value = _value.isEmpty ? '0.' : '$_value.';
        return;
      }
      if (_value.contains('.')) {
        final decimals = _value.split('.')[1];
        if (decimals.length >= 2) return;
      }
      if (_value == '0') {
        _value = key;
      } else {
        final candidate = '$_value$key';
        if (candidate.length <= 11) {
          _value = candidate;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return Container(
      decoration: BoxDecoration(
        color: ext.cardSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: ext.borderColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: ext.softSurface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '₹',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Text(
                    _value.isEmpty ? '0.00' : _value,
                    style: tabularStyle(
                      Theme.of(context).textTheme.displayMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['.', '0', 'DEL'],
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    for (var i = 0; i < row.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: _KeypadButton(
                          label: row[i],
                          onTap: () => _tapKey(row[i]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _value = ''),
                    child: const Text('Clear'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_value),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDel = label == 'DEL';
    return Material(
      color: context.hisaab.softSurface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 52,
          alignment: Alignment.center,
          child: isDel
              ? const Icon(Icons.backspace_outlined, size: 20)
              : Text(
                  label,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
        ),
      ),
    );
  }
}
