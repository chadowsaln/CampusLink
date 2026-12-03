import 'dart:convert';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSyncTransport implements SyncTransport {
  final List<Result<Map<String, dynamic>>> pushResults =
      <Result<Map<String, dynamic>>>[];
  final List<Result<SyncPullResponse>> pullResults =
      <Result<SyncPullResponse>>[];
  final List<String> pushedKeys = <String>[];
  final List<OutboxOperation> pushedOperations = <OutboxOperation>[];
  final List<DateTime?> pullCursors = <DateTime?>[];

  @override
  Future<Result<Map<String, dynamic>>> pushOperation(
    OutboxOperation operation,
  ) async {
    pushedKeys.add(operation.idempotencyKey);
    pushedOperations.add(operation);
    if (pushResults.isEmpty) {
      return const Ok<Map<String, dynamic>>(<String, dynamic>{});
    }
    return pushResults.removeAt(0);
  }

  @override
  Future<Result<SyncPullResponse>> pullChanges({DateTime? since}) async {
    pullCursors.add(since);
    if (pullResults.isEmpty) {
      return Ok<SyncPullResponse>(
        SyncPullResponse(
          serverCursor: DateTime.utc(2026, 12, 2, 12),
          entities: const <String, List<Map<String, dynamic>>>{},
        ),
      );
    }
    return pullResults.removeAt(0);
  }
}

void main() {
  late AppDatabase db;
  late FakeSyncTransport transport;
  late OutboxSyncEngine engine;
  late DateTime now;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    transport = FakeSyncTransport();
    now = DateTime.utc(2026, 12, 2, 9);
    engine = OutboxSyncEngine(
      database: db,
      transport: transport,
      adapters: buildAcademicSyncAdapters(db),
      clock: () => now,
    );
  });

  tearDown(() async {
    await engine.dispose();
    await db.close();
  });

  Map<String, dynamic> assignmentJson({
    String id = 'assignment-1',
    String title = 'Local title',
    String description = 'local description',
    int serverUpdatedAt = 1000,
    Map<String, DateTime> fieldTimestamps = const <String, DateTime>{},
    bool isDeleted = false,
  }) {
    final due = DateTime.utc(2026, 12, 5, 12);
    return <String, dynamic>{
      'id': id,
      'userId': 'user-1',
      'courseId': 'course-1',
      'universityId': 'university-1',
      'title': title,
      'description': description,
      'dueAt': due.millisecondsSinceEpoch,
      'priority': 'high',
      'weightPercent': 20.0,
      'estimatedMinutes': 90,
      'fieldTimestampsJson': FieldLevelLwwResolver.encodeTimestamps(
        fieldTimestamps,
      ),
      'createdAt': DateTime.utc(2026, 12, 1).millisecondsSinceEpoch,
      'updatedAt': DateTime.utc(2026, 12, 2).millisecondsSinceEpoch,
      'serverUpdatedAt': serverUpdatedAt,
      'isDeleted': isDeleted,
    };
  }

  Future<void> insertLocalAssignment(Map<String, dynamic> json) async {
    await db
        .into(db.localAssignments)
        .insert(LocalAssignment.fromJson(json).toCompanion(false));
  }

  Future<LocalAssignment?> readAssignment(String id) {
    return (db.select(
      db.localAssignments,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
  }

  Future<List<OutboxOperation>> readAllOutbox() {
    return db.select(db.outboxOperations).get();
  }

  Future<OutboxOperation> enqueueUpdate({
    String idempotencyKey = 'key-1',
    Map<String, DateTime>? fieldTimestamps,
    bool writeLocal = true,
  }) {
    return engine.enqueueMutation(
      entityType: 'assignments',
      entityId: 'assignment-1',
      operation: SyncOperation.update,
      payload: <String, dynamic>{'id': 'assignment-1', 'title': 'Updated'},
      idempotencyKey: idempotencyKey,
      fieldTimestamps: fieldTimestamps ?? <String, DateTime>{'title': now},
      localWrite: writeLocal
          ? (database) async {
              await database
                  .into(database.localAssignments)
                  .insert(
                    LocalAssignment.fromJson(
                      assignmentJson(title: 'Updated'),
                    ).toCompanion(false),
                  );
            }
          : null,
    );
  }

  group('enqueueMutation', () {
    test('writes the local row and the outbox row atomically', () async {
      final operation = await enqueueUpdate();

      expect(operation.idempotencyKey, 'key-1');
      expect(operation.entityType, 'assignments');
      expect(operation.operation, 'update');
      expect(jsonDecode(operation.payloadJson)['title'], 'Updated');
      expect(
        FieldLevelLwwResolver.parseTimestamps(operation.fieldTimestampsJson),
        isNotEmpty,
      );
      expect(await db.pendingOutboxCount(), 1);
      expect((await readAssignment('assignment-1'))!.title, 'Updated');
      expect(engine.currentState.pendingOperations, 1);
    });

    test('rolls back both writes when the local write throws', () async {
      await expectLater(
        engine.enqueueMutation(
          entityType: 'assignments',
          entityId: 'assignment-1',
          operation: SyncOperation.update,
          payload: const <String, dynamic>{'id': 'assignment-1'},
          localWrite: (database) async {
            await database
                .into(database.localAssignments)
                .insert(
                  LocalAssignment.fromJson(assignmentJson()).toCompanion(false),
                );
            throw StateError('local write failed');
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect(await db.pendingOutboxCount(), 0);
      expect(await readAssignment('assignment-1'), isNull);
    });

    test(
      'deduplicates repeated enqueues with the same idempotency key',
      () async {
        final first = await enqueueUpdate(writeLocal: false);
        final second = await enqueueUpdate(writeLocal: false);

        expect(second.id, first.id);
        expect(await db.pendingOutboxCount(), 1);
      },
    );
  });

  group('push', () {
    test(
      'offline failure stays pending with the same idempotency key',
      () async {
        transport.pushResults.add(
          const Err<Map<String, dynamic>>(
            NetworkFailure('offline', isOffline: true),
          ),
        );
        await enqueueUpdate();

        final report = await engine.syncNow();

        expect(report.failure, isA<NetworkFailure>());
        expect(report.pushed, 0);
        expect(report.pendingOperations, 1);
        expect(await db.pendingOutboxCount(), 1);
        final pending = (await db.pendingOutboxOperations()).single;
        expect(pending.retryCount, 1);
        expect(pending.status, 'pending');
        expect(pending.lastAttemptAt, isNotNull);
        expect(engine.currentState.status, SyncStatus.offline);

        now = now.add(const Duration(seconds: 10));
        transport.pushResults.add(
          const Ok<Map<String, dynamic>>(<String, dynamic>{}),
        );
        final retryReport = await engine.syncNow();

        expect(retryReport.pushed, 1);
        expect(await db.pendingOutboxCount(), 0);
        expect(transport.pushedKeys, <String>['key-1', 'key-1']);
        expect(engine.currentState.status, SyncStatus.synced);
      },
    );

    test('successful push deletes the outbox row exactly once', () async {
      await enqueueUpdate();
      final report = await engine.syncNow();

      expect(report.pushed, 1);
      expect(report.failed, 0);
      expect(await db.pendingOutboxCount(), 0);
      expect(transport.pushedKeys, <String>['key-1']);
      expect(engine.currentState.pendingOperations, 0);

      await engine.syncNow();
      expect(transport.pushedKeys, <String>['key-1']);
    });

    test(
      'permanent validation failures are marked failed and surfaced',
      () async {
        transport.pushResults.add(
          const Err<Map<String, dynamic>>(
            ValidationFailure('invalid assignment'),
          ),
        );
        await enqueueUpdate();

        final report = await engine.syncNow();
        final operation = (await readAllOutbox()).single;

        expect(report.failed, 1);
        expect(operation.status, 'failed');
        expect(operation.lastError, 'invalid assignment');
        expect(engine.currentState.status, SyncStatus.error);
        expect(engine.currentState.errorMessage, 'invalid assignment');
      },
    );

    test(
      'auth failures mark the operation as failed and stop the push',
      () async {
        transport.pushResults.add(
          const Err<Map<String, dynamic>>(AuthFailure('session expired')),
        );
        await enqueueUpdate(writeLocal: false);

        await engine.syncNow();
        final operation = (await readAllOutbox()).single;

        expect(operation.status, 'failed');
        expect(engine.currentState.status, SyncStatus.error);
      },
    );

    test('respects backoff unless force is passed', () async {
      transport.pushResults.add(
        const Err<Map<String, dynamic>>(
          NetworkFailure('offline', isOffline: true),
        ),
      );
      await enqueueUpdate();
      await engine.syncNow();

      transport.pushResults.add(
        const Ok<Map<String, dynamic>>(<String, dynamic>{}),
      );
      final skipped = await engine.syncNow();
      expect(skipped.pushed, 0);
      expect(transport.pushedKeys, hasLength(1));

      final forced = await engine.syncNow(force: true);
      expect(forced.pushed, 1);
      expect(transport.pushedKeys, hasLength(2));
    });

    test('skips all transport work when the device is offline', () async {
      final offlineEngine = OutboxSyncEngine(
        database: db,
        transport: transport,
        adapters: buildAcademicSyncAdapters(db),
        clock: () => now,
        isOnline: () async => false,
      );
      addTearDown(offlineEngine.dispose);

      await offlineEngine.enqueueMutation(
        entityType: 'assignments',
        entityId: 'assignment-1',
        operation: SyncOperation.update,
        payload: const <String, dynamic>{'id': 'assignment-1'},
      );

      final report = await offlineEngine.syncNow();

      expect(report.failure, isA<NetworkFailure>());
      expect(offlineEngine.currentState.status, SyncStatus.offline);
      expect(transport.pushedKeys, isEmpty);
      expect(transport.pullCursors, isEmpty);
    });
  });

  group('pull', () {
    test('applies field-level LWW and persists the cursor', () async {
      final localAt = DateTime.utc(2026, 12, 2, 10);
      await insertLocalAssignment(
        assignmentJson(
          title: 'Local title',
          description: 'local description',
          serverUpdatedAt: localAt.millisecondsSinceEpoch,
          fieldTimestamps: <String, DateTime>{
            'title': localAt.add(const Duration(minutes: 5)),
          },
        ),
      );

      final cursor = DateTime.utc(2026, 12, 2, 12);
      transport.pullResults.add(
        Ok<SyncPullResponse>(
          SyncPullResponse(
            serverCursor: cursor,
            entities: <String, List<Map<String, dynamic>>>{
              'assignments': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'assignment-1',
                  'user_id': 'user-1',
                  'course_id': 'course-1',
                  'university_id': 'university-1',
                  'title': 'Remote title',
                  'description': 'remote description',
                  'due_at': DateTime.utc(2026, 12, 5, 12).toIso8601String(),
                  'priority': 'high',
                  'weight_percent': 20,
                  'estimated_minutes': 90,
                  'field_timestamps': <String, dynamic>{
                    'title': localAt
                        .add(const Duration(minutes: 1))
                        .toIso8601String(),
                  },
                  'created_at': DateTime.utc(2026, 12, 1).toIso8601String(),
                  'updated_at': DateTime.utc(2026, 12, 2).toIso8601String(),
                  'server_updated_at': localAt
                      .add(const Duration(minutes: 10))
                      .toIso8601String(),
                  'is_deleted': false,
                },
              ],
            },
          ),
        ),
      );

      final report = await engine.syncNow();
      final row = (await readAssignment('assignment-1'))!;

      expect(report.pulled, 1);
      expect(report.conflicts, 1);
      expect(row.title, 'Local title');
      expect(row.description, 'remote description');
      expect(
        row.serverUpdatedAt!.millisecondsSinceEpoch,
        localAt.add(const Duration(minutes: 10)).millisecondsSinceEpoch,
      );
      expect(await db.readAcademicCursor(), cursor);
      expect(transport.pullCursors.single, isNull);
    });

    test(
      'inserts remote-only rows and pulls since the stored cursor',
      () async {
        final firstCursor = DateTime.utc(2026, 12, 2, 10);
        await db.writeAcademicCursor(firstCursor);

        transport.pullResults.add(
          Ok<SyncPullResponse>(
            SyncPullResponse(
              serverCursor: DateTime.utc(2026, 12, 2, 11),
              entities: <String, List<Map<String, dynamic>>>{
                'courses': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'course-9',
                    'university_id': 'university-1',
                    'faculty_id': 'faculty-1',
                    'code': 'CS101',
                    'name': 'Intro to CS',
                    'name_ar': 'مقدمة',
                    'credit_hours': 3,
                    'created_at': DateTime.utc(2026, 12, 1).toIso8601String(),
                    'updated_at': DateTime.utc(2026, 12, 2).toIso8601String(),
                    'server_updated_at': DateTime.utc(
                      2026,
                      12,
                      2,
                      10,
                    ).toIso8601String(),
                    'is_deleted': false,
                  },
                ],
              },
            ),
          ),
        );

        final report = await engine.syncNow();

        expect(transport.pullCursors.single, firstCursor);
        expect(report.pulled, 1);
        final course = await (db.select(
          db.localCourses,
        )..where((row) => row.id.equals('course-9'))).getSingle();
        expect(course.name, 'Intro to CS');
        expect(course.creditHours, 3);
        expect(await db.readAcademicCursor(), DateTime.utc(2026, 12, 2, 11));
      },
    );

    test('records a network failure and keeps the old cursor', () async {
      final cursor = DateTime.utc(2026, 12, 2, 10);
      await db.writeAcademicCursor(cursor);
      transport.pullResults.add(
        const Err<SyncPullResponse>(
          NetworkFailure('pull failed', isOffline: true),
        ),
      );

      final report = await engine.syncNow();

      expect(report.failure, isA<NetworkFailure>());
      expect(await db.readAcademicCursor(), cursor);
      expect(engine.currentState.status, SyncStatus.offline);
    });

    test('pushOnly skips the pull and pullOnly skips the push', () async {
      await enqueueUpdate(writeLocal: false);
      final pushReport = await engine.syncNow(pushOnly: true);
      expect(pushReport.pushed, 1);
      expect(transport.pullCursors, isEmpty);

      final pullReport = await engine.syncNow(pullOnly: true);
      expect(pullReport.pushed, 0);
      expect(transport.pullCursors, hasLength(1));
    });
  });

  group('SyncState stream', () {
    test('emits the current state and transitions', () async {
      final states = <SyncState>[];
      final subscription = engine.states.listen(states.add);
      addTearDown(subscription.cancel);

      await enqueueUpdate();
      await engine.syncNow();
      await Future<void>.delayed(Duration.zero);

      expect(states.first.status, SyncStatus.synced);
      expect(states.any((state) => state.status == SyncStatus.syncing), isTrue);
      expect(states.last.status, SyncStatus.synced);
    });
  });
}
