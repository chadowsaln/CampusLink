import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/datasources/fast_api_ai_remote_datasource.dart';
import '../../data/datasources/local_ai_cache_datasource.dart';
import '../../data/datasources/supabase_doc_storage_datasource.dart';
import '../../data/repositories/ai_tutor_repository_impl.dart';
import '../../domain/repositories/ai_tutor_repository.dart';

// ── Infrastructure providers ──────────────────────────────────────────────

final _supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

/// The FastAPI client shared across AI tutor features.
/// Track 04 may override this if it configures the client differently.
/// By default it reads FASTAPI_BASE_URL from [AppEnv] and attaches the
/// Supabase JWT automatically.
final fastApiClientProvider = Provider<FastApiClient>((ref) {
  final supabase = Supabase.instance.client;
  final env = AppEnv.fromEnvironment();
  return FastApiClient(
    baseUrl: env.normalizedFastApiBaseUrl,
    accessTokenProvider: () async =>
        supabase.auth.currentSession?.accessToken,
  );
});

final _fastApiAiRemoteProvider = Provider<FastApiAiRemoteDataSource>((ref) {
  return FastApiAiRemoteDataSource(ref.watch(fastApiClientProvider));
});

final _supabaseDocStorageProvider = Provider<SupabaseDocStorageDatasource>((ref) {
  return SupabaseDocStorageDatasource(ref.watch(_supabaseClientProvider));
});

/// The shared app database.
/// Track 04 (the app shell) must override this via ProviderScope with a fully
/// opened [AppDatabase] instance. This provider throws until then.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
    'Override appDatabaseProvider with an opened AppDatabase before '
    'using any AI tutor feature.',
  );
});

final _localAiCacheProvider = Provider<LocalAiCacheDatasource>((ref) {
  return LocalAiCacheDatasource(ref.watch(appDatabaseProvider));
});

// ── Repository ────────────────────────────────────────────────────────────

final aiTutorRepositoryProvider = Provider<AiTutorRepository>((ref) {
  return AiTutorRepositoryImpl(
    remote: ref.watch(_fastApiAiRemoteProvider),
    storage: ref.watch(_supabaseDocStorageProvider),
    local: ref.watch(_localAiCacheProvider),
    connectivityStatus: ref.watch(connectivityStatusProvider).valueOrNull ??
        ConnectivityStatus.online,
  );
});
