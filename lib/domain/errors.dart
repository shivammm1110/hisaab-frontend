/// Typed domain & API-contract error codes matching Section E6 of the blueprint.
enum AppErrorCode {
  badRequest(400, 'BAD_REQUEST'),
  unauthenticated(401, 'UNAUTHENTICATED'),
  forbidden(403, 'FORBIDDEN'),
  notFound(404, 'NOT_FOUND'),
  versionConflict(409, 'VERSION_CONFLICT'),
  memberHasBalance(409, 'MEMBER_HAS_BALANCE'),
  groupArchived(409, 'GROUP_ARCHIVED'),
  groupDeleted(410, 'GROUP_DELETED'),
  inviteUnusable(409, 'INVITE_UNUSABLE'),
  validationFailed(422, 'VALIDATION_FAILED'),
  splitMismatch(422, 'SPLIT_MISMATCH'),
  overpayment(422, 'OVERPAYMENT'),
  conflict(409, 'CONFLICT'),
  rateLimited(429, 'RATE_LIMITED'),
  internal(500, 'INTERNAL');

  const AppErrorCode(this.httpStatus, this.wireCode);
  final int httpStatus;
  final String wireCode;
}

class AppException implements Exception {
  AppException(
    this.code,
    this.message, {
    this.field,
    this.details,
  });

  final AppErrorCode code;
  final String message;
  final String? field;
  final Map<String, Object?>? details;

  @override
  String toString() => 'AppException(${code.wireCode}: $message)';
}
