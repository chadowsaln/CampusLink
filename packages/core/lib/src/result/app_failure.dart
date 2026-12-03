import 'package:meta/meta.dart';

/// The canonical, user-safe failure hierarchy used across CampusLink.
///
/// Every layer converts infrastructure errors (HTTP, SQLite, platform
/// exceptions) into one of these sealed failures before exposing them to the
/// presentation layer. Tracks 04/05/06 should pattern-match on the subclasses
/// instead of inspecting raw exception strings.
@immutable
sealed class AppFailure {
  const AppFailure(
    this.message, {
    this.code,
    this.cause,
    this.stackTrace,
    this.statusCode,
  });

  /// Human readable, user-safe message. Never contains secrets or stack traces.
  final String message;

  /// Stable machine-readable code, e.g. `unauthorized`, `quota_exceeded`.
  final String? code;

  /// Original error, kept for logging only.
  final Object? cause;

  /// Original stack trace, kept for logging only.
  final StackTrace? stackTrace;

  /// HTTP status code when the failure originated from an API response.
  final int? statusCode;

  String get userMessage => message;

  @override
  String toString() {
    final buffer = StringBuffer(runtimeType.toString());
    if (code != null) {
      buffer.write('($code)');
    }
    buffer.write(': $message');
    if (statusCode != null) {
      buffer.write(' [HTTP $statusCode]');
    }
    return buffer.toString();
  }
}

/// The device is offline, the request timed out, or the server returned 5xx.
final class NetworkFailure extends AppFailure {
  const NetworkFailure(
    super.message, {
    super.code = 'network_error',
    super.cause,
    super.stackTrace,
    super.statusCode,
    this.isOffline = false,
    this.retryAfter,
  });

  /// True when connectivity_plus reported no network interface at all.
  final bool isOffline;

  /// Server suggested retry delay (e.g. `Retry-After` header).
  final Duration? retryAfter;

  bool get isRetryable => !isOffline;
}

/// Authentication or authorization failed (HTTP 401 / 403).
final class AuthFailure extends AppFailure {
  const AuthFailure(
    super.message, {
    super.code = 'unauthorized',
    super.cause,
    super.stackTrace,
    super.statusCode,
  });

  /// True when the access token is missing or expired and a refresh is needed.
  bool get requiresReauthentication => statusCode == 401;
}

/// The student exhausted a plan quota (HTTP 429 and `consume_ai_quota` errors).
final class QuotaExceededFailure extends AppFailure {
  const QuotaExceededFailure(
    super.message, {
    super.code = 'quota_exceeded',
    super.cause,
    super.stackTrace,
    super.statusCode = 429,
    this.retryAfter,
    this.limit,
    this.used,
    this.planTier,
  });

  final Duration? retryAfter;
  final int? limit;
  final int? used;
  final String? planTier;
}

/// Request validation failed (HTTP 400 / 404 / 409 / 422).
final class ValidationFailure extends AppFailure {
  const ValidationFailure(
    super.message, {
    super.code = 'validation_error',
    super.cause,
    super.stackTrace,
    super.statusCode,
    this.fieldErrors = const <String, String>{},
  });

  /// Field name -> first validation message, useful for form errors.
  final Map<String, String> fieldErrors;
}

/// Local Drift/SQLite or file-system operation failed.
final class StorageFailure extends AppFailure {
  const StorageFailure(
    super.message, {
    super.code = 'storage_error',
    super.cause,
    super.stackTrace,
    super.statusCode,
  });
}
