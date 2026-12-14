import 'errors.dart';

abstract final class PhoneUtils {
  static final RegExp _allowedCharsRegex = RegExp(r'^[+\d\s().-]+$');
  static final RegExp _e164Regex = RegExp(r'^\+[1-9]\d{6,14}$');
  static final RegExp _digitsOnlyRegex = RegExp(r'^\d+$');
  static final RegExp _strictTenDigitRegex = RegExp(r'^\d{10}$');

  /// Validates strictly a 10-digit phone number (e.g. "9876543210") and returns `+91<digits>`,
  /// or null if empty or not exactly 10 digits.
  static String? tryNormalizeTenDigit(String raw) {
    final trimmed = raw.trim();
    if (!_strictTenDigitRegex.hasMatch(trimmed)) {
      return null;
    }
    return '+91$trimmed';
  }

  /// Strictly requires a mandatory 10-digit phone number for account registration.
  static String normalizeTenDigit(String raw, {String field = 'phone'}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Phone number is required. Enter a 10-digit phone number.',
        field: field,
      );
    }
    if (!_strictTenDigitRegex.hasMatch(trimmed)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Phone number must be exactly 10 digits.',
        field: field,
      );
    }
    return '+91$trimmed';
  }

  /// Normalizes Indian & international phone numbers into canonical E.164
  /// (e.g. "98765 43210" -> "+919876543210"). Returns null if invalid.
  static String? tryNormalize(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !_allowedCharsRegex.hasMatch(trimmed)) {
      return null;
    }

    var compact = trimmed.replaceAll(RegExp(r'[\s().-]'), '');
    if (compact.startsWith('00')) {
      compact = '+${compact.substring(2)}';
    }

    if (compact.startsWith('+')) {
      final rest = compact.substring(1);
      if (rest.contains('+') || !_digitsOnlyRegex.hasMatch(rest)) {
        return null;
      }
      final candidate = '+$rest';
      return _e164Regex.hasMatch(candidate) ? candidate : null;
    }

    if (!_digitsOnlyRegex.hasMatch(compact)) {
      return null;
    }

    // Strip single leading trunk zero (e.g. 09876543210 -> 9876543210)
    if (compact.length == 11 && compact.startsWith('0')) {
      compact = compact.substring(1);
    }

    // Default 10-digit mobile numbers to India (+91)
    if (compact.length == 10) {
      return '+91$compact';
    }

    // 12 digits starting with India code 91 (e.g. 919876543210)
    if (compact.length == 12 && compact.startsWith('91')) {
      final candidate = '+$compact';
      return _e164Regex.hasMatch(candidate) ? candidate : null;
    }

    return null;
  }

  static String normalize(String raw, {String field = 'phone'}) {
    final normalized = tryNormalize(raw);
    if (normalized == null) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter a valid mobile number (e.g. 9876543210 or +91 9876543210).',
        field: field,
      );
    }
    return normalized;
  }
}
