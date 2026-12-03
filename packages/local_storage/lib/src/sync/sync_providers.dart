import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/src/sync/outbox_sync_engine.dart';
import 'package:campuslink_local_storage/src/sync/sync_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The app shell (Track 04) overrides this provider with a configured engine:
///
/// ```dart
/// ProviderScope(overrides: [
///   syncEngineProvider.overrideWithValue(engine),
/// ]);
/// ```
final Provider<OutboxSyncEngine> syncEngineProvider =
    Provider<OutboxSyncEngine>((ref) {
      throw UnimplementedError(
        'Override syncEngineProvider with a configured OutboxSyncEngine '
        'before reading syncStateProvider.',
      );
    });

/// Live sync state (`Synced`, `Syncing`, `Offline`, `Error` + pending count).
final StreamProvider<SyncState> syncStateProvider = StreamProvider<SyncState>((
  ref,
) {
  return ref.watch(syncEngineProvider).states;
}, name: 'syncStateProvider');

/// Convenience status for `SyncStatusBadge`.
final Provider<SyncStatus> syncStatusProvider = Provider<SyncStatus>((ref) {
  return ref.watch(syncStateProvider).valueOrNull?.status ?? SyncStatus.synced;
});

/// Number of mutations waiting in the Outbox.
final Provider<int> pendingSyncCountProvider = Provider<int>((ref) {
  return ref.watch(syncStateProvider).valueOrNull?.pendingOperations ?? 0;
});
