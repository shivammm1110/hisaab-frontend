import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'errors.dart';

class PasswordStrength {
  const PasswordStrength({
    required this.score,
    required this.label,
    required this.errorMessage,
  });

  final int score; // 0..4
  final String label;
  final String? errorMessage;
}

abstract final class PasswordPolicy {
  static const int minLength = 10;

  static const Set<String> _commonPasswords = {
    '1234567890',
    '12345678901',
    '123456789012',
    'password123',
    'password1234',
    'qwerty12345',
    'qwertyuiop',
    'letmein1234',
    'admin123456',
    'welcome1234',
    'india123456',
    'hisaab12345',
    'iloveyou123',
    'abcdefghij',
    '0000000000',
  };

  static PasswordStrength evaluate(String password) {
    final trimmed = password.trim();
    if (trimmed.isEmpty) {
      return const PasswordStrength(
        score: 0,
        label: 'Enter a password',
        errorMessage: 'Password is required.',
      );
    }
    if (password.length < minLength) {
      return const PasswordStrength(
        score: 1,
        label: 'Too short',
        errorMessage: 'Use at least 10 characters.',
      );
    }
    if (_commonPasswords.contains(password.toLowerCase())) {
      return const PasswordStrength(
        score: 1,
        label: 'Too common',
        errorMessage: 'Choose a less common password.',
      );
    }

    var score = 1;
    if (password.length >= 12) score++;
    if (RegExp(r'[A-Z]').hasMatch(password) && RegExp(r'[a-z]').hasMatch(password)) {
      score++;
    }
    if (RegExp(r'\d').hasMatch(password) || RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
      score++;
    }
    final clamped = score.clamp(2, 4);
    final label = switch (clamped) {
      2 => 'Fair',
      3 => 'Strong',
      _ => 'Very strong',
    };
    return PasswordStrength(score: clamped, label: label, errorMessage: null);
  }

  static void validateOrThrow(String password, {String field = 'password'}) {
    final result = evaluate(password);
    if (result.errorMessage != null) {
      throw AppException(
        AppErrorCode.validationFailed,
        result.errorMessage!,
        field: field,
      );
    }
  }

  static String sha256Hex(String input) {
    final bytes = utf8.encode(input);
    return sha256.convert(bytes).toString();
  }

  static String hashPassword(String password, String salt) {
    return sha256Hex('$salt:$password');
  }
}
