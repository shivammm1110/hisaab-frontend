import 'errors.dart';

/// Money helpers operating strictly in integer paise (₹1 = 100 paise).
///
/// Follows Section F2 of the Hisaab blueprint:
/// - Never uses floating-point parsing (`double.parse`).
/// - Validates amounts within 1 .. 1,000,000,000 paise (₹1 crore).
/// - Formats using Indian (`en-IN`) digit grouping (`₹1,23,456.78`).
abstract final class Money {
  static const int minPaise = 1;
  static const int maxPaise = 1000000000; // ₹1,00,00,000 (₹1 crore)

  static final RegExp _validInputPattern = RegExp(r'^\d+(?:\.\d{0,2})?$');

  /// Parses a rupee string (e.g. "1833.33", "₹5,500", "100.5") into integer paise.
  /// Throws [AppException] with [AppErrorCode.validationFailed] if invalid or out of range.
  static int parsePaise(
    String rawInput, {
    int min = minPaise,
    int max = maxPaise,
    String? field,
  }) {
    final cleaned = rawInput
        .trim()
        .replaceAll('₹', '')
        .replaceAll(',', '')
        .replaceAll(' ', '');

    if (cleaned.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter an amount.',
        field: field,
      );
    }

    if (cleaned.startsWith('-')) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount must be positive.',
        field: field,
      );
    }

    final normalized = cleaned.startsWith('.') ? '0$cleaned' : cleaned;
    if (!_validInputPattern.hasMatch(normalized)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter a valid amount with at most two decimals.',
        field: field,
      );
    }

    final parts = normalized.split('.');
    final rupeesPart = int.tryParse(parts[0]);
    if (rupeesPart == null) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount is too large.',
        field: field,
      );
    }

    final decimalStr = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
    final paisePart = int.parse(decimalStr);

    if (rupeesPart > (max ~/ 100) + 1) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Amount cannot exceed ${formatInr(max)}.',
        field: field,
      );
    }

    final totalPaise = rupeesPart * 100 + paisePart;
    if (totalPaise < min || totalPaise > max) {
      throw AppException(
        AppErrorCode.validationFailed,
        totalPaise < min
            ? 'Amount must be at least ${formatInr(min)}.'
            : 'Amount cannot exceed ${formatInr(max)}.',
        field: field,
      );
    }
    return totalPaise;
  }

  /// Parses an optional/non-negative rupee string where ₹0.00 is permitted.
  static int parseNonNegativePaise(String rawInput, {String? field}) {
    final cleaned = rawInput
        .trim()
        .replaceAll('₹', '')
        .replaceAll(',', '')
        .replaceAll(' ', '');
    if (cleaned.isEmpty) return 0;
    return parsePaise(cleaned, min: 0, max: maxPaise, field: field);
  }

  /// Formats integer paise into `₹1,23,456.78` using en-IN grouping.
  static String formatInr(
    int paise, {
    bool showSign = false,
    bool omitZeroDecimals = false,
  }) {
    final isNegative = paise < 0;
    final absPaise = paise.abs();
    final rupees = absPaise ~/ 100;
    final cents = absPaise % 100;

    final groupedRupees = _formatIndianInt(rupees);
    final sign = isNegative
        ? '−'
        : (showSign && paise > 0 ? '+' : '');

    if (omitZeroDecimals && cents == 0) {
      return '$sign₹$groupedRupees';
    }
    final decimals = cents.toString().padLeft(2, '0');
    return '$sign₹$groupedRupees.$decimals';
  }

  /// Formats integer paise into an editable rupee string (without currency symbol or commas).
  static String toEditableString(int paise) {
    final abs = paise.abs();
    final rupees = abs ~/ 100;
    final cents = abs % 100;
    if (cents == 0) return '$rupees';
    return '$rupees.${cents.toString().padLeft(2, '0')}';
  }

  /// Formats integer paise into compact Indian units (`₹1.2L`, `₹4.5k`) for charts.
  static String formatCompactInr(int paise) {
    final absRupees = paise.abs() / 100.0;
    final sign = paise < 0 ? '−' : '';
    if (absRupees >= 10000000) {
      return '$sign₹${(absRupees / 10000000).toStringAsFixed(1)}Cr';
    }
    if (absRupees >= 100000) {
      return '$sign₹${(absRupees / 100000).toStringAsFixed(1)}L';
    }
    if (absRupees >= 1000) {
      return '$sign₹${(absRupees / 1000).toStringAsFixed(1)}k';
    }
    return '$sign₹${(paise.abs() ~/ 100)}';
  }

  static String _formatIndianInt(int value) {
    final str = value.toString();
    if (str.length <= 3) return str;
    final lastThree = str.substring(str.length - 3);
    var rest = str.substring(0, str.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) {
      groups.insert(0, rest);
    }
    return '${groups.join(',')},$lastThree';
  }
}
