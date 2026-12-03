import 'dart:io' show SocketException;

import 'package:campuslink_core/campuslink_core.dart';
import 'package:supabase/supabase.dart';

/// Thin, error-normalising wrapper around the Supabase/PostgREST calls the
/// academic module needs.
///
/// The UI never sees this class: it only fills the Drift cache, which remains
/// the single source of truth for every screen.
class SupabaseAcademicRemoteDataSource {
  const SupabaseAcademicRemoteDataSource(this._client);

  final SupabaseClient _client;

  /// Fetches the institution catalogue (universities, institutes, schools).
  Future<Result<List<Map<String, dynamic>>>> fetchUniversities() {
    return Result.guard(
      () async {
        final rows = await _client
            .from('universities')
            .select()
            .eq('is_active', true)
            .order('name');
        return rows
            .map((row) => Map<String, dynamic>.from(row))
            .toList(growable: false);
      },
      onError: mapSupabaseError,
    );
  }

  Future<Result<List<Map<String, dynamic>>>> fetchFaculties(String universityId) {
    return Result.guard(
      () async {
        final rows = await _client
            .from('faculties')
            .select()
            .eq('university_id', universityId)
            .order('name');
        return rows
            .map((row) => Map<String, dynamic>.from(row))
            .toList(growable: false);
      },
      onError: mapSupabaseError,
    );
  }

  Future<Result<List<Map<String, dynamic>>>> fetchCourses(String universityId) {
    return Result.guard(
      () async {
        final rows = await _client
            .from('courses')
            .select()
            .eq('university_id', universityId)
            .eq('is_deleted', false)
            .order('code');
        return rows
            .map((row) => Map<String, dynamic>.from(row))
            .toList(growable: false);
      },
      onError: mapSupabaseError,
    );
  }

  /// Reads the signed-in student's profile row.
  Future<Result<Map<String, dynamic>?>> fetchProfile(String userId) {
    return Result.guard(
      () async {
        final row = await _client
            .from('profiles')
            .select()
            .eq('id', userId)
            .maybeSingle();
        return row == null ? null : Map<String, dynamic>.from(row);
      },
      onError: mapSupabaseError,
    );
  }
}

/// Converts Supabase/network exceptions into the canonical CampusLink failures.
AppFailure mapSupabaseError(Object error, StackTrace stackTrace) {
  if (error is AppFailure) {
    return error;
  }
  if (error is SocketException) {
    return NetworkFailure(
      'No internet connection.',
      isOffline: true,
      cause: error,
      stackTrace: stackTrace,
    );
  }
  if (error is AuthException) {
    return AuthFailure(
      error.message,
      statusCode: error.statusCode == null
          ? null
          : int.tryParse(error.statusCode!),
      cause: error,
      stackTrace: stackTrace,
    );
  }
  if (error is PostgrestException) {
    final code = error.code;
    if (code == '23505') {
      return ValidationFailure(
        'This record already exists.',
        code: 'duplicate',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (code == '42501' || error.message.contains('row-level security')) {
      return AuthFailure(
        'You do not have permission to do that.',
        statusCode: 403,
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return StorageFailure(
      error.message,
      code: code ?? 'postgrest_error',
      cause: error,
      stackTrace: stackTrace,
    );
  }
  if (error is FormatException) {
    return ValidationFailure(
      'The server returned an unexpected response.',
      cause: error,
      stackTrace: stackTrace,
    );
  }
  return StorageFailure(
    'Unexpected server error.',
    cause: error,
    stackTrace: stackTrace,
  );
}
