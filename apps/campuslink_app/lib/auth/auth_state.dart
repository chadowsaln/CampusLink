import 'package:supabase_flutter/supabase_flutter.dart';

/// Immutable snapshot of the signed-in session and cached profile.
class AuthState {
  const AuthState({
    this.session,
    this.profile,
    this.loading = false,
    this.error,
  });

  final Session? session;
  final Map<String, dynamic>? profile;

  final bool loading;
  final String? error;

  User? get user => session?.user;

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    Session? session,
    bool clearSession = false,
    Map<String, dynamic>? profile,
    bool clearProfile = false,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      session: clearSession ? null : (session ?? this.session),
      profile: clearProfile ? null : (profile ?? this.profile),
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
