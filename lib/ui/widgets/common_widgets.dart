import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../app/theme.dart';
import '../../domain/dates.dart';
import '../../domain/errors.dart';
import '../../domain/models.dart';
import '../../domain/money.dart';

class HisaabLogoMark extends StatelessWidget {
  const HisaabLogoMark({
    super.key,
    this.size = 44,
    this.radius,
    this.withShadow = true,
  });

  final double size;
  final double? radius;
  final bool withShadow;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = radius ?? size * 0.27;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: HisaabColors.surface,
        borderRadius: BorderRadius.circular(effectiveRadius),
        boxShadow: withShadow
            ? const [
                BoxShadow(
                  color: Color(0x246741C8),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(effectiveRadius),
        child: Builder(
          builder: (context) {
            final dpr = MediaQuery.devicePixelRatioOf(context);
            final targetPx = (size * dpr).round().clamp(32, 512);
            return Image.asset(
              'assets/images/hisaab_logo.png',
              width: size,
              height: size,
              cacheWidth: targetPx,
              cacheHeight: targetPx,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                decoration:
                    const BoxDecoration(gradient: HisaabColors.heroGradient),
                alignment: Alignment.center,
                child: Text(
                  'H₹',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: size * 0.42,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class SegmentLabel extends StatelessWidget {
  const SegmentLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = 22,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final bg = color ?? ext.cardSurface;
    final border = borderColor ?? ext.borderColor;

    final box = Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: 1),
        boxShadow: Theme.of(context).brightness == Brightness.light
            ? const [
                BoxShadow(
                  color: HisaabColors.shadow,
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Material(
          color: Colors.transparent,
          child: onTap != null
              ? InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(radius),
                  child: Padding(padding: padding, child: child),
                )
              : Padding(padding: padding, child: child),
        ),
      ),
    );
    return box;
  }
}

class HeroGradientCard extends StatelessWidget {
  const HeroGradientCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: HisaabColors.heroGradient,
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E6741C8),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -28,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
          ),
          Positioned(
            left: -20,
            bottom: -36,
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: HisaabColors.secondary.withValues(alpha: 0.14),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class PillBadge extends StatelessWidget {
  const PillBadge({
    super.key,
    required this.label,
    this.backgroundColor,
    this.textColor,
    this.icon,
  });

  final String label;
  final Color? backgroundColor;
  final Color? textColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? Theme.of(context).colorScheme.secondary;
    final fg = textColor ?? Theme.of(context).colorScheme.onSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SettlementStatusBadge extends StatelessWidget {
  const SettlementStatusBadge({
    super.key,
    required this.status,
  });

  final SettlementStatus status;

  static SettlementStatus? fromRaw(Object? raw) {
    if (raw is! String) return null;
    for (final s in SettlementStatus.values) {
      if (s.name == raw) return s;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return switch (status) {
      SettlementStatus.pending => PillBadge(
          label: 'Pending',
          backgroundColor: ext.warningSurface,
          textColor: ext.warningColor,
          icon: Icons.schedule_rounded,
        ),
      SettlementStatus.completed => PillBadge(
          label: 'Completed',
          backgroundColor: ext.positiveSurface,
          textColor: ext.positiveColor,
          icon: Icons.check_circle_outline_rounded,
        ),
      SettlementStatus.rejected => PillBadge(
          label: 'Rejected',
          backgroundColor: ext.negativeSurface,
          textColor: ext.negativeColor,
          icon: Icons.cancel_outlined,
        ),
    };
  }
}

class SettlementDecisionActions extends StatefulWidget {
  const SettlementDecisionActions({
    super.key,
    required this.settlementId,
    required this.isBusy,
    required this.onAccept,
    required this.onReject,
    this.compact = false,
  });

  final String settlementId;
  final bool isBusy;
  final Future<void> Function() onAccept;
  final Future<void> Function(String reason) onReject;
  final bool compact;

  @override
  State<SettlementDecisionActions> createState() =>
      _SettlementDecisionActionsState();
}

class _SettlementDecisionActionsState extends State<SettlementDecisionActions> {
  final _reasonCtrl = TextEditingController();
  bool _showReasonSection = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (widget.compact)
              FilledButton.tonalIcon(
                onPressed: widget.isBusy ? null : widget.onAccept,
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Accept'),
              )
            else
              FilledButton.icon(
                onPressed: widget.isBusy ? null : widget.onAccept,
                icon: const Icon(Icons.check_rounded, size: 17),
                label: const Text('Accept'),
              ),
            OutlinedButton.icon(
              onPressed: widget.isBusy
                  ? null
                  : () =>
                      setState(() => _showReasonSection = !_showReasonSection),
              icon: const Icon(Icons.close_rounded, size: 17),
              label: const Text('Reject'),
            ),
          ],
        ),
        if (_showReasonSection) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ext.softSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ext.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Reason for rejection',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: ValueKey('reject_reason_${widget.settlementId}'),
                  controller: _reasonCtrl,
                  enabled: !widget.isBusy,
                  maxLines: 2,
                  maxLength: 240,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Mention reason for rejecting (optional)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: widget.isBusy
                          ? null
                          : () {
                              _reasonCtrl.clear();
                              setState(() => _showReasonSection = false);
                            },
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      key: ValueKey('confirm_reject_${widget.settlementId}'),
                      style: FilledButton.styleFrom(
                        backgroundColor: ext.negativeColor,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: widget.isBusy
                          ? null
                          : () => widget.onReject(_reasonCtrl.text.trim()),
                      child: const Text('Confirm reject'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.initials,
    this.size = 38,
    this.isPlaceholder = false,
    this.backgroundColor,
  });

  final String initials;
  final double size;
  final bool isPlaceholder;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ??
        (isPlaceholder
            ? context.hisaab.softSurface
            : Theme.of(context).colorScheme.secondary);
    final fg = Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(
          color: isPlaceholder
              ? context.hisaab.borderColor
              : Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
          width: 1.5,
        ),
      ),
      child: Text(
        initials,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
        ),
      ),
    );
  }
}

class MemberAvatarPile extends StatelessWidget {
  const MemberAvatarPile({
    super.key,
    required this.members,
    this.maxVisible = 4,
    this.size = 30,
  });

  final List<GroupMember> members;
  final int maxVisible;
  final double size;

  @override
  Widget build(BuildContext context) {
    final visible = members.take(maxVisible).toList();
    final overflow = members.length - visible.length;
    final step = size * 0.68;
    final totalCount = visible.length + (overflow > 0 ? 1 : 0);

    return SizedBox(
      width: totalCount == 0 ? 0 : size + (totalCount - 1) * step,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * step,
              child: MemberAvatar(
                initials: visible[i].initials,
                size: size,
                isPlaceholder: visible[i].isPlaceholder,
              ),
            ),
          if (overflow > 0)
            Positioned(
              left: visible.length * step,
              child: MemberAvatar(
                initials: '+$overflow',
                size: size,
                backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
              ),
            ),
        ],
      ),
    );
  }
}

class MonthSwitcherBar extends StatelessWidget {
  const MonthSwitcherBar({
    super.key,
    required this.monthKey,
    required this.onShift,
  });

  final String monthKey;
  final ValueChanged<int> onShift;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: context.hisaab.cardSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: context.hisaab.borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Previous month',
            visualDensity: VisualDensity.compact,
            onPressed: () => onShift(-1),
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              CalendarDate.formatMonthLabel(monthKey),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            visualDensity: VisualDensity.compact,
            onPressed: () => onShift(1),
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 28,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.hisaab.mutedText,
                ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class ErrorRetryCard extends StatelessWidget {
  const ErrorRetryCard({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      borderColor: context.hisaab.negativeColor.withValues(alpha: 0.35),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 36,
            color: context.hisaab.negativeColor,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class BalanceBadge extends StatelessWidget {
  const BalanceBadge({
    super.key,
    required this.netPaise,
    this.zeroLabel = 'Settled up',
    this.positivePrefix = 'Owed ',
    this.negativePrefix = 'You owe ',
  });

  final int netPaise;
  final String zeroLabel;
  final String positivePrefix;
  final String negativePrefix;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    if (netPaise == 0) {
      return PillBadge(
        label: zeroLabel,
        backgroundColor: ext.softSurface,
        textColor: ext.mutedText,
      );
    }
    if (netPaise > 0) {
      return PillBadge(
        label: '$positivePrefix${Money.formatInr(netPaise)}',
        backgroundColor: ext.positiveSurface,
        textColor: ext.positiveColor,
      );
    }
    return PillBadge(
      label: '$negativePrefix${Money.formatInr(-netPaise)}',
      backgroundColor: ext.negativeSurface,
      textColor: ext.negativeColor,
    );
  }
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: context.hisaab.negativeColor,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<bool> showTypedConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String expectedText,
  required String confirmLabel,
}) async {
  final controller = TextEditingController();
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          final matches = controller.text.trim() == expectedText.trim();
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message),
                const SizedBox(height: 12),
                Text(
                  'Type "$expectedText" to confirm:',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(hintText: expectedText),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.hisaab.negativeColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: matches ? () => Navigator.of(ctx).pop(true) : null,
                child: Text(confirmLabel),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
  return result ?? false;
}

String formatAppError(Object error) {
  if (error is AppException) return error.message;
  if (error is TimeoutException) {
    return 'Request timed out. Please try again.';
  }
  if (error is FormatException) {
    return 'Unexpected response format from server.';
  }
  final raw = error
      .toString()
      .replaceFirst(RegExp(r'^Exception:\s*'), '')
      .trim();
  return raw.isEmpty ? 'Something went wrong. Please try again.' : raw;
}

void showAppMessage(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? context.hisaab.negativeColor : null,
      ),
    );
}

void showMessengerError(
  ScaffoldMessengerState? messenger,
  Object error, {
  Color? backgroundColor,
}) {
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(formatAppError(error)),
        backgroundColor: backgroundColor,
      ),
    );
}

void showAppError(BuildContext context, Object error) {
  showAppMessage(context, formatAppError(error), isError: true);
}

void showUndoSnackBar(
  BuildContext context, {
  required String message,
  required VoidCallback onUndo,
}) {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Undo',
          textColor: HisaabColors.secondary,
          onPressed: onUndo,
        ),
      ),
    );
}

Future<String?> pickCalendarDate(
  BuildContext context, {
  required String initialYmd,
  DateTime? firstDate,
  DateTime? lastDate,
}) async {
  final initial = CalendarDate.parse(initialYmd);
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: firstDate ?? DateTime(2020, 1, 1),
    lastDate: lastDate ?? DateTime(2035, 12, 31),
  );
  if (picked == null) return null;
  return DateFormat('yyyy-MM-dd').format(picked);
}

/// Renders one row of a grouped [SoftCard]-styled list inside a lazy
/// [SliverList.builder] / [ListView.builder], preserving outer borders,
/// corner rounding on the first/last row, and hairlines between siblings.
class GroupedCardItemSlot extends StatelessWidget {
  const GroupedCardItemSlot({
    super.key,
    required this.isFirst,
    required this.isLast,
    required this.child,
    this.radius = 22,
  });

  final bool isFirst;
  final bool isLast;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final borderRadius = BorderRadius.vertical(
      top: isFirst ? Radius.circular(radius) : Radius.zero,
      bottom: isLast ? Radius.circular(radius) : Radius.zero,
    );
    final side = BorderSide(color: ext.borderColor, width: 1);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ext.cardSurface,
        borderRadius: borderRadius,
        border: Border(
          left: side,
          right: side,
          top: isFirst ? side : BorderSide.none,
          bottom: isLast ? side : BorderSide.none,
        ),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              child,
              if (!isLast) const Divider(height: 1),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact incremental pagination trigger shown at the end of paginated lists.
class LoadMoreListFooter extends StatelessWidget {
  const LoadMoreListFooter({
    super.key,
    required this.remainingCount,
    required this.onLoadMore,
  });

  final int remainingCount;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Center(
        child: OutlinedButton.icon(
          onPressed: onLoadMore,
          icon: const Icon(Icons.expand_more_rounded, size: 18),
          label: Text('Show more ($remainingCount remaining)'),
        ),
      ),
    );
  }
}

/// Coalesces rapid search keystrokes into a single trailing rebuild.
class SearchDebouncer {
  SearchDebouncer({this.delay = const Duration(milliseconds: 220)});

  final Duration delay;
  Timer? _timer;

  void run(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() => cancel();
}

/// Neutral rounded skeleton bar without infinite animations so layout & tests
/// settle immediately.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 12,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: ext.borderColor.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class DashboardLoadingSkeleton extends StatelessWidget {
  const DashboardLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SkeletonBox(height: 170, radius: 26),
        SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: SkeletonBox(height: 92, radius: 22)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBox(height: 92, radius: 22)),
          ],
        ),
        SizedBox(height: 16),
        SkeletonBox(height: 120, radius: 22),
        SizedBox(height: 14),
        SkeletonBox(height: 140, radius: 22),
      ],
    );
  }
}

class ListLoadingSkeleton extends StatelessWidget {
  const ListLoadingSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < itemCount; i++) ...[
          const SoftCard(
            padding: EdgeInsets.all(14),
            child: Row(
              children: [
                SkeletonBox(width: 44, height: 44, radius: 14),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 140, height: 14, radius: 6),
                      SizedBox(height: 8),
                      SkeletonBox(width: 95, height: 11, radius: 6),
                    ],
                  ),
                ),
                SizedBox(width: 12),
                SkeletonBox(width: 68, height: 18, radius: 8),
              ],
            ),
          ),
          if (i < itemCount - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}
