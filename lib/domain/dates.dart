import 'package:intl/intl.dart';
import 'errors.dart';

/// Strict YYYY-MM-DD calendar date utilities to prevent timezone shifts.
abstract final class CalendarDate {
  static final RegExp _isoDateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final DateFormat _monthYearFmt = DateFormat('MMM yyyy');
  static final DateFormat _shortMonthFmt = DateFormat('MMM');
  static final DateFormat _dayMonthYearFmt = DateFormat('d MMM yyyy');
  static final DateFormat _dayMonthFmt = DateFormat('d MMM');
  static final DateFormat _monthDayFmt = DateFormat('MMM d');
  static final DateFormat _monthDayYearFmt = DateFormat('MMM d, yyyy');

  static String today() => fromDateTime(DateTime.now());

  static String fromDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String currentMonthKey() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
  }

  static String monthKeyOf(String ymd) {
    validate(ymd);
    return ymd.substring(0, 7);
  }

  static DateTime parse(String ymd, {String? field}) {
    validate(ymd, field: field);
    final parts = ymd.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static void validate(String ymd, {String? field}) {
    if (!_isoDateRegex.hasMatch(ymd)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Date must be in YYYY-MM-DD format.',
        field: field,
      );
    }
    final parts = ymd.split('-');
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final d = int.parse(parts[2]);
    if (m < 1 || m > 12 || d < 1 || d > 31) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Invalid calendar date.',
        field: field,
      );
    }
    final parsed = DateTime(y, m, d);
    if (parsed.year != y || parsed.month != m || parsed.day != d) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Invalid calendar date.',
        field: field,
      );
    }
  }

  static String shiftMonth(String monthKey, int deltaMonths) {
    final parts = monthKey.split('-');
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final dt = DateTime(y, m + deltaMonths, 1);
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';
  }

  static List<String> lastNMonths(String endMonthKey, int count) {
    final result = <String>[];
    for (var i = count - 1; i >= 0; i--) {
      result.add(shiftMonth(endMonthKey, -i));
    }
    return result;
  }

  static String formatMonthLabel(String monthKey) {
    final parts = monthKey.split('-');
    final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
    return _monthYearFmt.format(dt);
  }

  static String formatShortMonth(String monthKey) {
    final parts = monthKey.split('-');
    final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
    return _shortMonthFmt.format(dt);
  }

  static String formatDisplay(String ymd) {
    final dt = parse(ymd);
    return _dayMonthYearFmt.format(dt);
  }

  static String formatFriendlyDay(String ymd) {
    final now = DateTime.now();
    final todayStr = fromDateTime(now);
    final yesterdayStr = fromDateTime(now.subtract(const Duration(days: 1)));
    if (ymd == todayStr) return 'Today';
    if (ymd == yesterdayStr) return 'Yesterday';
    final dt = parse(ymd);
    if (dt.year == now.year) {
      return _dayMonthFmt.format(dt);
    }
    return _dayMonthYearFmt.format(dt);
  }

  static String formatTimestamp(DateTime utc) {
    final local = utc.toLocal();
    return DateFormat('d MMM yyyy, h:mm a').format(local);
  }

  static String formatCompactActivityTime(DateTime utc) {
    final local = utc.toLocal();
    final now = DateTime.now();
    final diff = now.difference(local);
    if (!diff.isNegative) {
      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    }
    final todayDate = DateTime(now.year, now.month, now.day);
    final targetDate = DateTime(local.year, local.month, local.day);
    final dayDiff = todayDate.difference(targetDate).inDays;
    if (dayDiff == 0 && !diff.isNegative) {
      return '${diff.inHours}h ago';
    }
    if (dayDiff == 1) return 'Yesterday';
    if (local.year == now.year) return _monthDayFmt.format(local);
    return _monthDayYearFmt.format(local);
  }

  static int daysInMonth(String monthKey) {
    final parts = monthKey.split('-');
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    return DateTime(y, m + 1, 0).day;
  }
}
