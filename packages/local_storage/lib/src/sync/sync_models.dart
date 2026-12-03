import 'package:campuslink_core/campuslink_core.dart';
import 'package:meta/meta.dart';

/// Write operations supported by the Outbox queue. Values match the PostgreSQL
/// `sync_idempotency_keys.operation` CHECK constraint.
enum SyncOperation {
  insert,
  update,
  upsert,
  delete;

  String get wireName => name;

  static SyncOperation fromWireName(String value) {
    return SyncOperation.values.firstWhere(
      (operation) => operation.wireName == value,
      orElse: () => SyncOperation.upsert,
    );
  }
}

/// Snapshot rendered by `SyncStatusBadge`.
@immutable
class SyncState {
  const SyncState({
    required this.status,
    this.pendingOperations = 0,
    this.lastSyncedAt,
    this.errorMessage,
  });

  const SyncState.initial()
    : status = SyncStatus.synced,
      pendingOperations = 0,
      lastSyncedAt = null,
      errorMessage = null;

  final SyncStatus status;
  final int pendingOperations;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  SyncState copyWith({
    SyncStatus? status,
    int? pendingOperations,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SyncState(
      status: status ?? this.status,
      pendingOperations: pendingOperations ?? this.pendingOperations,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  String toString() =>
      'SyncState(status: ${status.name}, '
      'pending: $pendingOperations, lastSyncedAt: $lastSyncedAt, '
      'error: $errorMessage)';
}

/// Result of one push/pull cycle, useful for telemetry and tests.
@immutable
class SyncRunReport {
  const SyncRunReport({
    required this.startedAt,
    required this.finishedAt,
    this.pushed = 0,
    this.failed = 0,
    this.pulled = 0,
    this.conflicts = 0,
    this.failure,
    this.pendingOperations = 0,
  });

  final DateTime startedAt;
  final DateTime finishedAt;
  final int pushed;
  final int failed;
  final int pulled;
  final int conflicts;
  final AppFailure? failure;
  final int pendingOperations;

  bool get isSuccess => failure == null && failed == 0;

  Duration get elapsed => finishedAt.difference(startedAt);

  @override
  String toString() =>
      'SyncRunReport(pushed: $pushed, failed: $failed, '
      'pulled: $pulled, conflicts: $conflicts, failure: $failure, '
      'pending: $pendingOperations)';
}

/// Decoded result of the `pull_academic_changes(p_since)` RPC.
///
/// The server returns entity arrays keyed by cloud table names:
/// `profiles`, `courses`, `enrollments`, `schedules`, `assignments`, `exams`
/// and `task_status`.
@immutable
class SyncPullResponse {
  const SyncPullResponse({required this.serverCursor, required this.entities});

  factory SyncPullResponse.fromJson(Map<String, dynamic> json) {
    final cursor =
        _parseTimestamp(json['server_cursor']) ?? DateTime.now().toUtc();
    final entities = <String, List<Map<String, dynamic>>>{};
    for (final key in academicEntityKeys) {
      final raw = json[key];
      if (raw is List<dynamic>) {
        final rows = raw
            .whereType<Map<dynamic, dynamic>>()
            .map((row) => row.cast<String, dynamic>())
            .toList(growable: false);
        if (rows.isNotEmpty) {
          entities[key] = rows;
        }
      }
    }
    return SyncPullResponse(serverCursor: cursor, entities: entities);
  }

  static const List<String> academicEntityKeys = <String>[
    'profiles',
    'courses',
    'enrollments',
    'schedules',
    'assignments',
    'exams',
    'task_status',
  ];

  /// Watermark to send as `p_since` next time.
  final DateTime serverCursor;

  /// Entity name -> remote rows (snake_case, as returned by PostgreSQL).
  final Map<String, List<Map<String, dynamic>>> entities;

  bool get isEmpty => entities.isEmpty;
}

DateTime? _parseTimestamp(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is DateTime) {
    return value.toUtc();
  }
  if (value is int) {
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }
  if (value is String) {
    return DateTime.tryParse(value)?.toUtc();
  }
  return null;
}
