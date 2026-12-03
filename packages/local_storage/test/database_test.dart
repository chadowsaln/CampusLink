import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  test('starts empty and tracks pending outbox operations', () async {
    expect(await db.pendingOutboxCount(), 0);

    await db
        .into(db.outboxOperations)
        .insert(
          OutboxOperationsCompanion.insert(
            id: 'op-1',
            idempotencyKey: 'key-1',
            entityType: 'assignments',
            entityId: 'assignment-1',
            operation: 'update',
            payloadJson: '{}',
          ),
        );
    await db
        .into(db.outboxOperations)
        .insert(
          OutboxOperationsCompanion.insert(
            id: 'op-2',
            idempotencyKey: 'key-2',
            entityType: 'assignments',
            entityId: 'assignment-2',
            operation: 'update',
            payloadJson: '{}',
            status: const Value<String>('failed'),
          ),
        );

    expect(await db.pendingOutboxCount(), 1);
    expect((await db.pendingOutboxOperations()).single.id, 'op-1');
  });

  test('watches the pending count stream', () async {
    final emissions = <int>[];
    final subscription = db.watchPendingOutboxCount().listen(emissions.add);
    addTearDown(subscription.cancel);

    await db
        .into(db.outboxOperations)
        .insert(
          OutboxOperationsCompanion.insert(
            id: 'op-1',
            idempotencyKey: 'key-1',
            entityType: 'assignments',
            entityId: 'assignment-1',
            operation: 'update',
            payloadJson: '{}',
          ),
        );
    await db.deleteOutboxOperation('op-1');
    await Future<void>.delayed(Duration.zero);

    expect(emissions, contains(0));
    expect(emissions, contains(1));
    expect(emissions.last, 0);
  });

  test('marks attempts, deletes rows and records retry counts', () async {
    await db
        .into(db.outboxOperations)
        .insert(
          OutboxOperationsCompanion.insert(
            id: 'op-1',
            idempotencyKey: 'key-1',
            entityType: 'assignments',
            entityId: 'assignment-1',
            operation: 'update',
            payloadJson: '{}',
          ),
        );

    final at = DateTime.utc(2026, 12, 2, 10);
    await db.markOutboxAttempt(
      'op-1',
      status: 'pending',
      attemptedAt: at,
      lastError: 'timeout',
      incrementRetry: true,
    );
    final row = (await db.select(db.outboxOperations).getSingle());
    expect(row.retryCount, 1);
    expect(row.lastError, 'timeout');
    expect(
      row.lastAttemptAt!.millisecondsSinceEpoch,
      at.millisecondsSinceEpoch,
    );

    await db.deleteOutboxOperation('op-1');
    expect(await db.pendingOutboxCount(), 0);
  });

  test('stores and reads the academic cursor', () async {
    expect(await db.readAcademicCursor(), isNull);
    final cursor = DateTime.utc(2026, 12, 2, 11, 30);
    await db.writeAcademicCursor(cursor);
    expect(await db.readAcademicCursor(), cursor);
    expect(
      await db.readMetadata(AppDatabase.academicCursorKey),
      cursor.toIso8601String(),
    );
  });

  test('clearAllData wipes every local table atomically', () async {
    await db
        .into(db.localUniversities)
        .insert(
          LocalUniversity(
            id: 'university-1',
            name: 'CampusLink University',
            nameAr: 'جامعة كامبس لينك',
            slug: 'campuslink',
            countryCode: 'EG',
            institutionType: 'university',
            allowedDomainsJson: '[]',
            isActive: true,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );
    await db.writeAcademicCursor(DateTime.utc(2026, 12, 2));
    await db
        .into(db.outboxOperations)
        .insert(
          OutboxOperationsCompanion.insert(
            id: 'op-1',
            idempotencyKey: 'key-1',
            entityType: 'assignments',
            entityId: 'assignment-1',
            operation: 'update',
            payloadJson: '{}',
          ),
        );

    await db.clearAllData();

    expect(await db.select(db.localUniversities).get(), isEmpty);
    expect(await db.pendingOutboxCount(), 0);
    expect(await db.readAcademicCursor(), isNull);
  });
}
