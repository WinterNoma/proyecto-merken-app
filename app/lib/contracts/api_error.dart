import 'package:flutter/foundation.dart';

abstract final class ApiErrorCodes {
  static const String invalidValue = 'invalid_value';
  static const String notFound = 'not_found';
  static const String idempotencyConflict = 'idempotency_conflict';
  static const String actionExpired = 'action_expired';
  static const String invalidSchema = 'invalid_schema';
  static const String unsupportedActionVersion = 'unsupported_action_version';
  static const String storageError = 'storage_error';
  static const String closed = 'closed';
  static const String busy = 'busy';
  static const String cancelled = 'cancelled';
  static const String deadlineExceeded = 'deadline_exceeded';
  static const String pendingPulse = 'pending_pulse';
  static const String pendingAction = 'pending_action';
  static const String unresolvedRoot = 'unresolved_root';
}

abstract final class ApiFields {
  static const String bpm = 'value.bpm';
  static const String measuredAtMs = 'measured_at_ms';
  static const String note = 'note';
  static const String replaces = 'replaces';
  static const String key = 'key';
}

@immutable
final class ApiError implements Exception {
  const ApiError({required this.code, this.field, required this.message});

  final String code;
  final String? field;
  final String message;

  bool get blockedByPendingAction =>
      code == ApiErrorCodes.pendingPulse || code == ApiErrorCodes.pendingAction;

  bool get isDefinitiveRejection => switch (code) {
    ApiErrorCodes.actionExpired ||
    ApiErrorCodes.idempotencyConflict ||
    ApiErrorCodes.invalidValue ||
    ApiErrorCodes.notFound ||
    ApiErrorCodes.unresolvedRoot => true,
    _ => false,
  };

  @override
  String toString() =>
      'ApiError($code${field != null ? ', $field' : ''}): $message';
}
