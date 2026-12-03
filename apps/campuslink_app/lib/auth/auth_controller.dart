import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'auth_service.dart';
import 'auth_state.dart';

final Provider<AuthService?> authServiceProvider = Provider<AuthService?>((ref) {
  try {
    final client = Supabase.instance.client;
    return AuthService(client);
  } catch (_) {
    return null;
  }
});

final StateNotifierProvider<AuthController, AuthState> authControllerProvider =
    StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(ref.read(authServiceProvider));
});

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._service) : super(const AuthState()) {
    _bootstrap();
  }

  final AuthService? _service;

  static const String _profileCacheKey = 'campuslink_profile_cache';

  Future<void> _bootstrap() async {
    final service = _service;
    if (service == null) {
      return;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      final session = service.currentSession;
      if (session != null) {
        final profile = await _loadProfile(session.user.id);
        state = AuthState(session: session, profile: profile, loading: false);
      } else {
        state = const AuthState(loading: false);
      }
      service.authStateChanges.listen((event) async {
        final session = (event as dynamic).session as Session?;
        if (session == null) {
          state = const AuthState();
          return;
        }
        final profile = await _loadProfile(session.user.id);
        state = AuthState(session: session, profile: profile);
      });
    } catch (error) {
      state = state.copyWith(loading: false, error: error.toString());
    }
  }

  Future<Map<String, dynamic>?> _loadProfile(String userId) async {
    final service = _service;
    if (service == null) {
      return _cachedProfile();
    }
    final profile = await service.fetchProfile(userId);
    if (profile != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profileCacheKey, jsonEncode(profile));
      return profile;
    }
    return _cachedProfile();
  }

  Future<Map<String, dynamic>?> _cachedProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_profileCacheKey);
    if (raw == null) {
      return null;
    }
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    final service = _service;
    if (service == null) {
      state = state.copyWith(error: 'Auth service unavailable.');
      return;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      final response = await service.signInWithPassword(
        email: email,
        password: password,
      );
      final session = response.session ?? service.currentSession;
      final profile = session == null
          ? null
          : await _loadProfile(session.user.id);
      state = AuthState(session: session, profile: profile, loading: false);
    } catch (error) {
      state = state.copyWith(loading: false, error: error.toString());
    }
  }

  Future<void> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    final service = _service;
    if (service == null) {
      state = state.copyWith(error: 'Auth service unavailable.');
      return;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      final response = await service.signUp(
        email: email,
        password: password,
        metadata: <String, dynamic>{'full_name': fullName},
      );
      final session = response.session;
      if (session != null) {
        await service.upsertProfile(
          userId: session.user.id,
          email: email,
          fullName: fullName,
        );
        final profile = await _loadProfile(session.user.id);
        state = AuthState(session: session, profile: profile, loading: false);
      } else {
        state = const AuthState(loading: false);
      }
    } catch (error) {
      state = state.copyWith(loading: false, error: error.toString());
    }
  }

  Future<void> signOut() async {
    final service = _service;
    if (service != null) {
      await service.signOut();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_profileCacheKey);
    state = const AuthState();
  }

  Future<void> resetPassword(String email) async {
    final service = _service;
    if (service == null) {
      return;
    }
    await service.resetPassword(email);
  }

  Future<void> saveOnboarding({
    required String universityId,
    String? facultyId,
    int? academicYear,
    required String preferredLocale,
    required bool isUniversityVerified,
    required String verificationMethod,
  }) async {
    final service = _service;
    final user = state.user;
    if (service == null || user == null) {
      return;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      await service.upsertProfile(
        userId: user.id,
        email: user.email ?? '',
        fullName: user.userMetadata?['full_name']?.toString(),
        universityId: universityId,
        facultyId: facultyId,
        academicYear: academicYear,
        preferredLocale: preferredLocale,
        isUniversityVerified: isUniversityVerified,
        verificationMethod: verificationMethod,
      );
      final profile = await _loadProfile(user.id);
      state = state.copyWith(profile: profile, loading: false);
    } catch (error) {
      state = state.copyWith(loading: false, error: error.toString());
    }
  }

  Future<void> refreshProfile() async {
    final user = state.user;
    if (user == null) {
      return;
    }
    final profile = await _loadProfile(user.id);
    state = state.copyWith(profile: profile);
  }
}
