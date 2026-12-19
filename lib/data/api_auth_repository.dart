import 'package:flutter/foundation.dart' show kIsWeb;

import '../domain/errors.dart';
import '../domain/models.dart';
import '../domain/password_policy.dart';
import '../domain/phone.dart';
import 'api_client.dart';
import 'local_api_cache.dart';
import 'local_database.dart';
import 'repositories.dart';

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository({
    required this._client,
    required this._shadowDb,
    this.cache,
    this._onCacheRestored,
    this._onSessionReady,
    this._onSignedOut,
  });

  final HisaabApiClient _client;
  final LocalHisaabDatabase _shadowDb;
  final LocalApiCache? cache;
  final void Function()? _onCacheRestored;
  final Future<void> Function()? _onSessionReady;
  final void Function()? _onSignedOut;

  UserProfile? _currentUser;
  List<AuthSessionInfo> _sessions = const [];

  @override
  UserProfile? get currentUser => _currentUser;

  @override
  String? get pendingInviteToken => _shadowDb.pendingInviteToken;

  @override
  void setPendingInviteToken(String? token) {
    _shadowDb.pendingInviteToken =
        (token == null || token.trim().isEmpty) ? null : token.trim();
    _shadowDb.persist();
  }

  /// Attempts to restore an existing authenticated session on app startup.
  /// When [fastCacheBoot] is true and cached local storage data exists,
  /// restores cached state immediately so the first screen renders without blocking on network.
  Future<UserProfile?> restoreSession({bool fastCacheBoot = false}) async {
    if (!kIsWeb && !_client.hasSessionCookie) {
      _currentUser = null;
      _sessions = const [];
      _shadowDb.syncOnlineUser(null);
      cache?.clearUser();
      return null;
    }

    final cachedUser = cache?.loadUser();
    if (cachedUser != null) {
      _currentUser = cachedUser;
      _sessions = cache?.loadSessions(cachedUser.id) ?? const [];
      _shadowDb.syncOnlineUser(cachedUser);
      _onCacheRestored?.call();
      if (fastCacheBoot) {
        return _currentUser;
      }
    }

    try {
      await _hydrateAuthenticatedState();
      return _currentUser;
    } on AppException catch (e) {
      if (e.code == AppErrorCode.unauthenticated ||
          e.code == AppErrorCode.forbidden) {
        await _clearLocalSession();
        return null;
      }
      // Network/offline: keep existing cookies and any cached user so offline/cache still renders.
      if (cachedUser != null) {
        return _currentUser;
      }
      _currentUser = null;
      _sessions = const [];
      _shadowDb.syncOnlineUser(null);
      return null;
    }
  }

  @override
  Future<void> refresh() async {
    await _hydrateUserAndSessions();
  }

  @override
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();
    final rawPhone = (phone ?? '').trim();
    PhoneUtils.normalizeTenDigit(rawPhone, field: 'phone');

    if (cleanName.length < 2 || cleanName.length > 60) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter your full name (2–60 characters).',
        field: 'name',
      );
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter a valid email address.',
        field: 'email',
      );
    }
    PasswordPolicy.validateOrThrow(password);

    final res = await _client.postJson(
      '/api/auth/sign-up/email',
      body: {
        'name': cleanName,
        'email': cleanEmail,
        'password': password,
        'phone': rawPhone,
      },
    );

    final rawUser = res['user'] as Map<String, dynamic>?;
    final now = DateTime.now().toUtc();
    final user = rawUser != null
        ? _userFromBetterAuth(rawUser)
        : UserProfile(
            id: 'pending',
            name: cleanName,
            email: cleanEmail,
            emailVerified: false,
            passwordHash: '',
            timezone: 'Asia/Kolkata',
            theme: AppThemePreference.light,
            currency: 'INR',
            createdAt: now,
            updatedAt: now,
          );

    if (res['token'] != null || user.emailVerified) {
      await _hydrateAuthenticatedState();
    }

    return AuthResult(user: _currentUser ?? user);
  }

  @override
  Future<AuthResult> verifyEmail({
    required String email,
    required String code,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(cleanCode)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter the 6-digit verification code.',
        field: 'code',
      );
    }

    await _client.postJson(
      '/api/auth/email-otp/verify-email',
      body: {
        'email': cleanEmail,
        'otp': cleanCode,
      },
    );

    await _hydrateAuthenticatedState();
    return AuthResult(user: _requireCurrentUser());
  }

  @override
  Future<String?> resendVerificationCode(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    await _client.postJson(
      '/api/auth/email-otp/send-verification-otp',
      body: {
        'email': cleanEmail,
        'type': 'email-verification',
      },
    );
    return null;
  }

  static ({bool isEmail, String value}) _normalizeIdentifier(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.contains('@')) {
      final cleanEmail = trimmed.toLowerCase();
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Enter a valid email address or 10-digit phone number.',
          field: 'email',
        );
      }
      return (isEmail: true, value: cleanEmail);
    }
    final normalizedPhone = PhoneUtils.tryNormalizeTenDigit(trimmed) ??
        PhoneUtils.tryNormalize(trimmed);
    if (normalizedPhone == null) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter a valid email address or 10-digit phone number.',
        field: 'email',
      );
    }
    return (isEmail: false, value: normalizedPhone);
  }

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final rawIdentifier = email.trim();
    if (rawIdentifier.isEmpty || password.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter your email or 10-digit phone number and password.',
      );
    }

    final parsed = _normalizeIdentifier(rawIdentifier);
    final isEmail = parsed.isEmail;
    final requestIdentifier = parsed.value;

    try {
      if (isEmail) {
        await _client.postJson(
          '/api/auth/sign-in/email',
          body: {
            'email': requestIdentifier,
            'password': password,
          },
        );
      } else {
        await _client.postJson(
          '/api/auth/sign-in/identifier',
          body: {
            'identifier': requestIdentifier,
            'password': password,
          },
        );
      }
    } on AppException catch (e) {
      final isUnverified = e.code == AppErrorCode.forbidden &&
          (e.details?['betterAuthCode'] == 'EMAIL_NOT_VERIFIED' ||
              e.message.toLowerCase().contains('verify'));
      if (isUnverified) {
        final verifyEmailAddress =
            (e.details?['unverifiedEmail'] as String?) ??
                (isEmail ? requestIdentifier : '');
        if (verifyEmailAddress.isNotEmpty) {
          try {
            await resendVerificationCode(verifyEmailAddress);
          } catch (_) {
            // Ignore 60s resend cooldown so user can still enter existing code.
          }
        }
        throw AppException(
          AppErrorCode.forbidden,
          'Please verify your email first.',
          details: {'unverifiedEmail': verifyEmailAddress},
        );
      }
      if (!isEmail && e.code == AppErrorCode.notFound) {
        throw AppException(
          AppErrorCode.notFound,
          'Phone number login is not available on this server yet (404). Redeploy the backend to the latest version or sign in with your email address.',
        );
      }
      rethrow;
    }

    await _hydrateAuthenticatedState();
    return AuthResult(user: _requireCurrentUser());
  }

  @override
  Future<UserProfile> loginDemoAccount() async {
    throw AppException(
      AppErrorCode.badRequest,
      'Demo workspace is offline-only. Create an account or sign in to save your details in MongoDB Atlas.',
    );
  }

  @override
  Future<String?> requestPasswordReset(String email) async {
    final parsed = _normalizeIdentifier(email);
    try {
      await _client.postJson(
        '/api/auth/password-reset/request',
        body: {'identifier': parsed.value},
      );
    } on AppException catch (e) {
      if (e.code == AppErrorCode.notFound && parsed.isEmail) {
        await _client.postJson(
          '/api/auth/email-otp/request-password-reset',
          body: {'email': parsed.value},
        );
      } else {
        rethrow;
      }
    }
    return null;
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final parsed = _normalizeIdentifier(email);
    final cleanCode = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(cleanCode)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter the 6-digit reset code.',
        field: 'code',
      );
    }
    PasswordPolicy.validateOrThrow(newPassword, field: 'newPassword');

    try {
      await _client.postJson(
        '/api/auth/password-reset/confirm',
        body: {
          'identifier': parsed.value,
          'otp': cleanCode,
          'password': newPassword,
        },
      );
    } on AppException catch (e) {
      if (e.code == AppErrorCode.notFound && parsed.isEmail) {
        await _client.postJson(
          '/api/auth/email-otp/reset-password',
          body: {
            'email': parsed.value,
            'otp': cleanCode,
            'password': newPassword,
          },
        );
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _requireCurrentUser();
    if (currentPassword.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Current password is required.',
        field: 'currentPassword',
      );
    }
    PasswordPolicy.validateOrThrow(newPassword, field: 'newPassword');

    await _client.postJson(
      '/api/auth/change-password',
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
        'revokeOtherSessions': false,
      },
    );
  }

  @override
  Future<UserProfile> updateProfile({required String name, String? phone}) async {
    _requireCurrentUser();
    final clean = name.trim();
    if (clean.length < 2 || clean.length > 60) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Name must be between 2 and 60 characters.',
        field: 'name',
      );
    }

    String? normalizedPhone;
    if (phone != null && phone.trim().isNotEmpty) {
      normalizedPhone = PhoneUtils.normalize(phone, field: 'phone');
    }

    final res = await _client.patchJson(
      '/api/v1/me',
      body: {
        'name': clean,
        'phone': ?normalizedPhone,
      },
    );
    final updated = _userFromDto(res['data'] as Map<String, dynamic>);
    _currentUser = updated;
    _shadowDb.syncOnlineUser(updated);
    cache?.saveUser(updated);
    return updated;
  }

  @override
  Future<UserProfile> updatePreferences({
    AppThemePreference? theme,
    String? timezone,
  }) async {
    _requireCurrentUser();
    final res = await _client.patchJson(
      '/api/v1/me',
      body: {
        'theme': ?theme?.name,
        'timezone': ?timezone,
      },
    );
    final updated = _userFromDto(res['data'] as Map<String, dynamic>);
    _currentUser = updated;
    _shadowDb.syncOnlineUser(updated);
    cache?.saveUser(updated);
    return updated;
  }

  @override
  List<AuthSessionInfo> listSessions() => List.unmodifiable(_sessions);

  @override
  Future<void> revokeOtherSessions() async {
    _requireCurrentUser();
    await _client.deleteJson('/api/v1/me/sessions');
    await _fetchSessions();
  }

  @override
  Future<void> logout() async {
    try {
      await _client.postJson('/api/auth/sign-out', body: {});
    } catch (_) {
      // Clear local session state even if network call fails.
    }
    await _clearLocalSession();
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    _requireCurrentUser();
    if (password.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Password is required.',
        field: 'password',
      );
    }

    await _client.postJson(
      '/api/v1/me/delete',
      body: {
        'password': password,
        'confirmation': 'DELETE',
      },
    );
    await _clearLocalSession();
  }

  Future<void> _hydrateUserAndSessions() async {
    try {
      final sessionsFuture = _client
          .getJson('/api/v1/me/sessions')
          .then<Map<String, dynamic>?>((v) => v)
          .catchError((_) => null);
      final results = await Future.wait([
        _client.getJson('/api/v1/me'),
        sessionsFuture,
      ]);
      final meRes = results[0]!;
      final user = _userFromDto(meRes['data'] as Map<String, dynamic>);
      _currentUser = user;
      _shadowDb.syncOnlineUser(user);
      cache?.saveUser(user);
      final sessionsRes = results[1];
      if (sessionsRes != null) {
        _applySessionsResponse(user.id, sessionsRes);
      }
    } on AppException catch (e) {
      if (e.code == AppErrorCode.unauthenticated ||
          e.code == AppErrorCode.forbidden) {
        await _clearLocalSession();
      }
      rethrow;
    }
  }

  Future<void> _hydrateAuthenticatedState() async {
    await _hydrateUserAndSessions();
    if (_onSessionReady != null) {
      await _onSessionReady();
    }
  }

  void _applySessionsResponse(String userId, Map<String, dynamic> res) {
    final list = res['data'] as List? ?? const [];
    _sessions = list.map((raw) {
      final json = raw as Map<String, dynamic>;
      final ua = json['userAgent'] as String?;
      final ip = json['ipAddress'] as String?;
      final isCurrent = (json['isCurrent'] as bool?) ?? false;
      final label = (ua != null && ua.trim().isNotEmpty)
          ? ua.trim()
          : (ip != null && ip.trim().isNotEmpty)
              ? 'Device ($ip)'
              : (isCurrent ? 'This device (Hisaab App)' : 'Signed-in device');
      return AuthSessionInfo(
        id: json['id'] as String,
        userId: userId,
        deviceLabel: label,
        createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
        lastActiveAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
        isCurrent: isCurrent,
      );
    }).toList();
    cache?.saveSessions(userId, _sessions);
  }

  Future<void> _fetchSessions() async {
    final user = _currentUser;
    if (user == null) {
      _sessions = const [];
      return;
    }
    try {
      final res = await _client.getJson('/api/v1/me/sessions');
      _applySessionsResponse(user.id, res);
    } catch (_) {
      // Keep any cached sessions on transient fetch error unless empty.
    }
  }

  Future<void> _clearLocalSession() async {
    final previousUserId = _currentUser?.id ?? cache?.loadUser()?.id;
    _currentUser = null;
    _sessions = const [];
    _shadowDb.syncOnlineUser(null);
    _onSignedOut?.call();
    if (previousUserId != null) {
      cache?.clearUserData(previousUserId);
    } else {
      cache?.clearUser();
    }
    await _client.clearCookies();
  }

  UserProfile _requireCurrentUser() {
    final u = _currentUser;
    if (u == null) {
      throw AppException(
        AppErrorCode.unauthenticated,
        'Please sign in to continue.',
      );
    }
    return u;
  }

  static UserProfile _userFromDto(Map<String, dynamic> json) {
    final themeStr = (json['theme'] as String?) ?? 'light';
    final theme = AppThemePreference.values.firstWhere(
      (t) => t.name == themeStr,
      orElse: () => AppThemePreference.light,
    );
    return UserProfile(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      phone: json['phone'] as String?,
      emailVerified: (json['emailVerified'] as bool?) ?? false,
      passwordHash: '',
      timezone: (json['timezone'] as String?) ?? 'Asia/Kolkata',
      theme: theme,
      currency: (json['currency'] as String?) ?? 'INR',
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
    );
  }

  static UserProfile _userFromBetterAuth(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    return UserProfile(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      phone: json['phone'] as String?,
      emailVerified: (json['emailVerified'] as bool?) ?? false,
      passwordHash: '',
      timezone: (json['timezone'] as String?) ?? 'Asia/Kolkata',
      theme: AppThemePreference.light,
      currency: (json['currency'] as String?) ?? 'INR',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String).toUtc()
          : now,
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String).toUtc()
          : now,
    );
  }
}
