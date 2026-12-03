import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

/// Thin wrapper around Supabase auth + profile table.
class AuthService {
  AuthService(this._client);

  final SupabaseClient _client;

  SupabaseClient get client => _client;

  Session? get currentSession => _client.auth.currentSession;

  Stream<dynamic> get authStateChanges => _client.auth.onAuthStateChange;

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(email: email, password: password);
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    Map<String, dynamic>? metadata,
  }) {
    return _client.auth.signUp(
      email: email,
      password: password,
      data: metadata,
    );
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<void> resetPassword(String email) {
    return _client.auth.resetPasswordForEmail(email);
  }

  Future<Map<String, dynamic>?> fetchProfile(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
      return row;
    } catch (_) {
      return null;
    }
  }

  Future<void> upsertProfile({
    required String userId,
    required String email,
    String? fullName,
    String? universityId,
    String? facultyId,
    int? academicYear,
    String preferredLocale = 'ar',
    bool isUniversityVerified = false,
    String verificationMethod = 'none',
    String planTier = 'free',
  }) async {
    await _client.from('profiles').upsert(<String, dynamic>{
      'id': userId,
      'email': email,
      'full_name': fullName,
      'university_id': universityId,
      'faculty_id': facultyId,
      'academic_year': academicYear,
      'preferred_locale': preferredLocale,
      'is_university_verified': isUniversityVerified,
      'verification_method': verificationMethod,
      'plan_tier': planTier,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}
