import 'package:campuslink_academic/campuslink_academic.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'providers.dart';

final Provider<SupabaseAcademicRemoteDataSource?> remoteAcademicDataSourceProvider =
    Provider<SupabaseAcademicRemoteDataSource?>((ref) {
  try {
    final client = Supabase.instance.client;
    return SupabaseAcademicRemoteDataSource(client);
  } catch (_) {
    return null;
  }
});

final Provider<AcademicRepository> academicRepositoryProviderOverride =
    Provider<AcademicRepository>((ref) {
  return DriftAcademicRepository(
    database: ref.read(appDatabaseProvider),
    syncEngine: ref.read(syncEngineProvider),
    remote: ref.read(remoteAcademicDataSourceProvider),
  );
});
