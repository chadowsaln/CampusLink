import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/src/database/app_database.dart';
import 'package:campuslink_local_storage/src/sync/field_level_lww_resolver.dart';
import 'package:campuslink_local_storage/src/sync/sync_entity_adapters.dart';
import 'package:campuslink_local_storage/src/sync/sync_models.dart';
import 'package:campuslink_local_storage/src/sync/sync_transport.dart';
import 'package:drift/drift.dart' show Value;
import 'package:uuid/uuid.dart';

/// Offline-first synchronisation coordinator.
///
/// **Push** — reads pending [OutboxOperation]s in FIFO order, sends each one
/// with its stable `idempotencyKey`, deletes it on success and applies
/// exponential backoff on failure. A lost response never duplicates a write:
/// the same key is retried and the server deduplicates it through
/// `sync_idempotency_keys`.
///
/// **Pull** — asks the transport for `pull_academic_changes(p_since)` since the
/// persisted cursor, then applies each row through [FieldLevelLwwResolver]
/// inside a single Drift transaction and advances the cursor.
///
/// The engine never reads/writes the network on its own schedule; the app calls
/// [syncNow] when connectivity returns, after a local mutation, or on a timer.
class OutboxSyncEngine {
  OutboxSyncEngine({
    required AppDatabase database,
    required SyncTransport transport,
    required Map<String, SyncEntityAdapter> adapters,
    FieldLevelLwwResolver resolver = const FieldLevelLwwResolver(),
    DateTime Function()? clock,
    Future<bool> Function()? isOnline,
    Uuid? uuid,
    this.pushBatchSize = 100,
    this.maxRetries = 8,
    this.maxBackoffSeconds = 300,
  }) : _db = database,
       _transport = transport,
       _adapters = adapters,
       _resolver = resolver,
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _isOnline = isOnline,
       _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final SyncTransport _transport;
  final Map<String, SyncEntityAdapter> _adapters;
  final FieldLevelLwwResolver _resolver;
  final DateTime Function() _clock;
  final Future<bool> Function()? _isOnline;
  final Uuid _uuid;

  final int pushBatchSize;
  final int maxRetries;
  final int maxBackoffSeconds;

  final StreamController<SyncState> _stateController =
      StreamController<SyncState>.broadcast();

  SyncState _state = const SyncState.initial();
  Future<SyncRunReport>? _running;

  SyncState get currentState => _state;

  /// Emits the current state first, then every transition. Safe for multiple
  /// listeners (broadcast).
  Stream<SyncState> get states async* {
    yield _state;
    yield* _stateController.stream;
  }

  /// Queues a mutation and (optionally) applies the optimistic local write in
  /// the **same** Drift transaction, guaranteeing that the UI and Outbox never
  /// diverge.
  ///
  /// [payload] should contain the full row for `upsert` or the changed fields
  /// for `update`. [fieldTimestamps] is written to `field_timestamps_json` and
  /// is what makes field-level LWW possible for `schedules`, `assignments` and
  /// `exams`.
  Future<OutboxOperation> enqueueMutation({
    required String entityType,
    required String entityId,
    required SyncOperation operation,
    required Map<String, dynamic> payload,
    Map<String, DateTime>? fieldTimestamps,
    String? idempotencyKey,
    Future<void> Function(AppDatabase db)? localWrite,
  }) async {
    final trimmedKey = idempotencyKey?.trim();
    final key = trimmedKey != null && trimmedKey.isNotEmpty
        ? trimmedKey
        : _uuid.v4();
    final now = _clock().toUtc();

    late OutboxOperation created;
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.outboxOperations,
      )..where((row) => row.idempotencyKey.equals(key))).getSingleOrNull();
      if (existing != null) {
        created = existing;
        return;
      }

      if (localWrite != null) {
        await localWrite(_db);
      }

      final id = _uuid.v4();
      final timestamps = fieldTimestamps == null || fieldTimestamps.isEmpty
          ? null
          : FieldLevelLwwResolver.encodeTimestamps(fieldTimestamps);

      await _db
          .into(_db.outboxOperations)
          .insert(
            OutboxOperationsCompanion.insert(
              id: id,
              idempotencyKey: key,
              entityType: entityType,
              entityId: entityId,
              operation: operation.wireName,
              payloadJson: jsonEncode(payload),
              fieldTimestampsJson: Value(timestamps),
              createdAt: Value(now),
            ),
          );

      created = (await (_db.select(
        _db.outboxOperations,
      )..where((row) => row.id.equals(id))).getSingle());
    });

    await refreshPendingCount();
    return created;
  }

  /// Runs one push+pull cycle. Concurrent callers share the same run.
  Future<SyncRunReport> syncNow({
    bool force = false,
    bool pushOnly = false,
    bool pullOnly = false,
  }) {
    final running = _running;
    if (running != null) {
      return running;
    }
    final future = _runSync(
      force: force,
      pushOnly: pushOnly,
      pullOnly: pullOnly,
    );
    _running = future;
    return future.whenComplete(() {
      if (identical(_running, future)) {
        _running = null;
      }
    });
  }

  /// Reads the pending counter into [currentState] (e.g. after a manual purge).
  Future<void> refreshPendingCount() async {
    final pending = await _db.pendingOutboxCount();
    _emit(_state.copyWith(pendingOperations: pending));
  }

  /// Capped exponential backoff: 2s, 4s, 8s, ... up to [maxBackoffSeconds].
  Duration backoffFor(int retryCount) {
    if (retryCount <= 0) {
      return Duration.zero;
    }
    final seconds = math.min(
      maxBackoffSeconds,
      math.pow(2, retryCount).toInt(),
    );
    return Duration(seconds: seconds);
  }

  /// Whether a pending operation may be pushed at [now].
  bool isRetryDue(OutboxOperation operation, DateTime now) {
    if (operation.retryCount <= 0) {
      return true;
    }
    final lastAttempt = operation.lastAttemptAt;
    if (lastAttempt == null) {
      return true;
    }
    final elapsed = now.toUtc().difference(lastAttempt.toUtc());
    return elapsed >= backoffFor(operation.retryCount);
  }

  Future<SyncRunReport> _runSync({
    required bool force,
    required bool pushOnly,
    required bool pullOnly,
  }) async {
    final startedAt = _clock().toUtc();
    var pushed = 0;
    var failed = 0;
    var pulled = 0;
    var conflicts = 0;
    var offline = false;
    AppFailure? firstFailure;
    DateTime? lastSyncedAt;
    var pending = _state.pendingOperations;

    _emit(_state.copyWith(status: SyncStatus.syncing, clearError: true));

    try {
      if (_isOnline != null && !await _isOnline()) {
        offline = true;
        pending = await _db.pendingOutboxCount();
        final report = SyncRunReport(
          startedAt: startedAt,
          finishedAt: _clock().toUtc(),
          pendingOperations: pending,
          failure: const NetworkFailure('Device is offline.', isOffline: true),
        );
        _emit(
          _state.copyWith(
            status: SyncStatus.offline,
            pendingOperations: pending,
            errorMessage: 'Device is offline.',
          ),
        );
        return report;
      }

      if (!pullOnly) {
        final operations = await _db.pendingOutboxOperations(
          limit: pushBatchSize,
        );
        for (final operation in operations) {
          final now = _clock().toUtc();
          if (!force && !isRetryDue(operation, now)) {
            continue;
          }

          final result = await _transport.pushOperation(operation);
          if (result.isOk) {
            await _db.deleteOutboxOperation(operation.id);
            pushed++;
            continue;
          }

          final failure = result.failureOrNull!;
          failed++;
          firstFailure ??= failure;
          final retryCount = operation.retryCount + 1;
          final isNetwork = failure is NetworkFailure;
          final isAuth = failure is AuthFailure;
          final isPermanent =
              isAuth ||
              failure is ValidationFailure ||
              failure is StorageFailure;
          final retryable =
              isNetwork ||
              failure is QuotaExceededFailure ||
              (!isPermanent && retryCount <= maxRetries);

          await _db.markOutboxAttempt(
            operation.id,
            status: retryable ? 'pending' : 'failed',
            attemptedAt: now,
            lastError: failure.message,
            incrementRetry: true,
          );

          if (isNetwork) {
            offline = true;
            break;
          }
          if (isAuth) {
            break;
          }
        }
      }

      if (!pushOnly && !offline) {
        final cursor = await _db.readAcademicCursor();
        final pullResult = await _transport.pullChanges(since: cursor);
        if (pullResult.isOk) {
          final response = pullResult.valueOrNull!;
          final applied = await _applyPull(response);
          pulled = applied.$1;
          conflicts = applied.$2;
          await _db.writeAcademicCursor(response.serverCursor);
          lastSyncedAt = _clock().toUtc();
        } else {
          final failure = pullResult.failureOrNull!;
          firstFailure ??= failure;
          if (failure is NetworkFailure) {
            offline = true;
          }
        }
      }

      pending = await _db.pendingOutboxCount();
      final status = offline
          ? SyncStatus.offline
          : firstFailure != null
          ? SyncStatus.error
          : pending > 0
          ? SyncStatus.syncing
          : SyncStatus.synced;

      _emit(
        _state.copyWith(
          status: status,
          pendingOperations: pending,
          lastSyncedAt: lastSyncedAt,
          errorMessage: firstFailure?.message,
          clearError: firstFailure == null,
        ),
      );

      return SyncRunReport(
        startedAt: startedAt,
        finishedAt: _clock().toUtc(),
        pushed: pushed,
        failed: failed,
        pulled: pulled,
        conflicts: conflicts,
        failure: firstFailure,
        pendingOperations: pending,
      );
    } catch (error, stackTrace) {
      final failure = StorageFailure(
        'Local sync failed: $error',
        cause: error,
        stackTrace: stackTrace,
      );
      pending = await _db.pendingOutboxCount().catchError(
        (Object _) => pending,
      );
      _emit(
        _state.copyWith(
          status: SyncStatus.error,
          pendingOperations: pending,
          errorMessage: failure.message,
        ),
      );
      return SyncRunReport(
        startedAt: startedAt,
        finishedAt: _clock().toUtc(),
        pushed: pushed,
        failed: failed,
        pulled: pulled,
        conflicts: conflicts,
        failure: failure,
        pendingOperations: pending,
      );
    }
  }

  Future<(int, int)> _applyPull(SyncPullResponse response) async {
    var pulled = 0;
    var conflicts = 0;

    await _db.transaction(() async {
      for (final entry in response.entities.entries) {
        final adapter = _adapters[entry.key];
        if (adapter == null) {
          continue;
        }
        for (final raw in entry.value) {
          final remote = adapter.normalizeRemote(raw);
          final id = remote['id']?.toString();
          if (id == null || id.isEmpty) {
            continue;
          }

          final local = await adapter.readLocal(id);
          final merged = local == null
              ? remote
              : _resolver.resolve(local, remote);
          if (local != null && _differsFromRemote(merged, remote)) {
            conflicts++;
          }
          await adapter.writeLocal(merged);
          pulled++;
        }
      }
    });

    return (pulled, conflicts);
  }

  static bool _differsFromRemote(
    Map<String, dynamic> merged,
    Map<String, dynamic> remote,
  ) {
    for (final entry in remote.entries) {
      if (entry.key == 'serverUpdatedAt' ||
          entry.key == 'fieldTimestampsJson') {
        continue;
      }
      if (merged[entry.key] != entry.value) {
        return true;
      }
    }
    return false;
  }

  void _emit(SyncState state) {
    _state = state;
    if (!_stateController.isClosed) {
      _stateController.add(state);
    }
  }

  Future<void> dispose() async {
    await _stateController.close();
  }
}
