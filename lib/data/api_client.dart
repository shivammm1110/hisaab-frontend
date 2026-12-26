import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../app/env.dart';
import '../domain/errors.dart';
import 'http_client_factory.dart';

const int _jsonIsolateDecodeThresholdChars = 16 * 1024;

Map<String, dynamic> _decodeJsonResponseInIsolate(String body) {
  final raw = jsonDecode(body);
  if (raw is Map<String, dynamic>) {
    return raw;
  }
  return const <String, dynamic>{};
}

/// Persistent HTTP client with cookie-jar management for Express + Better Auth.
class HisaabApiClient {
  HisaabApiClient({
    SharedPreferences? prefs,
    http.Client? httpClient,
    String? initialBaseUrl,
  })  : _prefs = prefs,
        _http = httpClient ?? createPlatformHttpClient(),
        _cookies = _loadStoredCookies(prefs),
        _lockedBaseUrl = _resolveLockedBaseUrl(initialBaseUrl),
        _customBaseUrl = _loadSavedBaseUrl(prefs);

  static const _cookiesKey = 'hisaab_api_cookies_v1';
  static const _baseUrlKey = 'hisaab_api_base_url_v1';
  static String get _nativeOrigin => AppEnv.apiOrigin;
  static Duration get _timeout => AppEnv.apiTimeout;

  static final RegExp _setCookieSplitRegex = RegExp(
    r",\s*(?=[!#$%&'*+\-.^_`|~0-9A-Za-z]+=)",
  );

  final SharedPreferences? _prefs;
  final http.Client _http;
  final Map<String, String> _cookies;
  final String? _lockedBaseUrl;
  String? _customBaseUrl;
  bool _verifiedCustomBaseUrl = false;
  String? _autoAndroidUrl;
  DateTime? _lastWarmUpAt;
  Future<void>? _warmUpInFlight;
  Future<bool>? _refreshInFlight;

  /// Decodes a JSON object response on a worker isolate when large enough
  /// to block a 60fps UI frame on the main isolate.
  static Future<Map<String, dynamic>> decodeJsonResponseObject(
    String body,
  ) async {
    if (body.length >= _jsonIsolateDecodeThresholdChars) {
      return compute(_decodeJsonResponseInIsolate, body);
    }
    return _decodeJsonResponseInIsolate(body);
  }

  static Map<String, String> _loadStoredCookies(SharedPreferences? prefs) {
    final raw = prefs?.getString(_cookiesKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in decoded.entries)
          if (e.value is String && (e.value as String).isNotEmpty)
            e.key: e.value as String,
      };
    } catch (_) {
      return {};
    }
  }

  static String? _resolveLockedBaseUrl(String? initialBaseUrl) {
    if (initialBaseUrl != null && initialBaseUrl.trim().isNotEmpty) {
      return _normalizeBaseUrl(initialBaseUrl);
    }
    final envBaseUrl = AppEnv.apiBaseUrl;
    if (envBaseUrl != null && envBaseUrl.isNotEmpty) {
      return _normalizeBaseUrl(envBaseUrl);
    }
    return null;
  }

  static String? _loadSavedBaseUrl(SharedPreferences? prefs) {
    final stored = prefs?.getString(_baseUrlKey);
    if (stored != null && stored.trim().isNotEmpty) {
      final normalized = _normalizeBaseUrl(stored);
      final host = Uri.tryParse(normalized)?.host;
      if (host == '10.0.0.0' || host == '0.0.0.0') {
        prefs?.remove(_baseUrlKey);
        return null;
      }
      return normalized;
    }
    return null;
  }

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static String platformDefaultBaseUrl() {
    final envBaseUrl = AppEnv.apiBaseUrl;
    if (envBaseUrl != null && envBaseUrl.isNotEmpty) {
      return _normalizeBaseUrl(envBaseUrl);
    }
    return 'http://localhost:3000';
  }

  String get baseUrl =>
      _lockedBaseUrl ??
      _customBaseUrl ??
      _autoAndroidUrl ??
      platformDefaultBaseUrl();

  bool get hasRefreshToken =>
      _cookies.keys.any((k) => k.contains('refresh_token'));

  bool get hasSessionCookie =>
      _cookies.keys.any((k) => k.contains('session_token')) || hasRefreshToken;

  Future<void> setBaseUrl(String? rawUrl) async {
    _autoAndroidUrl = null;
    _verifiedCustomBaseUrl = false;
    if (rawUrl == null || rawUrl.trim().isEmpty) {
      _customBaseUrl = null;
      await _prefs?.remove(_baseUrlKey);
      return;
    }
    final normalized = _normalizeBaseUrl(rawUrl);
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter a valid http:// or https:// server URL.',
      );
    }
    _customBaseUrl = normalized;
    await _prefs?.setString(_baseUrlKey, normalized);
  }

  Future<void> clearCookies() async {
    _cookies.clear();
    await _prefs?.remove(_cookiesKey);
  }

  Future<bool> _probeHealth(
    String candidateBaseUrl, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    try {
      final uri = Uri.parse('$candidateBaseUrl/api/v1/health');
      final res = await _http.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (!kIsWeb) 'Origin': _nativeOrigin,
        },
      ).timeout(timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return false;
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final data = decoded['data'];
        return data is Map<String, dynamic> && data['status'] == 'ok';
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> checkHealthAt(String rawUrl) async {
    final normalized = _normalizeBaseUrl(rawUrl);
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter a valid http:// or https:// server URL.',
      );
    }
    return _probeHealth(normalized, timeout: const Duration(seconds: 20));
  }

  Future<bool> checkHealth() async {
    try {
      final res = await getJson('/api/v1/health');
      final data = res['data'] as Map<String, dynamic>?;
      return data?['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  /// Sends a silent non-blocking `/api/v1/health` wake-up ping (debounced) so
  /// cold-sleeping servers (e.g. Render free tier) boot while Splash/UI renders.
  Future<void> warmUp() {
    final inFlight = _warmUpInFlight;
    if (inFlight != null) return inFlight;

    final now = DateTime.now();
    if (_lastWarmUpAt != null &&
        now.difference(_lastWarmUpAt!) < const Duration(minutes: 2)) {
      return Future.value();
    }

    _lastWarmUpAt = now;
    final future = () async {
      try {
        final targetBase = await _resolveEffectiveBaseUrl();
        await _probeHealth(
          targetBase,
          timeout: const Duration(seconds: 30),
        );
      } catch (_) {
        // Best-effort warm-up only; normal requests handle errors explicitly.
      } finally {
        _warmUpInFlight = null;
      }
    }();
    _warmUpInFlight = future;
    return future;
  }

  Future<String?> _probeDefaultBaseUrl() async {
    if (await _probeHealth(
      'http://localhost:3000',
      timeout: const Duration(seconds: 15),
    )) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        _autoAndroidUrl = 'http://localhost:3000';
      }
      return 'http://localhost:3000';
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      if (await _probeHealth(
        'http://10.0.2.2:3000',
        timeout: const Duration(seconds: 6),
      )) {
        _autoAndroidUrl = 'http://10.0.2.2:3000';
        return _autoAndroidUrl!;
      }
    }
    return null;
  }

  Future<String> _resolveEffectiveBaseUrl() async {
    if (_lockedBaseUrl != null) return _lockedBaseUrl;
    if (_customBaseUrl != null) {
      if (_verifiedCustomBaseUrl) return _customBaseUrl!;
      if (await _probeHealth(
        _customBaseUrl!,
        timeout: const Duration(seconds: 4),
      )) {
        _verifiedCustomBaseUrl = true;
        return _customBaseUrl!;
      }
      final fallback = await _probeDefaultBaseUrl();
      if (fallback != null) {
        _customBaseUrl = null;
        _verifiedCustomBaseUrl = false;
        await _prefs?.remove(_baseUrlKey);
        return fallback;
      }
      throw AppException(
        AppErrorCode.internal,
        'Cannot reach backend at ${_customBaseUrl!}. Make sure the Express backend server is running (and on a USB Android phone, run "adb reverse tcp:3000 tcp:3000").',
      );
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return 'http://localhost:3000';
    }
    if (_autoAndroidUrl != null) return _autoAndroidUrl!;

    final resolved = await _probeDefaultBaseUrl();
    if (resolved != null) return resolved;

    throw AppException(
      AppErrorCode.internal,
      'Cannot reach backend on localhost:3000 or 10.0.2.2:3000. Make sure the Express backend server is running (and on a USB Android phone, run "adb reverse tcp:3000 tcp:3000").',
    );
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
  }) {
    return _request('GET', path, query: query);
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) {
    return _request('POST', path, body: body, extraHeaders: headers);
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) {
    return _request('PATCH', path, body: body, extraHeaders: headers);
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) {
    return _request('PUT', path, body: body, extraHeaders: headers);
  }

  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) {
    return _request('DELETE', path, body: body, extraHeaders: headers);
  }

  /// Opens a streaming Server-Sent Events (SSE) HTTP connection with auth
  /// cookies and native `Origin` header attached.
  Future<http.StreamedResponse> openEventStream(String path) async {
    final targetBaseUrl = await _resolveEffectiveBaseUrl();
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$targetBaseUrl$normalizedPath');

    Future<http.StreamedResponse> sendOpen() {
      final request = http.Request('GET', uri);
      request.headers['Accept'] = 'text/event-stream';
      request.headers['Cache-Control'] = 'no-cache';
      if (!kIsWeb) request.headers['Origin'] = _nativeOrigin;
      if (_cookies.isNotEmpty) {
        request.headers['Cookie'] =
            _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      }
      return _http.send(request).timeout(_timeout);
    }

    var streamed = await sendOpen();
    if (streamed.statusCode == 401 && (hasRefreshToken || kIsWeb)) {
      await streamed.stream.drain<void>().catchError((_) {});
      if (await _refreshSession()) {
        streamed = await sendOpen();
      }
    }
    return streamed;
  }

  static bool _isRefreshEligiblePath(String normalizedPath) {
    return normalizedPath != '/api/auth/refresh' &&
        !normalizedPath.startsWith('/api/auth/sign-in/') &&
        !normalizedPath.startsWith('/api/auth/sign-up/') &&
        normalizedPath != '/api/auth/sign-out';
  }

  Future<bool> _refreshSession() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;

    final future = () async {
      try {
        final targetBaseUrl = await _resolveEffectiveBaseUrl();
        final uri = Uri.parse('$targetBaseUrl/api/auth/refresh');
        final headers = <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          if (!kIsWeb) 'Origin': _nativeOrigin,
          if (_cookies.isNotEmpty)
            'Cookie':
                _cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
        };
        final res = await _http
            .post(uri, headers: headers, body: '{}')
            .timeout(_timeout);
        await _captureCookies(res.headers['set-cookie']);
        if (res.statusCode >= 200 && res.statusCode < 300) {
          return true;
        }
        if (res.statusCode == 401 || res.statusCode == 403) {
          await clearCookies();
        }
        return false;
      } catch (_) {
        return false;
      } finally {
        _refreshInFlight = null;
      }
    }();
    _refreshInFlight = future;
    return future;
  }

  Future<http.Response> _dispatchRequest(
    String method,
    Uri uri,
    String? encodedBody,
    Map<String, String>? extraHeaders,
    String targetBaseUrl,
  ) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (!kIsWeb) 'Origin': _nativeOrigin,
      if (_cookies.isNotEmpty)
        'Cookie': _cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
      if (encodedBody != null) 'Content-Type': 'application/json',
      ...?extraHeaders,
    };

    try {
      return switch (method) {
        'GET' => await _http.get(uri, headers: headers).timeout(_timeout),
        'POST' => await _http
            .post(uri, headers: headers, body: encodedBody)
            .timeout(_timeout),
        'PATCH' => await _http
            .patch(uri, headers: headers, body: encodedBody)
            .timeout(_timeout),
        'PUT' => await _http
            .put(uri, headers: headers, body: encodedBody)
            .timeout(_timeout),
        'DELETE' => await _http
            .delete(uri, headers: headers, body: encodedBody)
            .timeout(_timeout),
        _ => throw ArgumentError('Unsupported HTTP method: $method'),
      };
    } on TimeoutException {
      _autoAndroidUrl = null;
      _verifiedCustomBaseUrl = false;
      throw AppException(
        AppErrorCode.internal,
        'Server timed out at $targetBaseUrl. Make sure the Express backend is running.',
      );
    } on http.ClientException catch (e) {
      _autoAndroidUrl = null;
      _verifiedCustomBaseUrl = false;
      throw AppException(
        AppErrorCode.internal,
        'Cannot reach backend at $targetBaseUrl (${e.message}). Make sure the backend server is running.',
      );
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    Map<String, String>? extraHeaders,
    bool retryOnUnauthorized = true,
  }) async {
    final targetBaseUrl = await _resolveEffectiveBaseUrl();
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final baseUri = Uri.parse('$targetBaseUrl$normalizedPath');
    final cleanQuery = <String, String>{};
    if (query != null) {
      for (final e in query.entries) {
        if (e.value.isNotEmpty) cleanQuery[e.key] = e.value;
      }
    }
    final uri = cleanQuery.isEmpty
        ? baseUri
        : baseUri.replace(queryParameters: cleanQuery);

    final encodedBody = body == null ? null : jsonEncode(body);
    var response = await _dispatchRequest(
      method,
      uri,
      encodedBody,
      extraHeaders,
      targetBaseUrl,
    );
    await _captureCookies(response.headers['set-cookie']);

    if (retryOnUnauthorized &&
        response.statusCode == 401 &&
        _isRefreshEligiblePath(normalizedPath) &&
        (hasRefreshToken || kIsWeb)) {
      final refreshed = await _refreshSession();
      if (refreshed) {
        response = await _dispatchRequest(
          method,
          uri,
          encodedBody,
          extraHeaders,
          targetBaseUrl,
        );
        await _captureCookies(response.headers['set-cookie']);
      }
    }

    Map<String, dynamic> decoded = {};
    final responseBody = response.body;
    if (responseBody.trim().isNotEmpty) {
      try {
        decoded = await decodeJsonResponseObject(responseBody);
      } catch (_) {
        if (response.statusCode >= 400) {
          throw AppException(
            _mapStatusToCode(response.statusCode),
            'Request failed (${response.statusCode}).',
          );
        }
      }
    }

    if (response.statusCode >= 400 || decoded['error'] != null) {
      throw _buildException(response.statusCode, decoded);
    }

    return decoded;
  }

  Future<void> _captureCookies(String? setCookieHeader) async {
    if (setCookieHeader == null || setCookieHeader.trim().isEmpty) return;

    var changed = false;
    for (final rawCookie in setCookieHeader.split(_setCookieSplitRegex)) {
      final parts = rawCookie.split(';');
      if (parts.isEmpty) continue;
      final nv = parts.first.trim();
      final eq = nv.indexOf('=');
      if (eq <= 0) continue;

      final name = nv.substring(0, eq).trim();
      final value = nv.substring(eq + 1).trim();
      final hasZeroMaxAge = parts.skip(1).any(
            (attr) => attr.trim().toLowerCase() == 'max-age=0',
          );

      if (value.isEmpty || hasZeroMaxAge) {
        if (_cookies.remove(name) != null) changed = true;
      } else {
        _cookies[name] = value;
        changed = true;
      }
    }

    if (changed) {
      await _prefs?.setString(_cookiesKey, jsonEncode(_cookies));
    }
  }

  AppException _buildException(int status, Map<String, dynamic> body) {
    // 1. Standard /api/v1 error envelope: { error: { code, message, details } }
    final apiErr = body['error'];
    if (apiErr is Map<String, dynamic>) {
      final wireCode = apiErr['code'] as String?;
      final message =
          (apiErr['message'] as String?) ?? 'Request failed ($status).';
      final details = apiErr['details'] is Map<String, dynamic>
          ? Map<String, Object?>.from(apiErr['details'] as Map<String, dynamic>)
          : null;
      final field = details?['field'] as String?;
      return AppException(
        _mapWireCode(wireCode, status),
        message,
        field: field,
        details: details,
      );
    }

    // 2. Better Auth error body: { code, message }
    final baCode = body['code'] as String?;
    final baMsg = (body['message'] as String?) ?? 'Request failed ($status).';
    return AppException(
      _mapBetterAuthCode(baCode, status),
      baMsg,
      details: baCode != null ? {'betterAuthCode': baCode} : null,
    );
  }

  AppErrorCode _mapWireCode(String? wireCode, int status) {
    if (wireCode != null) {
      for (final c in AppErrorCode.values) {
        if (c.wireCode == wireCode) return c;
      }
    }
    return _mapStatusToCode(status);
  }

  AppErrorCode _mapBetterAuthCode(String? code, int status) {
    if (code == 'EMAIL_NOT_VERIFIED') return AppErrorCode.forbidden;
    if (code == 'INVALID_EMAIL_OR_PASSWORD' || code == 'INVALID_TOKEN') {
      return AppErrorCode.unauthenticated;
    }
    if (code == 'TOO_MANY_REQUESTS' || code == 'TOO_MANY_ATTEMPTS') {
      return AppErrorCode.rateLimited;
    }
    if (code != null &&
        (code.contains('OTP') ||
            code.contains('PASSWORD') ||
            code.contains('EMAIL') ||
            code.contains('USER_ALREADY_EXISTS'))) {
      return AppErrorCode.validationFailed;
    }
    return _mapStatusToCode(status);
  }

  AppErrorCode _mapStatusToCode(int status) {
    return switch (status) {
      400 => AppErrorCode.badRequest,
      401 => AppErrorCode.unauthenticated,
      403 => AppErrorCode.forbidden,
      404 => AppErrorCode.notFound,
      409 => AppErrorCode.versionConflict,
      410 => AppErrorCode.groupDeleted,
      422 => AppErrorCode.validationFailed,
      429 => AppErrorCode.rateLimited,
      _ => AppErrorCode.internal,
    };
  }
}
