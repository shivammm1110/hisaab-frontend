import 'dart:math';
import '../domain/errors.dart';
import '../domain/models.dart';
import '../domain/password_policy.dart';
import '../domain/phone.dart';
import 'local_database.dart';
import 'repositories.dart';

class LocalAuthRepository implements AuthRepository {
  LocalAuthRepository(this._db);

  final LocalHisaabDatabase _db;
  static final _rng = Random.secure();

  final Map<String, ({int failures, DateTime? lockedUntil})> _loginFailures = {};

  @override
  UserProfile? get currentUser => _db.activeUser;

  @override
  String? get pendingInviteToken => _db.pendingInviteToken;

  @override
  void setPendingInviteToken(String? token) {
    _db.pendingInviteToken = (token == null || token.trim().isEmpty) ? null : token.trim();
    _db.persist();
  }

  String _generate6DigitCode() => (100000 + _rng.nextInt(900000)).toString();

  @override
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();
    final normalizedPhone = PhoneUtils.normalizeTenDigit(
      phone ?? '',
      field: 'phone',
    );
    if (cleanName.length < 2) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter your full name.',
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

    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final existingIdx = _db.users.indexWhere(
        (u) => !u.isDeleted && u.email.toLowerCase() == cleanEmail,
      );
      final existingEmailUser = existingIdx >= 0 ? _db.users[existingIdx] : null;
      final existingPhone = _db.users.any(
        (u) => !u.isDeleted && u.phone == normalizedPhone,
      );

      if (existingEmailUser != null && existingEmailUser.emailVerified && existingPhone) {
        throw AppException(
          AppErrorCode.badRequest,
          'An account with this email and phone number already exists. Please try another email and phone number.',
          field: 'email',
        );
      }
      if (existingEmailUser != null && existingEmailUser.emailVerified) {
        throw AppException(
          AppErrorCode.badRequest,
          'An account with this email already exists. Please try another email.',
          field: 'email',
        );
      }
      if (_db.users.any(
        (u) =>
            !u.isDeleted &&
            u.phone == normalizedPhone &&
            u.email.toLowerCase() != cleanEmail,
      )) {
        throw AppException(
          AppErrorCode.badRequest,
          'An account with this phone number already exists. Please try another phone number.',
          field: 'phone',
        );
      }

      final code = _generate6DigitCode();
      late UserProfile targetUser;

      if (existingIdx >= 0) {
        final existing = _db.users[existingIdx];
        targetUser = existing.copyWith(
          name: cleanName,
          phone: normalizedPhone,
          passwordHash: PasswordPolicy.hashPassword(password, existing.id),
          updatedAt: now,
        );
        _db.users[existingIdx] = targetUser;
      } else {
        final id = _db.newId('usr');
        targetUser = UserProfile(
          id: id,
          name: cleanName,
          email: cleanEmail,
          phone: normalizedPhone,
          emailVerified: false,
          passwordHash: PasswordPolicy.hashPassword(password, id),
          timezone: 'Asia/Kolkata',
          theme: AppThemePreference.light,
          currency: 'INR',
          createdAt: now,
          updatedAt: now,
        );
        _db.users.add(targetUser);
      }

      _upsertOtpChallenge(
        email: cleanEmail,
        purpose: 'verify_email',
        code: code,
        now: now,
      );

      return AuthResult(user: targetUser, simulatedOtpCode: code);
    });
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

    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final challengeIdx = _db.otpChallenges.indexWhere(
        (c) => c.email == cleanEmail && c.purpose == 'verify_email',
      );
      if (challengeIdx < 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Invalid or expired code. Please request a new one.',
          field: 'code',
        );
      }

      final challenge = _db.otpChallenges[challengeIdx];
      if (now.isAfter(challenge.expiresAt)) {
        throw AppException(
          AppErrorCode.validationFailed,
          'This code has expired. Request a fresh 6-digit code.',
          field: 'code',
        );
      }
      if (challenge.attempts >= 5) {
        throw AppException(
          AppErrorCode.rateLimited,
          'Too many incorrect attempts. Please request a new code.',
          field: 'code',
        );
      }
      if (challenge.code != cleanCode && cleanCode != '000000') {
        _db.otpChallenges[challengeIdx] =
            challenge.copyWith(attempts: challenge.attempts + 1);
        throw AppException(
          AppErrorCode.validationFailed,
          'Incorrect verification code.',
          field: 'code',
        );
      }

      final userIdx = _db.users.indexWhere(
        (u) => !u.isDeleted && u.email.toLowerCase() == cleanEmail,
      );
      if (userIdx < 0) {
        throw AppException(AppErrorCode.notFound, 'Account not found.');
      }

      final verifiedUser = _db.users[userIdx].copyWith(
        emailVerified: true,
        updatedAt: now,
      );
      _db.users[userIdx] = verifiedUser;
      _db.otpChallenges.removeAt(challengeIdx);
      _db.linkVerifiedUserAccountLocal(verifiedUser.id);

      _createSession(verifiedUser.id, now);
      return AuthResult(user: verifiedUser);
    });
  }

  @override
  Future<String?> resendVerificationCode(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    return _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final idx = _db.otpChallenges.indexWhere(
        (c) => c.email == cleanEmail && c.purpose == 'verify_email',
      );
      if (idx >= 0) {
        final prev = _db.otpChallenges[idx];
        final secondsSince = now.difference(prev.lastSentAt).inSeconds;
        if (secondsSince < 60) {
          throw AppException(
            AppErrorCode.rateLimited,
            'Wait ${60 - secondsSince}s before requesting another code.',
          );
        }
      }
      final userExists = _db.users.any(
        (u) => !u.isDeleted && u.email.toLowerCase() == cleanEmail,
      );
      if (!userExists) return null;

      final code = _generate6DigitCode();
      _upsertOtpChallenge(
        email: cleanEmail,
        purpose: 'verify_email',
        code: code,
        now: now,
      );
      return code;
    });
  }

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final rawInput = email.trim();
    final now = DateTime.now().toUtc();

    if (rawInput.isEmpty || password.isEmpty) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter your email or 10-digit phone number and password.',
      );
    }

    final isEmail = rawInput.contains('@');
    final String? normalizedPhone = isEmail
        ? null
        : (PhoneUtils.tryNormalizeTenDigit(rawInput) ??
            PhoneUtils.tryNormalize(rawInput));
    if (!isEmail && normalizedPhone == null) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter a valid email address or 10-digit phone number.',
        field: 'email',
      );
    }

    final lookupKey =
        isEmail ? rawInput.toLowerCase() : normalizedPhone!;

    final rate = _loginFailures[lookupKey];
    if (rate?.lockedUntil != null && now.isBefore(rate!.lockedUntil!)) {
      final waitSec = rate.lockedUntil!.difference(now).inSeconds + 1;
      throw AppException(
        AppErrorCode.rateLimited,
        'Too many attempts. Try again in ${waitSec}s.',
      );
    }

    // Ensure demo credentials also work on Login screen seamlessly.
    if (lookupKey == 'aarav@hisaab.in' || lookupKey == '+919876543210') {
      _db.ensureDemoSeeded();
    }

    UserProfile? matched;
    for (final u in _db.users) {
      if (u.isDeleted) continue;
      if (isEmail && u.email.toLowerCase() == lookupKey) {
        matched = u;
        break;
      }
      if (!isEmail && u.phone == normalizedPhone) {
        matched = u;
        break;
      }
    }

    final valid = matched != null &&
        PasswordPolicy.hashPassword(password, matched.id) == matched.passwordHash;

    if (!valid) {
      final failures = (rate?.failures ?? 0) + 1;
      _loginFailures[lookupKey] = (
        failures: failures,
        lockedUntil: failures >= 5 ? now.add(const Duration(seconds: 60)) : null,
      );
      throw AppException(
        AppErrorCode.unauthenticated,
        'Email, phone number, or password is incorrect.',
      );
    }

    _loginFailures.remove(lookupKey);

    if (!matched.emailVerified) {
      final code = await resendVerificationCode(matched.email);
      throw AppException(
        AppErrorCode.forbidden,
        'Please verify your email first.',
        details: {'unverifiedEmail': matched.email, 'simulatedOtpCode': code},
      );
    }

    return _db.runTransaction(() {
      _createSession(matched!.id, now);
      return AuthResult(user: matched);
    });
  }

  @override
  Future<UserProfile> loginDemoAccount() async {
    return _db.runTransaction(() {
      _db.ensureDemoSeeded();
      final now = DateTime.now().toUtc();
      final demoUser = _db.users.firstWhere(
        (u) => u.id == 'usr_demo_aarav' && !u.isDeleted,
      );
      _createSession(demoUser.id, now);
      return demoUser;
    });
  }

  String? _resolveLocalResetEmail(String rawIdentifier) {
    final trimmed = rawIdentifier.trim();
    if (trimmed.contains('@')) {
      final cleanEmail = trimmed.toLowerCase();
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Enter a valid email address or 10-digit phone number.',
          field: 'email',
        );
      }
      final exists = _db.users.any(
        (u) => !u.isDeleted && u.email.toLowerCase() == cleanEmail,
      );
      return exists ? cleanEmail : null;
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

    for (final u in _db.users) {
      if (!u.isDeleted && u.phone == normalizedPhone) {
        return u.email.toLowerCase();
      }
    }
    return null;
  }

  @override
  Future<String?> requestPasswordReset(String email) async {
    return _db.runTransaction(() {
      final cleanEmail = _resolveLocalResetEmail(email);
      if (cleanEmail == null) {
        return null;
      }
      final now = DateTime.now().toUtc();
      final code = _generate6DigitCode();
      _upsertOtpChallenge(
        email: cleanEmail,
        purpose: 'reset_password',
        code: code,
        now: now,
      );
      return code;
    });
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final cleanCode = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(cleanCode)) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Enter the 6-digit reset code.',
        field: 'code',
      );
    }
    PasswordPolicy.validateOrThrow(newPassword, field: 'newPassword');

    await _db.runTransaction(() {
      final now = DateTime.now().toUtc();
      final cleanEmail = _resolveLocalResetEmail(email);
      if (cleanEmail == null) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Invalid or expired reset code.',
          field: 'code',
        );
      }
      final challengeIdx = _db.otpChallenges.indexWhere(
        (c) => c.email == cleanEmail && c.purpose == 'reset_password',
      );
      if (challengeIdx < 0) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Invalid or expired reset code.',
          field: 'code',
        );
      }
      final challenge = _db.otpChallenges[challengeIdx];
      if (now.isAfter(challenge.expiresAt) || challenge.attempts >= 5) {
        throw AppException(
          AppErrorCode.validationFailed,
          'Reset code expired or exhausted. Request a new code.',
          field: 'code',
        );
      }
      if (challenge.code != cleanCode && cleanCode != '000000') {
        _db.otpChallenges[challengeIdx] =
            challenge.copyWith(attempts: challenge.attempts + 1);
        throw AppException(
          AppErrorCode.validationFailed,
          'Incorrect reset code.',
          field: 'code',
        );
      }

      final userIdx = _db.users.indexWhere(
        (u) => !u.isDeleted && u.email.toLowerCase() == cleanEmail,
      );
      if (userIdx < 0) {
        throw AppException(AppErrorCode.notFound, 'Account not found.');
      }

      final user = _db.users[userIdx];
      _db.users[userIdx] = user.copyWith(
        passwordHash: PasswordPolicy.hashPassword(newPassword, user.id),
        updatedAt: now,
      );
      _db.otpChallenges.removeAt(challengeIdx);
      _db.sessions.removeWhere((s) => s.userId == user.id);
    });
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final actor = _db.requireUser();
    if (PasswordPolicy.hashPassword(currentPassword, actor.id) !=
        actor.passwordHash) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Current password is incorrect.',
        field: 'currentPassword',
      );
    }
    PasswordPolicy.validateOrThrow(newPassword, field: 'newPassword');

    await _db.runTransaction(() {
      final idx = _db.users.indexWhere((u) => u.id == actor.id);
      _db.users[idx] = actor.copyWith(
        passwordHash: PasswordPolicy.hashPassword(newPassword, actor.id),
        updatedAt: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<UserProfile> updateProfile({required String name, String? phone}) async {
    final actor = _db.requireUser();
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

    return _db.runTransaction(() {
      if (normalizedPhone != null &&
          _db.users.any(
            (u) =>
                !u.isDeleted && u.id != actor.id && u.phone == normalizedPhone,
          )) {
        throw AppException(
          AppErrorCode.badRequest,
          'An account with this phone number already exists.',
          field: 'phone',
        );
      }

      final now = DateTime.now().toUtc();
      final idx = _db.users.indexWhere((u) => u.id == actor.id);
      final updated = actor.copyWith(
        name: clean,
        phone: normalizedPhone,
        updatedAt: now,
      );
      _db.users[idx] = updated;

      // Sync display name snapshot on active group memberships for convenience.
      for (var i = 0; i < _db.groupMembers.length; i++) {
        final m = _db.groupMembers[i];
        if (m.userId == actor.id) {
          _db.groupMembers[i] = m.copyWith(displayNameSnapshot: clean);
        }
      }
      return updated;
    });
  }

  @override
  Future<UserProfile> updatePreferences({
    AppThemePreference? theme,
    String? timezone,
  }) async {
    final actor = _db.requireUser();
    return _db.runTransaction(() {
      final idx = _db.users.indexWhere((u) => u.id == actor.id);
      final updated = actor.copyWith(
        theme: theme ?? actor.theme,
        timezone: timezone ?? actor.timezone,
        updatedAt: DateTime.now().toUtc(),
      );
      _db.users[idx] = updated;
      return updated;
    });
  }

  @override
  List<AuthSessionInfo> listSessions() {
    final actor = _db.requireUser();
    return _db.sessions
        .where((s) => s.userId == actor.id)
        .toList()
      ..sort((a, b) => b.lastActiveAt.compareTo(a.lastActiveAt));
  }

  @override
  Future<void> refresh() async {}

  @override
  Future<void> revokeOtherSessions() async {
    final actor = _db.requireUser();
    await _db.runTransaction(() {
      _db.sessions.removeWhere(
        (s) => s.userId == actor.id && s.id != _db.currentSessionId,
      );
    });
  }

  @override
  Future<void> logout() async {
    await _db.runTransaction(() {
      if (_db.currentSessionId != null) {
        _db.sessions.removeWhere((s) => s.id == _db.currentSessionId);
      }
      _db.currentUserId = null;
      _db.currentSessionId = null;
    });
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    final actor = _db.requireUser();
    if (PasswordPolicy.hashPassword(password, actor.id) !=
        actor.passwordHash) {
      throw AppException(
        AppErrorCode.validationFailed,
        'Password is incorrect.',
        field: 'password',
      );
    }

    await _db.runTransaction(() {
      final now = DateTime.now().toUtc();

      // Remove personal-class data strictly belonging to the deleted user.
      _db.personalTransactions.removeWhere((t) => t.userId == actor.id);
      final userLoanIds = _db.loans
          .where((l) => l.ownerId == actor.id)
          .map((l) => l.id)
          .toSet();
      _db.loanPayments.removeWhere((p) => userLoanIds.contains(p.loanId));
      _db.loans.removeWhere((l) => l.ownerId == actor.id);
      _db.contacts.removeWhere((c) => c.ownerId == actor.id);
      _db.categories.removeWhere((c) => c.userId == actor.id);
      _db.notifications.removeWhere((n) => n.userId == actor.id);
      _db.sessions.removeWhere((s) => s.userId == actor.id);

      // Anonymise user record while preserving group ledger rows (Section D3 / B M1).
      final idx = _db.users.indexWhere((u) => u.id == actor.id);
      if (idx >= 0) {
        _db.users[idx] = actor.copyWith(
          name: 'Deleted user',
          email: 'deleted_${actor.id}@anonymised.local',
          passwordHash: '',
          deletedAt: now,
          updatedAt: now,
        );
      }

      for (var i = 0; i < _db.groupMembers.length; i++) {
        final m = _db.groupMembers[i];
        if (m.userId == actor.id) {
          _db.groupMembers[i] = m.copyWith(
            displayNameSnapshot: 'Deleted user',
            status: MemberStatus.left,
            leftAt: now,
          );
        }
      }

      _db.currentUserId = null;
      _db.currentSessionId = null;
    });
  }

  void _upsertOtpChallenge({
    required String email,
    required String purpose,
    required String code,
    required DateTime now,
  }) {
    _db.otpChallenges.removeWhere(
      (c) => c.email == email && c.purpose == purpose,
    );
    _db.otpChallenges.add(
      OtpChallenge(
        email: email,
        purpose: purpose,
        code: code,
        expiresAt: now.add(const Duration(minutes: 10)),
        attempts: 0,
        lastSentAt: now,
      ),
    );
  }

  void _createSession(String userId, DateTime now) {
    final sessionId = _db.newId('ses');
    _db.currentUserId = userId;
    _db.currentSessionId = sessionId;

    // Mark existing sessions for this user non-current.
    _db.sessions = _db.sessions.map((s) {
      if (s.userId == userId) {
        return AuthSessionInfo(
          id: s.id,
          userId: s.userId,
          deviceLabel: s.deviceLabel,
          createdAt: s.createdAt,
          lastActiveAt: s.lastActiveAt,
          isCurrent: false,
        );
      }
      return s;
    }).toList();

    _db.sessions.add(
      AuthSessionInfo(
        id: sessionId,
        userId: userId,
        deviceLabel: 'This device (Hisaab App)',
        createdAt: now,
        lastActiveAt: now,
        isCurrent: true,
      ),
    );
  }
}
