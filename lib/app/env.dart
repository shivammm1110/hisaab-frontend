import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Reads non-secret frontend runtime configuration from `.env` and `--dart-define`.
class AppEnv {
  AppEnv._();

  static const _compileTimeBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const _compileTimeOrigin = String.fromEnvironment('API_ORIGIN');
  static const _compileTimeAppEnv = String.fromEnvironment('APP_ENV');
  static const _compileTimeTimeoutSeconds =
      String.fromEnvironment('API_TIMEOUT_SECONDS');

  /// Loads environment variables from [fileName] if bundled, ignoring missing files cleanly.
  static Future<void> load({String fileName = '.env'}) async {
    await dotenv.load(fileName: fileName, isOptional: true);
  }

  static String? _read(String key, String compileTimeValue) {
    final trimmedCompile = compileTimeValue.trim();
    if (trimmedCompile.isNotEmpty) return trimmedCompile;
    if (!dotenv.isInitialized) return null;
    final fromFile = dotenv.maybeGet(key)?.trim();
    if (fromFile == null || fromFile.isEmpty) return null;
    return fromFile;
  }

  static String? get apiBaseUrl => _read('API_BASE_URL', _compileTimeBaseUrl);

  static String get apiOrigin =>
      _read('API_ORIGIN', _compileTimeOrigin) ?? 'hisaab://app';

  static String get appEnv =>
      _read('APP_ENV', _compileTimeAppEnv) ?? 'development';

  static Duration get apiTimeout {
    final raw = _read('API_TIMEOUT_SECONDS', _compileTimeTimeoutSeconds);
    final parsed = raw == null ? null : int.tryParse(raw);
    if (parsed != null && parsed >= 5 && parsed <= 180) {
      return Duration(seconds: parsed);
    }
    return const Duration(seconds: 45);
  }
}
