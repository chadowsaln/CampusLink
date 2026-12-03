import 'dart:convert';

import 'package:campuslink_local_storage/src/database/app_database.dart';

/// Reads/writes one entity type between Drift and the sync engine.
///
/// `readLocal`/`writeLocal` receive **local-shaped** maps (camelCase, epoch
/// millis for DateTime) as produced by Drift's `toJson()` / accepted by
/// `DataClass.fromJson()`. `normalizeRemote` converts a PostgreSQL row
/// (snake_case, ISO timestamps) into that shape.
class SyncEntityAdapter {
  const SyncEntityAdapter({
    required this.entityType,
    required this.readLocal,
    required this.writeLocal,
    required this.normalizeRemote,
  });

  final String entityType;
  final Future<Map<String, dynamic>?> Function(String id) readLocal;
  final Future<void> Function(Map<String, dynamic> merged) writeLocal;
  final Map<String, dynamic> Function(Map<String, dynamic> remote)
  normalizeRemote;
}

/// Builds the seven academic adapters returned by `pull_academic_changes`.
Map<String, SyncEntityAdapter> buildAcademicSyncAdapters(AppDatabase db) {
  return <String, SyncEntityAdapter>{
    'profiles': _profilesAdapter(db),
    'courses': _coursesAdapter(db),
    'enrollments': _enrollmentsAdapter(db),
    'schedules': _schedulesAdapter(db),
    'assignments': _assignmentsAdapter(db),
    'exams': _examsAdapter(db),
    'task_status': _taskStatusAdapter(db),
  };
}

SyncEntityAdapter _profilesAdapter(AppDatabase db) {
  return SyncEntityAdapter(
    entityType: 'profiles',
    readLocal: (id) async {
      final row = await (db.select(
        db.localProfiles,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      return row?.toJson();
    },
    writeLocal: (json) async {
      await db
          .into(db.localProfiles)
          .insertOnConflictUpdate(
            LocalProfile.fromJson(json).toCompanion(false),
          );
    },
    normalizeRemote: (remote) => <String, dynamic>{
      'id': remote['id'],
      'universityId': remote['university_id'],
      'facultyId': remote['faculty_id'],
      'email': remote['email'] ?? '',
      'fullName': remote['full_name'] ?? '',
      'username': remote['username'],
      'avatarUrl': remote['avatar_url'],
      'academicYear': _int(remote['academic_year']),
      'role': remote['role'] ?? 'student',
      'planTier': remote['plan_tier'] ?? 'free',
      'isUniversityVerified': remote['is_university_verified'] ?? false,
      'verificationMethod': remote['verification_method'] ?? 'none',
      'preferredLocale': remote['preferred_locale'] ?? 'ar',
      'fcmTokensJson': _jsonString(remote['fcm_tokens'], '[]'),
      'createdAt': _requiredMillis(remote['created_at']),
      'updatedAt': _requiredMillis(remote['updated_at']),
      'serverUpdatedAt': _millis(remote['server_updated_at']),
      'isDeleted': remote['is_deleted'] ?? false,
    },
  );
}

SyncEntityAdapter _coursesAdapter(AppDatabase db) {
  return SyncEntityAdapter(
    entityType: 'courses',
    readLocal: (id) async {
      final row = await (db.select(
        db.localCourses,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      return row?.toJson();
    },
    writeLocal: (json) async {
      await db
          .into(db.localCourses)
          .insertOnConflictUpdate(
            LocalCourse.fromJson(json).toCompanion(false),
          );
    },
    normalizeRemote: (remote) => <String, dynamic>{
      'id': remote['id'],
      'universityId': remote['university_id'],
      'facultyId': remote['faculty_id'],
      'code': remote['code'] ?? '',
      'name': remote['name'] ?? '',
      'nameAr': remote['name_ar'],
      'creditHours': _double(remote['credit_hours']) ?? 3,
      'semester': remote['semester'],
      'academicYear': remote['academic_year'],
      'instructorName': remote['instructor_name'],
      'createdBy': remote['created_by'],
      'createdAt': _requiredMillis(remote['created_at']),
      'updatedAt': _requiredMillis(remote['updated_at']),
      'serverUpdatedAt': _millis(remote['server_updated_at']),
      'isDeleted': remote['is_deleted'] ?? false,
    },
  );
}

SyncEntityAdapter _enrollmentsAdapter(AppDatabase db) {
  return SyncEntityAdapter(
    entityType: 'enrollments',
    readLocal: (id) async {
      final row = await (db.select(
        db.localEnrollments,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      return row?.toJson();
    },
    writeLocal: (json) async {
      await db
          .into(db.localEnrollments)
          .insertOnConflictUpdate(
            LocalEnrollment.fromJson(json).toCompanion(false),
          );
    },
    normalizeRemote: (remote) => <String, dynamic>{
      'id': remote['id'],
      'userId': remote['user_id'],
      'courseId': remote['course_id'],
      'universityId': remote['university_id'],
      'colorHex': remote['color_hex'] ?? '#7C3AED',
      'status': remote['status'] ?? 'active',
      'createdAt': _requiredMillis(remote['created_at']),
      'updatedAt': _requiredMillis(remote['updated_at']),
      'serverUpdatedAt': _millis(remote['server_updated_at']),
      'isDeleted': remote['is_deleted'] ?? false,
    },
  );
}

SyncEntityAdapter _schedulesAdapter(AppDatabase db) {
  return SyncEntityAdapter(
    entityType: 'schedules',
    readLocal: (id) async {
      final row = await (db.select(
        db.localSchedules,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      return row?.toJson();
    },
    writeLocal: (json) async {
      await db
          .into(db.localSchedules)
          .insertOnConflictUpdate(
            LocalSchedule.fromJson(json).toCompanion(false),
          );
    },
    normalizeRemote: (remote) => <String, dynamic>{
      'id': remote['id'],
      'userId': remote['user_id'],
      'courseId': remote['course_id'],
      'universityId': remote['university_id'],
      'dayOfWeek': _int(remote['day_of_week']) ?? 0,
      'startTime': remote['start_time'] ?? '00:00:00',
      'endTime': remote['end_time'] ?? '00:00:00',
      'location': remote['location'],
      'sessionType': remote['session_type'] ?? 'lecture',
      'fieldTimestampsJson': _jsonString(remote['field_timestamps'], '{}'),
      'createdAt': _requiredMillis(remote['created_at']),
      'updatedAt': _requiredMillis(remote['updated_at']),
      'serverUpdatedAt': _millis(remote['server_updated_at']),
      'isDeleted': remote['is_deleted'] ?? false,
    },
  );
}

SyncEntityAdapter _assignmentsAdapter(AppDatabase db) {
  return SyncEntityAdapter(
    entityType: 'assignments',
    readLocal: (id) async {
      final row = await (db.select(
        db.localAssignments,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      return row?.toJson();
    },
    writeLocal: (json) async {
      await db
          .into(db.localAssignments)
          .insertOnConflictUpdate(
            LocalAssignment.fromJson(json).toCompanion(false),
          );
    },
    normalizeRemote: (remote) => <String, dynamic>{
      'id': remote['id'],
      'userId': remote['user_id'],
      'courseId': remote['course_id'],
      'universityId': remote['university_id'],
      'title': remote['title'] ?? '',
      'description': remote['description'],
      'dueAt': _requiredMillis(remote['due_at']),
      'priority': remote['priority'] ?? 'medium',
      'weightPercent': _double(remote['weight_percent']),
      'estimatedMinutes': _int(remote['estimated_minutes']),
      'fieldTimestampsJson': _jsonString(remote['field_timestamps'], '{}'),
      'createdAt': _requiredMillis(remote['created_at']),
      'updatedAt': _requiredMillis(remote['updated_at']),
      'serverUpdatedAt': _millis(remote['server_updated_at']),
      'isDeleted': remote['is_deleted'] ?? false,
    },
  );
}

SyncEntityAdapter _examsAdapter(AppDatabase db) {
  return SyncEntityAdapter(
    entityType: 'exams',
    readLocal: (id) async {
      final row = await (db.select(
        db.localExams,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      return row?.toJson();
    },
    writeLocal: (json) async {
      await db
          .into(db.localExams)
          .insertOnConflictUpdate(LocalExam.fromJson(json).toCompanion(false));
    },
    normalizeRemote: (remote) => <String, dynamic>{
      'id': remote['id'],
      'userId': remote['user_id'],
      'courseId': remote['course_id'],
      'universityId': remote['university_id'],
      'title': remote['title'] ?? '',
      'examType': remote['exam_type'] ?? 'midterm',
      'examAt': _requiredMillis(remote['exam_at']),
      'durationMinutes': _int(remote['duration_minutes']) ?? 60,
      'location': remote['location'],
      'seatNumber': remote['seat_number'],
      'syllabusNotes': remote['syllabus_notes'],
      'fieldTimestampsJson': _jsonString(remote['field_timestamps'], '{}'),
      'createdAt': _requiredMillis(remote['created_at']),
      'updatedAt': _requiredMillis(remote['updated_at']),
      'serverUpdatedAt': _millis(remote['server_updated_at']),
      'isDeleted': remote['is_deleted'] ?? false,
    },
  );
}

SyncEntityAdapter _taskStatusAdapter(AppDatabase db) {
  return SyncEntityAdapter(
    entityType: 'task_status',
    readLocal: (id) async {
      final row = await (db.select(
        db.localTaskStatuses,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      return row?.toJson();
    },
    writeLocal: (json) async {
      await db
          .into(db.localTaskStatuses)
          .insertOnConflictUpdate(
            LocalTaskStatus.fromJson(json).toCompanion(false),
          );
    },
    normalizeRemote: (remote) => <String, dynamic>{
      'id': remote['id'],
      'userId': remote['user_id'],
      'taskKind': remote['task_kind'] ?? 'assignment',
      'taskId': remote['task_id'] ?? '',
      'status': remote['status'] ?? 'todo',
      'progressPercent': _int(remote['progress_percent']) ?? 0,
      'completedAt': _millis(remote['completed_at']),
      'updatedAt': _requiredMillis(remote['updated_at']),
      'serverUpdatedAt': _millis(remote['server_updated_at']),
      'isDeleted': remote['is_deleted'] ?? false,
    },
  );
}

int? _int(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value.toString());
}

double? _double(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is double) {
    return value;
  }
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse(value.toString());
}

int _requiredMillis(Object? value) => _millis(value) ?? 0;

int? _millis(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is DateTime) {
    return value.toUtc().millisecondsSinceEpoch;
  }
  if (value is String) {
    return DateTime.tryParse(value)?.toUtc().millisecondsSinceEpoch ?? 0;
  }
  return null;
}

String _jsonString(Object? value, String fallback) {
  if (value == null) {
    return fallback;
  }
  if (value is String) {
    return value;
  }
  return jsonEncode(value);
}
