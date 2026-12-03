import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// CampusLink's offline-first Drift database.
///
/// The local tables mirror the cloud schema closely enough that the sync engine
/// can apply remote JSON rows with a simple field mapping. `AppDatabase` is the
/// **single source of truth** for the UI: screens watch Drift queries, never the
/// network directly.
///
/// Open the default database with [AppDatabase.defaults] (native file or web
/// WASM/OPFS), or inject a custom executor in tests:
///
/// ```dart
/// final db = AppDatabase(NativeDatabase.memory());
/// ```
@DriftDatabase(
  tables: <Type>[
    LocalUniversities,
    LocalFaculties,
    LocalProfiles,
    LocalCourses,
    LocalEnrollments,
    LocalSchedules,
    LocalAssignments,
    LocalExams,
    LocalTaskStatuses,
    LocalAiSessions,
    LocalAiMessages,
    LocalDownloadedResources,
    LocalCachedMessages,
    LocalPostDrafts,
    OutboxOperations,
    LocalSyncMetadata,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens the shared app database.
  ///
  /// * Native: `$name.sqlite` in the application documents directory.
  /// * Web: drift WASM using `web/sqlite3.wasm` + `web/drift_worker.js`.
  AppDatabase.defaults({String name = 'campuslink'})
    : super(
        driftDatabase(
          name: name,
          native: const DriftNativeOptions(shareAcrossIsolates: true),
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );

  static const String academicCursorKey = 'academic_cursor';

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Pending operations ordered by creation time (FIFO), then id for stability.
  Future<List<OutboxOperation>> pendingOutboxOperations({int limit = 100}) {
    return (select(outboxOperations)
          ..where((row) => row.status.equals('pending'))
          ..orderBy(<OrderingTerm Function(OutboxOperations)>[
            (row) => OrderingTerm(expression: row.createdAt),
            (row) => OrderingTerm(expression: row.id),
          ])
          ..limit(limit))
        .get();
  }

  /// Live count used by `SyncStatusBadge` / `pendingSyncCountProvider`.
  Stream<int> watchPendingOutboxCount() {
    return (select(outboxOperations)
          ..where((row) => row.status.equals('pending')))
        .watch()
        .map((rows) => rows.length);
  }

  Future<int> pendingOutboxCount() async {
    final count = outboxOperations.id.count();
    final query = selectOnly(outboxOperations)
      ..addColumns(<Expression<Object>>[count])
      ..where(outboxOperations.status.equals('pending'));
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// Marks an operation attempt without touching its payload/idempotency key.
  Future<void> markOutboxAttempt(
    String id, {
    required String status,
    required DateTime attemptedAt,
    String? lastError,
    bool incrementRetry = false,
  }) async {
    final operation = await (select(
      outboxOperations,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    if (operation == null) {
      return;
    }
    await (update(outboxOperations)..where((row) => row.id.equals(id))).write(
      OutboxOperationsCompanion(
        status: Value(status),
        lastError: Value(lastError),
        lastAttemptAt: Value(attemptedAt),
        retryCount: Value(
          incrementRetry ? operation.retryCount + 1 : operation.retryCount,
        ),
      ),
    );
  }

  Future<void> deleteOutboxOperation(String id) {
    return (delete(outboxOperations)..where((row) => row.id.equals(id))).go();
  }

  Future<String?> readMetadata(String key) async {
    final row = await (select(
      localSyncMetadata,
    )..where((entry) => entry.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> writeMetadata(String key, String value, {DateTime? at}) {
    return into(localSyncMetadata).insertOnConflictUpdate(
      LocalSyncMetadataCompanion.insert(
        key: key,
        value: value,
        updatedAt: at ?? DateTime.now().toUtc(),
      ),
    );
  }

  Future<DateTime?> readAcademicCursor() async {
    final raw = await readMetadata(academicCursorKey);
    if (raw == null) {
      return null;
    }
    return DateTime.tryParse(raw)?.toUtc();
  }

  Future<void> writeAcademicCursor(DateTime cursor) {
    return writeMetadata(academicCursorKey, cursor.toUtc().toIso8601String());
  }

  /// Wipes every local table (logout / "clear data"). Runs atomically.
  Future<void> clearAllData() async {
    await transaction(() async {
      await delete(localAiMessages).go();
      await delete(localAiSessions).go();
      await delete(localCachedMessages).go();
      await delete(localPostDrafts).go();
      await delete(localDownloadedResources).go();
      await delete(localTaskStatuses).go();
      await delete(localExams).go();
      await delete(localAssignments).go();
      await delete(localSchedules).go();
      await delete(localEnrollments).go();
      await delete(localCourses).go();
      await delete(localProfiles).go();
      await delete(localFaculties).go();
      await delete(localUniversities).go();
      await delete(outboxOperations).go();
      await delete(localSyncMetadata).go();
    });
  }
}
