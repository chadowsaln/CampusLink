import 'package:campuslink_academic/campuslink_academic.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'auth/auth_controller.dart' as auth;
import 'core/providers.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart' hide syncEngineProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'notifications/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final env = AppEnv.tryFromEnvironment();
  if (env.isOk) {
    final value = env.valueOrNull!;
    await Supabase.initialize(
      url: value.supabaseUrl,
      anonKey: value.supabaseAnonKey,
    );
  }

  await NotificationService.initialize();

  final database = AppDatabase.defaults();

  SyncTransport transport = const UnavailableSyncTransport();
  try {
    final client = Supabase.instance.client;
    transport = SupabaseSyncTransport(client);
  } catch (_) {
    // Supabase not configured; app runs in offline-only mode.
  }

  final engine = OutboxSyncEngine(
    database: database,
    transport: transport,
    adapters: buildAcademicSyncAdapters(database),
  );

  SupabaseAcademicRemoteDataSource? remote;
  try {
    remote = SupabaseAcademicRemoteDataSource(Supabase.instance.client);
  } catch (_) {
    remote = null;
  }

  final repository = DriftAcademicRepository(
    database: database,
    syncEngine: engine,
    remote: remote,
  );

  runApp(
    ProviderScope(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
        syncEngineProvider.overrideWithValue(engine),
        academicRepositoryProvider.overrideWithValue(repository),
        academicStudentProvider.overrideWith((ref) {
          final authState = ref.watch(auth.authControllerProvider);
          final user = authState.user;
          if (user == null) {
            return null;
          }
          final profile =
              authState.profile ?? const <String, dynamic>{};
          return AcademicStudent(
            id: user.id,
            email: user.email ?? '',
            fullName: profile['full_name']?.toString() ??
                user.userMetadata?['full_name']?.toString() ??
                '',
            universityId: profile['university_id']?.toString(),
            facultyId: profile['faculty_id']?.toString(),
            academicYear: (profile['academic_year'] as num?)?.toInt(),
            preferredLocale:
                profile['preferred_locale']?.toString() ?? 'ar',
            isUniversityVerified:
                profile['is_university_verified'] == true,
            verificationMethod:
                profile['verification_method']?.toString() ?? 'none',
            planTier: profile['plan_tier']?.toString() ?? 'free',
          );
        }),
      ],
      child: const CampusApp(),
    ),
  );
}
