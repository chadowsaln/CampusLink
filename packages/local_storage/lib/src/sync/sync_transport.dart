import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/src/database/app_database.dart';
import 'package:campuslink_local_storage/src/sync/sync_models.dart';

/// Network boundary used by [OutboxSyncEngine].
///
/// Track 04 wires the production implementation to Supabase:
/// * `pushOperation` upserts the entity and calls
///   `sync_idempotency_keys` with [OutboxOperation.idempotencyKey] so retries are
///   safe even if the server applied the mutation but the response was lost.
/// * `pullChanges` calls `rpc('pull_academic_changes', params: {'p_since': ...})`
///   and parses the result with [SyncPullResponse.fromJson].
///
/// Keeping this as an interface lets the engine be tested without a network and
/// lets Tracks 05/06 plug in their own entity types.
abstract interface class SyncTransport {
  Future<Result<Map<String, dynamic>>> pushOperation(OutboxOperation operation);

  Future<Result<SyncPullResponse>> pullChanges({DateTime? since});
}

/// Safe default used before Supabase is configured: reports offline/no-op.
class UnavailableSyncTransport implements SyncTransport {
  const UnavailableSyncTransport();

  @override
  Future<Result<Map<String, dynamic>>> pushOperation(
    OutboxOperation operation,
  ) async {
    return const Err<Map<String, dynamic>>(
      NetworkFailure('Sync service is not configured yet.', isOffline: true),
    );
  }

  @override
  Future<Result<SyncPullResponse>> pullChanges({DateTime? since}) async {
    return const Err<SyncPullResponse>(
      NetworkFailure('Sync service is not configured yet.', isOffline: true),
    );
  }
}
