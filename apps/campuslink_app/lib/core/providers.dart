import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared Drift database instance, overridden in `main()` before `runApp`.
final Provider<AppDatabase> appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('appDatabaseProvider must be overridden at startup.');
});

/// Sync engine, built once the database and transport are available.
final Provider<OutboxSyncEngine> syncEngineProvider =
    Provider<OutboxSyncEngine>((ref) {
  throw UnimplementedError(
    'syncEngineProvider must be overridden after transport setup.',
  );
});
