import 'dart:convert';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/assignment.dart';
import '../../domain/entities/course.dart';
import '../../domain/entities/exam.dart';
import '../../domain/entities/institution.dart';
import '../../domain/entities/schedule_slot.dart';
import '../../domain/entities/task_status.dart';
import '../../domain/repositories/academic_repository.dart';
import '../datasources/supabase_academic_remote_datasource.dart';

/// Offline-first implementation of [AcademicRepository].
///
/// Every read is a Drift stream. Every write is applied optimistically to Drift
/// and queued in the Outbox inside the same transaction by
/// [OutboxSyncEngine.enqueueMutation], so the UI never waits for the network and
/// nothing is lost while offline.
class DriftAcademicRepository implements AcademicRepository {
  DriftAcademicRepository({
    required AppDatabase database,
    required OutboxSyncEngine syncEngine,
    SupabaseAcademicRemoteDataSource? remote,
  })  : _db = database,
        _engine = syncEngine,
        _remote = remote;

  final AppDatabase _db;
  final OutboxSyncEngine _engine;
  final SupabaseAcademicRemoteDataSource? _remote;

  static const Uuid _uuid = Uuid();

  DateTime _now() => DateTime.now().toUtc();

  // ── Institutions ──────────────────────────────────────────────────────────

  @override
  Stream<List<University>> watchUniversities({String query = ''}) {
    final term = query.trim();
    final pattern = term.isEmpty ? null : '%$term%';
    final statement = _db.select(_db.localUniversities)
      ..where(
        (row) => pattern == null
            ? row.isActive.equals(true)
            : row.isActive.equals(true) &
                (row.name.like(pattern) |
                    row.nameAr.like(pattern) |
                    row.slug.like(pattern)),
      );
    statement.orderBy(<OrderingTerm Function(LocalUniversities)>[
      (row) => OrderingTerm.asc(row.name),
    ]);
    return statement.watch().map(
          (rows) => rows.map(_universityFromRow).toList(growable: false),
        );
  }

  @override
  Stream<List<Faculty>> watchFaculties(String universityId) {
    final statement = _db.select(_db.localFaculties)
      ..where((row) => row.universityId.equals(universityId))
      ..orderBy(<OrderingTerm Function(LocalFaculties)>[
        (row) => OrderingTerm.asc(row.name),
      ]);
    return statement.watch().map(
          (rows) => rows.map(_facultyFromRow).toList(growable: false),
        );
  }

  @override
  Future<Result<void>> refreshInstitutions() async {
    final remote = _remote;
    if (remote == null) {
      return const Err<void>(
        NetworkFailure('Institution catalogue is unavailable offline.'),
      );
    }
    final universities = await remote.fetchUniversities();
    if (universities.isErr) {
      return Err<void>(universities.failureOrNull!);
    }
    final now = _now();
    final rows = universities.valueOrNull!;

    return Result.guard<void>(() async {
      await _db.batch((batch) {
        for (final row in rows) {
          final id = row['id']?.toString();
          if (id == null || id.isEmpty) {
            continue;
          }
          batch.insertAllOnConflictUpdate(_db.localUniversities, <
              LocalUniversitiesCompanion>[
            LocalUniversitiesCompanion.insert(
              id: id,
              name: row['name']?.toString() ?? '',
              nameAr: row['name_ar']?.toString() ?? '',
              slug: row['slug']?.toString() ?? id,
              countryCode: Value(row['country_code']?.toString() ?? 'EG'),
              institutionType:
                  Value(row['institution_type']?.toString() ?? 'university'),
              allowedDomainsJson: Value(
                jsonEncode(row['allowed_domains'] ?? const <String>[]),
              ),
              logoUrl: Value(row['logo_url']?.toString()),
              createdAt: _parseDate(row['created_at']) ?? now,
              updatedAt: _parseDate(row['updated_at']) ?? now,
            ),
          ]);
        }
      });

      for (final row in rows) {
        final id = row['id']?.toString();
        if (id == null || id.isEmpty) {
          continue;
        }
        await refreshFacultiesFor(id);
      }
    });
  }

  /// Pulls one university's faculties into Drift (also used by onboarding).
  Future<Result<void>> refreshFacultiesFor(String universityId) async {
    final remote = _remote;
    if (remote == null) {
      return const Err<void>(
        NetworkFailure('Faculty catalogue is unavailable offline.'),
      );
    }
    final faculties = await remote.fetchFaculties(universityId);
    if (faculties.isErr) {
      return Err<void>(faculties.failureOrNull!);
    }
    final now = _now();
    return Result.guard<void>(() async {
      await _db.batch((batch) {
        for (final row in faculties.valueOrNull!) {
          final id = row['id']?.toString();
          if (id == null || id.isEmpty) {
            continue;
          }
          batch.insertAllOnConflictUpdate(_db.localFaculties, <
              LocalFacultiesCompanion>[
            LocalFacultiesCompanion.insert(
              id: id,
              universityId: universityId,
              name: row['name']?.toString() ?? '',
              nameAr: row['name_ar']?.toString() ?? '',
              code: row['code']?.toString() ?? '',
              createdAt: _parseDate(row['created_at']) ?? now,
              updatedAt: _parseDate(row['updated_at']) ?? now,
            ),
          ]);
        }
      });
    });
  }

  // ── Courses & enrollments ─────────────────────────────────────────────────

  @override
  Stream<List<CourseRegistration>> watchRegistrations(String userId) {
    final query = _db.select(_db.localEnrollments).join(<Join<HasResultSet, dynamic>>[
      innerJoin(
        _db.localCourses,
        _db.localCourses.id.equalsExp(_db.localEnrollments.courseId),
      ),
    ])
      ..where(
        _db.localEnrollments.userId.equals(userId) &
            _db.localEnrollments.isDeleted.equals(false) &
            _db.localCourses.isDeleted.equals(false),
      )
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.localCourses.name),
      ]);

    return query.watch().map(
          (rows) => rows
              .map(
                (row) => CourseRegistration(
                  enrollment:
                      _enrollmentFromRow(row.readTable(_db.localEnrollments)),
                  course: _courseFromRow(row.readTable(_db.localCourses)),
                ),
              )
              .toList(growable: false),
        );
  }

  @override
  Stream<List<Course>> watchCatalogue({
    required String universityId,
    String query = '',
  }) {
    final term = query.trim();
    final pattern = term.isEmpty ? null : '%$term%';
    final statement = _db.select(_db.localCourses)
      ..where(
        (row) => pattern == null
            ? row.universityId.equals(universityId) &
                row.isDeleted.equals(false)
            : row.universityId.equals(universityId) &
                row.isDeleted.equals(false) &
                (row.name.like(pattern) | row.code.like(pattern)),
      );
    statement.orderBy(<OrderingTerm Function(LocalCourses)>[
      (row) => OrderingTerm.asc(row.code),
    ]);
    return statement.watch().map(
          (rows) => rows.map(_courseFromRow).toList(growable: false),
        );
  }

  @override
  Future<Result<void>> refreshCatalogue(String universityId) async {
    final remote = _remote;
    if (remote == null) {
      return const Err<void>(
        NetworkFailure('Course catalogue is unavailable offline.'),
      );
    }
    final courses = await remote.fetchCourses(universityId);
    if (courses.isErr) {
      return Err<void>(courses.failureOrNull!);
    }
    final now = _now();
    return Result.guard<void>(() async {
      await _db.batch((batch) {
        for (final row in courses.valueOrNull!) {
          final id = row['id']?.toString();
          if (id == null || id.isEmpty) {
            continue;
          }
          batch.insertAllOnConflictUpdate(_db.localCourses, <
              LocalCoursesCompanion>[
            LocalCoursesCompanion.insert(
              id: id,
              universityId: universityId,
              facultyId: Value(row['faculty_id']?.toString()),
              code: row['code']?.toString() ?? '',
              name: row['name']?.toString() ?? '',
              nameAr: Value(row['name_ar']?.toString()),
              creditHours: Value(
                _toDouble(row['credit_hours']) ?? 3,
              ),
              semester: Value(row['semester']?.toString()),
              academicYear: Value(row['academic_year']?.toString()),
              instructorName: Value(row['instructor_name']?.toString()),
              createdBy: Value(row['created_by']?.toString()),
              createdAt: _parseDate(row['created_at']) ?? now,
              updatedAt: _parseDate(row['updated_at']) ?? now,
              serverUpdatedAt: Value(_parseDate(row['server_updated_at'])),
            ),
          ]);
        }
      });
    });
  }

  @override
  Future<Result<void>> enroll({
    required String userId,
    required Course course,
    String colorHex = Course.defaultColorHex,
  }) async {
    final now = _now();
    final id = _uuid.v4();
    final payload = <String, dynamic>{
      'user_id': userId,
      'course_id': course.id,
      'university_id': course.universityId,
      'color_hex': colorHex,
      'status': EnrollmentStatus.active.wireName,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'is_deleted': false,
    };

    return _enqueue(
      entityType: 'enrollments',
      entityId: id,
      payload: payload,
      localWrite: (db) => db.into(db.localEnrollments).insertOnConflictUpdate(
            LocalEnrollmentsCompanion.insert(
              id: id,
              userId: userId,
              courseId: course.id,
              universityId: course.universityId,
              colorHex: Value(colorHex),
              createdAt: now,
              updatedAt: now,
            ),
          ),
    );
  }

  @override
  Future<Result<void>> updateEnrollmentColor({
    required String enrollmentId,
    required String colorHex,
  }) async {
    final now = _now();
    return _enqueue(
      entityType: 'enrollments',
      entityId: enrollmentId,
      operation: SyncOperation.update,
      payload: <String, dynamic>{
        'color_hex': colorHex,
        'updated_at': now.toIso8601String(),
      },
      localWrite: (db) =>
          (db.update(db.localEnrollments)
                ..where((row) => row.id.equals(enrollmentId)))
              .write(
        LocalEnrollmentsCompanion(
          colorHex: Value(colorHex),
          updatedAt: Value(now),
        ),
      ),
    );
  }

  @override
  Future<Result<void>> updateEnrollmentStatus({
    required String enrollmentId,
    required EnrollmentStatus status,
  }) async {
    final now = _now();
    return _enqueue(
      entityType: 'enrollments',
      entityId: enrollmentId,
      operation: SyncOperation.update,
      payload: <String, dynamic>{
        'status': status.wireName,
        'updated_at': now.toIso8601String(),
      },
      localWrite: (db) =>
          (db.update(db.localEnrollments)
                ..where((row) => row.id.equals(enrollmentId)))
              .write(
        LocalEnrollmentsCompanion(
          status: Value(status.wireName),
          updatedAt: Value(now),
        ),
      ),
    );
  }

  @override
  Future<Result<Course>> createCustomCourse({
    required String userId,
    required String universityId,
    required String name,
    required String code,
    String? facultyId,
    double creditHours = 3,
  }) async {
    final now = _now();
    final id = _uuid.v4();
    final course = Course(
      id: id,
      universityId: universityId,
      facultyId: facultyId,
      code: code,
      name: name,
      creditHours: creditHours,
    );
    final result = await _enqueue(
      entityType: 'courses',
      entityId: id,
      payload: <String, dynamic>{
        'university_id': universityId,
        'faculty_id': facultyId,
        'code': code,
        'name': name,
        'credit_hours': creditHours,
        'created_by': userId,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
        'is_deleted': false,
      },
      localWrite: (db) => db.into(db.localCourses).insertOnConflictUpdate(
            LocalCoursesCompanion.insert(
              id: id,
              universityId: universityId,
              facultyId: Value(facultyId),
              code: code,
              name: name,
              creditHours: Value(creditHours),
              createdBy: Value(userId),
              createdAt: now,
              updatedAt: now,
            ),
          ),
    );
    return result.map((_) => course);
  }

  // ── Weekly schedule ───────────────────────────────────────────────────────

  @override
  Stream<List<ScheduleSlot>> watchSchedule(String userId) {
    final statement = _db.select(_db.localSchedules)
      ..where(
        (row) =>
            row.userId.equals(userId) & row.isDeleted.equals(false),
      )
      ..orderBy(<OrderingTerm Function(LocalSchedules)>[
        (row) => OrderingTerm.asc(row.dayOfWeek),
        (row) => OrderingTerm.asc(row.startTime),
      ]);
    return statement.watch().map(
          (rows) => rows.map(_slotFromRow).toList(growable: false),
        );
  }

  @override
  Future<Result<void>> saveScheduleSlot(
    ScheduleSlot slot, {
    bool isNew = true,
  }) async {
    final now = _now();
    final createdAt = isNew ? now : (await _createdAtOfSchedule(slot.id) ?? now);
    final timestamps = <String, DateTime>{
      'start_time': now,
      'end_time': now,
      'location': now,
    };
    final payload = <String, dynamic>{
      'user_id': slot.userId,
      'course_id': slot.courseId,
      'university_id': slot.universityId,
      'day_of_week': slot.dayOfWeek - 1,
      'start_time': _encodeTime(slot.startMinute),
      'end_time': _encodeTime(slot.endMinute),
      'location': slot.location,
      'session_type': slot.sessionType.wireName,
      'field_timestamps': timestamps.map(
        (key, value) => MapEntry(key, value.toIso8601String()),
      ),
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'is_deleted': false,
    };

    return _enqueue(
      entityType: 'schedules',
      entityId: slot.id,
      operation: isNew ? SyncOperation.insert : SyncOperation.update,
      payload: payload,
      fieldTimestamps: timestamps,
      localWrite: (db) async {
        await db.into(db.localSchedules).insertOnConflictUpdate(
          LocalSchedulesCompanion.insert(
            id: slot.id,
            userId: slot.userId,
            courseId: slot.courseId,
            universityId: slot.universityId,
            dayOfWeek: slot.dayOfWeek - 1,
            startTime: _encodeTime(slot.startMinute),
            endTime: _encodeTime(slot.endMinute),
            location: Value(slot.location),
            sessionType: Value(slot.sessionType.wireName),
            fieldTimestampsJson: Value(jsonEncode(
              timestamps.map(
                (key, value) => MapEntry(key, value.toIso8601String()),
              ),
            )),
            createdAt: createdAt,
            updatedAt: now,
          ),
        );
      },
    );
  }

  @override
  Future<Result<void>> deleteScheduleSlot(String slotId) {
    final now = _now();
    return _enqueue(
      entityType: 'schedules',
      entityId: slotId,
      operation: SyncOperation.delete,
      payload: <String, dynamic>{
        'id': slotId,
        'updated_at': now.toIso8601String(),
        'is_deleted': true,
      },
      localWrite: (db) =>
          (db.update(db.localSchedules)
                ..where((row) => row.id.equals(slotId)))
              .write(
        LocalSchedulesCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(now),
        ),
      ),
    );
  }

  // ── Assignments ───────────────────────────────────────────────────────────

  @override
  Stream<List<Assignment>> watchAssignments(String userId) {
    final statement = _db.select(_db.localAssignments)
      ..where(
        (row) =>
            row.userId.equals(userId) & row.isDeleted.equals(false),
      )
      ..orderBy(<OrderingTerm Function(LocalAssignments)>[
        (row) => OrderingTerm.asc(row.dueAt),
      ]);
    return statement.watch().map(
          (rows) => rows.map(_assignmentFromRow).toList(growable: false),
        );
  }

  @override
  Future<Result<void>> saveAssignment(
    Assignment assignment, {
    bool isNew = true,
  }) async {
    final now = _now();
    final createdAt =
        isNew ? now : (await _createdAtOfAssignment(assignment.id) ?? now);
    final timestamps = <String, DateTime>{
      'title': now,
      'due_at': now,
      'description': now,
    };
    final timestampsJson = jsonEncode(
      timestamps.map((key, value) => MapEntry(key, value.toIso8601String())),
    );
    final payload = <String, dynamic>{
      'user_id': assignment.userId,
      'course_id': assignment.courseId,
      'university_id': assignment.universityId,
      'title': assignment.title,
      'description': assignment.description,
      'due_at': assignment.dueAt.toUtc().toIso8601String(),
      'priority': assignment.priority.wireName,
      'weight_percent': assignment.weightPercent,
      'estimated_minutes': assignment.estimatedMinutes,
      'field_timestamps': timestamps
          .map((key, value) => MapEntry(key, value.toIso8601String())),
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'is_deleted': false,
    };

    return _enqueue(
      entityType: 'assignments',
      entityId: assignment.id,
      operation: isNew ? SyncOperation.insert : SyncOperation.update,
      payload: payload,
      fieldTimestamps: timestamps,
      localWrite: (db) async {
        await db.into(db.localAssignments).insertOnConflictUpdate(
          LocalAssignmentsCompanion.insert(
            id: assignment.id,
            userId: assignment.userId,
            courseId: Value(assignment.courseId),
            universityId: assignment.universityId,
            title: assignment.title,
            description: Value(assignment.description),
            dueAt: assignment.dueAt,
            priority: Value(assignment.priority.wireName),
            weightPercent: Value(assignment.weightPercent),
            estimatedMinutes: Value(assignment.estimatedMinutes),
            fieldTimestampsJson: Value(timestampsJson),
            createdAt: createdAt,
            updatedAt: now,
          ),
        );
      },
    );
  }

  @override
  Future<Result<void>> deleteAssignment(String assignmentId) {
    final now = _now();
    return _enqueue(
      entityType: 'assignments',
      entityId: assignmentId,
      operation: SyncOperation.delete,
      payload: <String, dynamic>{
        'id': assignmentId,
        'updated_at': now.toIso8601String(),
        'is_deleted': true,
      },
      localWrite: (db) =>
          (db.update(db.localAssignments)
                ..where((row) => row.id.equals(assignmentId)))
              .write(
        LocalAssignmentsCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(now),
        ),
      ),
    );
  }

  // ── Exams ─────────────────────────────────────────────────────────────────

  @override
  Stream<List<Exam>> watchExams(String userId) {
    final statement = _db.select(_db.localExams)
      ..where(
        (row) =>
            row.userId.equals(userId) & row.isDeleted.equals(false),
      )
      ..orderBy(<OrderingTerm Function(LocalExams)>[
        (row) => OrderingTerm.asc(row.examAt),
      ]);
    return statement.watch().map(
          (rows) => rows.map(_examFromRow).toList(growable: false),
        );
  }

  @override
  Future<Result<void>> saveExam(Exam exam, {bool isNew = true}) async {
    final now = _now();
    final createdAt = isNew ? now : (await _createdAtOfExam(exam.id) ?? now);
    final timestamps = <String, DateTime>{
      'title': now,
      'exam_at': now,
      'location': now,
    };
    final timestampsJson = jsonEncode(
      timestamps.map((key, value) => MapEntry(key, value.toIso8601String())),
    );
    final payload = <String, dynamic>{
      'user_id': exam.userId,
      'course_id': exam.courseId,
      'university_id': exam.universityId,
      'title': exam.title,
      'exam_type': exam.examType.wireName,
      'exam_at': exam.examAt.toUtc().toIso8601String(),
      'duration_minutes': exam.durationMinutes,
      'location': exam.location,
      'seat_number': exam.seatNumber,
      'syllabus_notes': exam.syllabusNotes,
      'field_timestamps': timestamps
          .map((key, value) => MapEntry(key, value.toIso8601String())),
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'is_deleted': false,
    };

    return _enqueue(
      entityType: 'exams',
      entityId: exam.id,
      operation: isNew ? SyncOperation.insert : SyncOperation.update,
      payload: payload,
      fieldTimestamps: timestamps,
      localWrite: (db) async {
        await db.into(db.localExams).insertOnConflictUpdate(
          LocalExamsCompanion.insert(
            id: exam.id,
            userId: exam.userId,
            courseId: Value(exam.courseId),
            universityId: exam.universityId,
            title: exam.title,
            examType: Value(exam.examType.wireName),
            examAt: exam.examAt,
            durationMinutes: Value(exam.durationMinutes),
            location: Value(exam.location),
            seatNumber: Value(exam.seatNumber),
            syllabusNotes: Value(exam.syllabusNotes),
            fieldTimestampsJson: Value(timestampsJson),
            createdAt: createdAt,
            updatedAt: now,
          ),
        );
      },
    );
  }

  @override
  Future<Result<void>> deleteExam(String examId) {
    final now = _now();
    return _enqueue(
      entityType: 'exams',
      entityId: examId,
      operation: SyncOperation.delete,
      payload: <String, dynamic>{
        'id': examId,
        'updated_at': now.toIso8601String(),
        'is_deleted': true,
      },
      localWrite: (db) =>
          (db.update(db.localExams)
                ..where((row) => row.id.equals(examId)))
              .write(
        LocalExamsCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(now),
        ),
      ),
    );
  }

  // ── Progress ──────────────────────────────────────────────────────────────

  @override
  Stream<List<TaskStatusEntry>> watchTaskStatuses(String userId) {
    final statement = _db.select(_db.localTaskStatuses)
      ..where(
        (row) =>
            row.userId.equals(userId) & row.isDeleted.equals(false),
      );
    return statement.watch().map(
          (rows) => rows.map(_taskStatusFromRow).toList(growable: false),
        );
  }

  @override
  Future<Result<void>> setTaskStatus({
    required String userId,
    required TaskKind taskKind,
    required String taskId,
    required TaskState state,
    int? progressPercent,
  }) async {
    final now = _now();
    final existing = await (_db.select(_db.localTaskStatuses)
          ..where(
            (row) =>
                row.userId.equals(userId) &
                row.taskKind.equals(taskKind.wireName) &
                row.taskId.equals(taskId) &
                row.isDeleted.equals(false),
          ))
        .getSingleOrNull();

    final id = existing?.id ?? _uuid.v4();
    final progress = (progressPercent ??
            (state.isDone ? 100 : existing?.progressPercent ?? 0))
        .clamp(0, 100);
    final completedAt = state.isDone ? (existing?.completedAt ?? now) : null;

    return _enqueue(
      entityType: 'task_status',
      entityId: id,
      payload: <String, dynamic>{
        'user_id': userId,
        'task_kind': taskKind.wireName,
        'task_id': taskId,
        'status': state.wireName,
        'progress_percent': progress,
        'completed_at': completedAt?.toIso8601String(),
        'updated_at': now.toIso8601String(),
        'is_deleted': false,
      },
      localWrite: (db) => db.into(db.localTaskStatuses).insertOnConflictUpdate(
            LocalTaskStatusesCompanion.insert(
              id: id,
              userId: userId,
              taskKind: taskKind.wireName,
              taskId: taskId,
              status: Value(state.wireName),
              progressPercent: Value(progress),
              completedAt: Value(completedAt),
              updatedAt: now,
            ),
          ),
    );
  }

  @override
  Future<void> syncNow() async {
    await _engine.syncNow();
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Future<Result<void>> _enqueue({
    required String entityType,
    required String entityId,
    required Map<String, dynamic> payload,
    required Future<void> Function(AppDatabase db) localWrite,
    SyncOperation operation = SyncOperation.upsert,
    Map<String, DateTime>? fieldTimestamps,
  }) {
    return Result.guard<void>(() async {
      await _engine.enqueueMutation(
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payload: payload,
        fieldTimestamps: fieldTimestamps,
        localWrite: localWrite,
      );
    });
  }

  Future<DateTime?> _createdAtOfSchedule(String id) async {
    final row = await (_db.select(_db.localSchedules)
          ..where((table) => table.id.equals(id)))
        .getSingleOrNull();
    return row?.createdAt;
  }

  Future<DateTime?> _createdAtOfAssignment(String id) async {
    final row = await (_db.select(_db.localAssignments)
          ..where((table) => table.id.equals(id)))
        .getSingleOrNull();
    return row?.createdAt;
  }

  Future<DateTime?> _createdAtOfExam(String id) async {
    final row = await (_db.select(_db.localExams)
          ..where((table) => table.id.equals(id)))
        .getSingleOrNull();
    return row?.createdAt;
  }

  // ── Row → entity ──────────────────────────────────────────────────────────

  University _universityFromRow(LocalUniversity row) {
    return University(
      id: row.id,
      name: row.name,
      nameAr: row.nameAr,
      slug: row.slug,
      institutionType: InstitutionType.fromWire(row.institutionType),
      countryCode: row.countryCode,
      allowedDomains: _decodeStringList(row.allowedDomainsJson),
      logoUrl: row.logoUrl,
    );
  }

  Faculty _facultyFromRow(LocalFaculty row) {
    return Faculty(
      id: row.id,
      universityId: row.universityId,
      name: row.name,
      nameAr: row.nameAr,
      code: row.code,
    );
  }

  Course _courseFromRow(LocalCourse row) {
    return Course(
      id: row.id,
      universityId: row.universityId,
      facultyId: row.facultyId,
      code: row.code,
      name: row.name,
      nameAr: row.nameAr,
      creditHours: row.creditHours,
      semester: row.semester,
      academicYear: row.academicYear,
      instructorName: row.instructorName,
    );
  }

  Enrollment _enrollmentFromRow(LocalEnrollment row) {
    return Enrollment(
      id: row.id,
      userId: row.userId,
      courseId: row.courseId,
      universityId: row.universityId,
      colorHex: row.colorHex,
      status: EnrollmentStatus.fromWire(row.status),
    );
  }

  ScheduleSlot _slotFromRow(LocalSchedule row) {
    return ScheduleSlot(
      id: row.id,
      userId: row.userId,
      courseId: row.courseId,
      universityId: row.universityId,
      dayOfWeek: row.dayOfWeek + 1,
      startMinute: _decodeTime(row.startTime),
      endMinute: _decodeTime(row.endTime),
      location: row.location,
      sessionType: SessionType.fromWire(row.sessionType),
      fieldTimestamps: _decodeTimestamps(row.fieldTimestampsJson),
    );
  }

  Assignment _assignmentFromRow(LocalAssignment row) {
    return Assignment(
      id: row.id,
      userId: row.userId,
      universityId: row.universityId,
      courseId: row.courseId,
      title: row.title,
      description: row.description,
      dueAt: row.dueAt,
      priority: AssignmentPriority.fromWire(row.priority),
      weightPercent: row.weightPercent,
      estimatedMinutes: row.estimatedMinutes,
      fieldTimestamps: _decodeTimestamps(row.fieldTimestampsJson),
    );
  }

  Exam _examFromRow(LocalExam row) {
    return Exam(
      id: row.id,
      userId: row.userId,
      universityId: row.universityId,
      courseId: row.courseId,
      title: row.title,
      examAt: row.examAt,
      examType: ExamType.fromWire(row.examType),
      durationMinutes: row.durationMinutes,
      location: row.location,
      seatNumber: row.seatNumber,
      syllabusNotes: row.syllabusNotes,
      fieldTimestamps: _decodeTimestamps(row.fieldTimestampsJson),
    );
  }

  TaskStatusEntry _taskStatusFromRow(LocalTaskStatus row) {
    return TaskStatusEntry(
      id: row.id,
      userId: row.userId,
      taskKind: TaskKind.fromWire(row.taskKind),
      taskId: row.taskId,
      state: TaskState.fromWire(row.status),
      progressPercent: row.progressPercent,
      completedAt: row.completedAt,
    );
  }

  // ── Decoding helpers ──────────────────────────────────────────────────────

  static String _encodeTime(int minute) {
    final clamped = minute.clamp(0, 1440);
    final hours = (clamped ~/ 60).toString().padLeft(2, '0');
    final minutes = (clamped % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:00';
  }

  static int _decodeTime(String value) {
    final parts = value.split(':');
    final hours = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
    final minutes =
        parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return hours * 60 + minutes;
  }

  static DateTime? _parseDate(Object? value) {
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

  static double? _toDouble(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is num) {
      return value.toDouble();
    }
    return double.tryParse(value.toString());
  }

  static List<String> _decodeStringList(String raw) {
    if (raw.trim().isEmpty) {
      return const <String>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((item) => item.toString()).toList(growable: false);
      }
    } on FormatException {
      return const <String>[];
    }
    return const <String>[];
  }

  static Map<String, DateTime> _decodeTimestamps(String raw) {
    if (raw.trim().isEmpty) {
      return const <String, DateTime>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (key, value) => MapEntry(
            key.toString(),
            _parseDate(value) ?? DateTime.fromMillisecondsSinceEpoch(0),
          ),
        );
      }
    } on FormatException {
      return const <String, DateTime>{};
    }
    return const <String, DateTime>{};
  }
}
