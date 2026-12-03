import 'package:campuslink_core/campuslink_core.dart';

import '../entities/assignment.dart';
import '../entities/course.dart';
import '../entities/exam.dart';
import '../entities/institution.dart';
import '../entities/schedule_slot.dart';
import '../entities/task_status.dart';

/// The academic data contract.
///
/// Reads are always Drift streams (the single source of truth for the UI) and
/// writes are optimistic: they update Drift and enqueue an outbox mutation for
/// the background sync engine.
abstract interface class AcademicRepository {
  // ── Institutions ──────────────────────────────────────────────────────────

  /// Cached universities/schools, filtered locally by [query].
  Stream<List<University>> watchUniversities({String query = ''});

  Stream<List<Faculty>> watchFaculties(String universityId);

  /// Pulls the institution catalogue from Supabase into Drift.
  Future<Result<void>> refreshInstitutions();

  // ── Courses & enrollments ─────────────────────────────────────────────────

  Stream<List<CourseRegistration>> watchRegistrations(String userId);

  /// Search the current university's course catalogue (local cache).
  Stream<List<Course>> watchCatalogue({
    required String universityId,
    String query = '',
  });

  Future<Result<void>> refreshCatalogue(String universityId);

  Future<Result<void>> enroll({
    required String userId,
    required Course course,
    String colorHex = Course.defaultColorHex,
  });

  Future<Result<void>> updateEnrollmentColor({
    required String enrollmentId,
    required String colorHex,
  });

  Future<Result<void>> updateEnrollmentStatus({
    required String enrollmentId,
    required EnrollmentStatus status,
  });

  /// Adds a private course that is not in the official catalogue yet.
  Future<Result<Course>> createCustomCourse({
    required String userId,
    required String universityId,
    required String name,
    required String code,
    String? facultyId,
    double creditHours = 3,
  });

  // ── Weekly schedule ───────────────────────────────────────────────────────

  Stream<List<ScheduleSlot>> watchSchedule(String userId);

  Future<Result<void>> saveScheduleSlot(ScheduleSlot slot, {bool isNew = true});

  Future<Result<void>> deleteScheduleSlot(String slotId);

  // ── Assignments ───────────────────────────────────────────────────────────

  Stream<List<Assignment>> watchAssignments(String userId);

  Future<Result<void>> saveAssignment(Assignment assignment,
      {bool isNew = true});

  Future<Result<void>> deleteAssignment(String assignmentId);

  // ── Exams ─────────────────────────────────────────────────────────────────

  Stream<List<Exam>> watchExams(String userId);

  Future<Result<void>> saveExam(Exam exam, {bool isNew = true});

  Future<Result<void>> deleteExam(String examId);

  // ── Progress ──────────────────────────────────────────────────────────────

  Stream<List<TaskStatusEntry>> watchTaskStatuses(String userId);

  Future<Result<void>> setTaskStatus({
    required String userId,
    required TaskKind taskKind,
    required String taskId,
    required TaskState state,
    int? progressPercent,
  });

  /// Pushes queued mutations when connectivity is available.
  Future<void> syncNow();
}
