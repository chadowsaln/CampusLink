import 'dart:async';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/academic_student.dart';
import '../../domain/entities/assignment.dart';
import '../../domain/entities/course.dart';
import '../../domain/entities/exam.dart';
import '../../domain/entities/institution.dart';
import '../../domain/entities/schedule_slot.dart';
import '../../domain/entities/task_status.dart';
import '../../domain/repositories/academic_repository.dart';
import '../../domain/usecases/build_tracked_tasks.dart';
import '../../domain/usecases/calculate_progress.dart';
import '../../domain/usecases/detect_schedule_conflicts.dart';
import '../../domain/usecases/find_next_session.dart';
import '../models/agenda_entry.dart';

/// The app shell overrides this provider with a `DriftAcademicRepository`.
final Provider<AcademicRepository> academicRepositoryProvider =
    Provider<AcademicRepository>((ref) {
  throw UnimplementedError(
    'Override academicRepositoryProvider with a DriftAcademicRepository '
    'before rendering academic screens.',
  );
});

/// The signed-in student, mapped from the local profile by the app shell.
final Provider<AcademicStudent?> academicStudentProvider =
    Provider<AcademicStudent?>((ref) => null);

String _studentIdOf(Ref ref) => ref.watch(academicStudentProvider)?.id ?? '';

Stream<List<T>> _empty<T>() => Stream<List<T>>.value(const <T>[]);

// ── Institutions ────────────────────────────────────────────────────────────

final StreamProvider<List<University>> universitiesProvider =
    StreamProvider<List<University>>((ref) {
  return ref.watch(academicRepositoryProvider).watchUniversities();
});

final StreamProviderFamily<List<University>, String> universitiesSearchProvider =
    StreamProvider.family<List<University>, String>((ref, query) {
  return ref
      .watch(academicRepositoryProvider)
      .watchUniversities(query: query);
});

final StreamProviderFamily<List<Faculty>, String> facultiesProvider =
    StreamProvider.family<List<Faculty>, String>((ref, universityId) {
  if (universityId.isEmpty) {
    return _empty<Faculty>();
  }
  return ref.watch(academicRepositoryProvider).watchFaculties(universityId);
});

// ── Courses ─────────────────────────────────────────────────────────────────

final StreamProvider<List<CourseRegistration>> registrationsProvider =
    StreamProvider<List<CourseRegistration>>((ref) {
  final studentId = _studentIdOf(ref);
  if (studentId.isEmpty) {
    return _empty<CourseRegistration>();
  }
  return ref.watch(academicRepositoryProvider).watchRegistrations(studentId);
});

final StreamProviderFamily<List<Course>, ({String universityId, String query})>
    catalogueProvider = StreamProvider.family<List<Course>,
        ({String universityId, String query})>((ref, args) {
  if (args.universityId.isEmpty) {
    return _empty<Course>();
  }
  return ref.watch(academicRepositoryProvider).watchCatalogue(
        universityId: args.universityId,
        query: args.query,
      );
});

/// Active course registrations keyed by course id (for tiles/labels).
final Provider<Map<String, CourseRegistration>> registrationsByIdProvider =
    Provider<Map<String, CourseRegistration>>((ref) {
  final registrations = ref.watch(registrationsProvider).valueOrNull ??
      const <CourseRegistration>[];
  return <String, CourseRegistration>{
    for (final registration in registrations)
      registration.course.id: registration,
  };
});

// ── Schedule ────────────────────────────────────────────────────────────────

final StreamProvider<List<ScheduleSlot>> scheduleProvider =
    StreamProvider<List<ScheduleSlot>>((ref) {
  final studentId = _studentIdOf(ref);
  if (studentId.isEmpty) {
    return _empty<ScheduleSlot>();
  }
  return ref.watch(academicRepositoryProvider).watchSchedule(studentId);
});

final Provider<Map<int, List<ScheduleSlot>>> scheduleByDayProvider =
    Provider<Map<int, List<ScheduleSlot>>>((ref) {
  final slots = ref.watch(scheduleProvider).valueOrNull ?? const <ScheduleSlot>[];
  return groupSlotsByDay(slots);
});

final Provider<List<AgendaEntry>> todayAgendaProvider =
    Provider<List<AgendaEntry>>((ref) {
  final slots = ref.watch(scheduleProvider).valueOrNull ?? const <ScheduleSlot>[];
  final registrations = ref.watch(registrationsByIdProvider);
  final now = DateTime.now();
  return <AgendaEntry>[
    for (final slot in todaySlots(slots, now))
      AgendaEntry(slot: slot, registration: registrations[slot.courseId]),
  ];
});

final Provider<UpcomingClass?> nextClassProvider =
    Provider<UpcomingClass?>((ref) {
  final slots = ref.watch(scheduleProvider).valueOrNull ?? const <ScheduleSlot>[];
  final registrations = ref.watch(registrationsByIdProvider);
  final session = const FindNextSession().call(
    slots: slots,
    now: DateTime.now(),
    lookAhead: const Duration(days: 7),
  );
  if (session == null) {
    return null;
  }
  return UpcomingClass(
    session: session,
    registration: registrations[session.slot.courseId],
  );
});

/// Atomic "save this slot" validation result used by the editor.
final ProviderFamily<List<ScheduleConflict>, ScheduleSlot>
    scheduleConflictsProvider =
    Provider.family<List<ScheduleConflict>, ScheduleSlot>((ref, candidate) {
  final slots = ref.watch(scheduleProvider).valueOrNull ?? const <ScheduleSlot>[];
  return const DetectScheduleConflicts()(candidate, existing: slots);
});

// ── Assignments & exams ─────────────────────────────────────────────────────

final StreamProvider<List<Assignment>> assignmentsProvider =
    StreamProvider<List<Assignment>>((ref) {
  final studentId = _studentIdOf(ref);
  if (studentId.isEmpty) {
    return _empty<Assignment>();
  }
  return ref.watch(academicRepositoryProvider).watchAssignments(studentId);
});

final StreamProvider<List<Exam>> examsProvider =
    StreamProvider<List<Exam>>((ref) {
  final studentId = _studentIdOf(ref);
  if (studentId.isEmpty) {
    return _empty<Exam>();
  }
  return ref.watch(academicRepositoryProvider).watchExams(studentId);
});

final StreamProvider<List<TaskStatusEntry>> taskStatusesProvider =
    StreamProvider<List<TaskStatusEntry>>((ref) {
  final studentId = _studentIdOf(ref);
  if (studentId.isEmpty) {
    return _empty<TaskStatusEntry>();
  }
  return ref.watch(academicRepositoryProvider).watchTaskStatuses(studentId);
});

final Provider<AsyncValue<List<TrackedAssignment>>> trackedAssignmentsProvider =
    Provider<AsyncValue<List<TrackedAssignment>>>((ref) {
  return _combine3<Assignment, TaskStatusEntry, List<CourseRegistration>,
      List<TrackedAssignment>>(
    ref.watch(assignmentsProvider),
    ref.watch(taskStatusesProvider),
    ref.watch(registrationsProvider),
    (assignments, statuses, registrations) => const BuildTrackedTasks()
        .assignments(
      assignments: assignments,
      statuses: statuses,
      registrations: registrations,
      now: DateTime.now(),
    ),
  );
});

final Provider<AsyncValue<List<TrackedExam>>> trackedExamsProvider =
    Provider<AsyncValue<List<TrackedExam>>>((ref) {
  return _combine3<Exam, TaskStatusEntry, List<CourseRegistration>,
      List<TrackedExam>>(
    ref.watch(examsProvider),
    ref.watch(taskStatusesProvider),
    ref.watch(registrationsProvider),
    (exams, statuses, registrations) => const BuildTrackedTasks().exams(
      exams: exams,
      statuses: statuses,
      registrations: registrations,
      now: DateTime.now(),
    ),
  );
});

final Provider<ProgressSummary> progressSummaryProvider =
    Provider<ProgressSummary>((ref) {
  final assignments = ref.watch(trackedAssignmentsProvider).valueOrNull ??
      const <TrackedAssignment>[];
  final exams =
      ref.watch(trackedExamsProvider).valueOrNull ?? const <TrackedExam>[];
  return const CalculateProgress().call(
    <TrackedTask<Object>>[...assignments, ...exams],
    now: DateTime.now(),
  );
});

// ── Mutations ───────────────────────────────────────────────────────────────

/// Command surface for academic screens.
///
/// Each call performs the optimistic Drift write + Outbox enqueue, then asks the
/// sync engine to flush in the background. Failures are returned (never thrown)
/// so screens can render a snackbar and keep the local state intact.
class AcademicActions {
  AcademicActions(this._ref);

  final Ref _ref;

  static const Uuid _uuid = Uuid();

  AcademicRepository get _repository => _ref.read(academicRepositoryProvider);

  AcademicStudent? get _student => _ref.read(academicStudentProvider);

  String? get _universityId => _student?.universityId;

  void _flush() {
    unawaited(_repository.syncNow());
  }

  Future<Result<void>> refreshInstitutions() async {
    final result = await _repository.refreshInstitutions();
    _flush();
    return result;
  }

  Future<Result<void>> refreshCatalogue(String universityId) async {
    final result = await _repository.refreshCatalogue(universityId);
    _flush();
    return result;
  }

  Future<Result<void>> saveSlot(ScheduleSlot slot, {bool isNew = true}) async {
    final result = await _repository.saveScheduleSlot(slot, isNew: isNew);
    _flush();
    return result;
  }

  Future<Result<void>> deleteSlot(String slotId) async {
    final result = await _repository.deleteScheduleSlot(slotId);
    _flush();
    return result;
  }

  /// Creates a slot for the current student, validating conflicts first.
  Future<Result<ScheduleSlot>> createSlot({
    required String courseId,
    required int dayOfWeek,
    required int startMinute,
    required int endMinute,
    String? location,
    SessionType sessionType = SessionType.lecture,
    String? id,
  }) async {
    final student = _student;
    if (student == null) {
      return const Err<ScheduleSlot>(
        AuthFailure('Sign in to edit your schedule.'),
      );
    }
    final universityId = student.universityId;
    if (universityId == null) {
      return const Err<ScheduleSlot>(
        ValidationFailure('Finish onboarding before adding classes.'),
      );
    }
    final slot = ScheduleSlot(
      id: id ?? _uuid.v4(),
      userId: student.id,
      courseId: courseId,
      universityId: universityId,
      dayOfWeek: dayOfWeek,
      startMinute: startMinute,
      endMinute: endMinute,
      location: location,
      sessionType: sessionType,
    );
    final conflicts = const DetectScheduleConflicts()(
      slot,
      existing: _ref.read(scheduleProvider).valueOrNull ?? const <ScheduleSlot>[],
    );
    if (conflicts.isNotEmpty) {
      return Err<ScheduleSlot>(
        ValidationFailure(
          'This slot overlaps ${conflicts.length} other class(es).',
          code: 'schedule_conflict',
        ),
      );
    }
    final result = await _repository.saveScheduleSlot(slot);
    _flush();
    return result.map((_) => slot);
  }

  Future<Result<void>> saveAssignment(Assignment assignment,
      {bool isNew = true}) async {
    final result = await _repository.saveAssignment(assignment, isNew: isNew);
    _flush();
    return result;
  }

  Future<Result<Assignment>> createAssignment({
    required String title,
    required DateTime dueAt,
    String? courseId,
    String? description,
    AssignmentPriority priority = AssignmentPriority.medium,
    double? weightPercent,
    int? estimatedMinutes,
  }) async {
    final student = _student;
    final universityId = student?.universityId;
    if (student == null || universityId == null) {
      return const Err<Assignment>(
        AuthFailure('Sign in to add assignments.'),
      );
    }
    final assignment = Assignment(
      id: _uuid.v4(),
      userId: student.id,
      universityId: universityId,
      title: title,
      dueAt: dueAt.toUtc(),
      courseId: courseId,
      description: description,
      priority: priority,
      weightPercent: weightPercent,
      estimatedMinutes: estimatedMinutes,
    );
    final result = await _repository.saveAssignment(assignment);
    _flush();
    return result.map((_) => assignment);
  }

  Future<Result<void>> deleteAssignment(String id) async {
    final result = await _repository.deleteAssignment(id);
    _flush();
    return result;
  }

  Future<Result<void>> saveExam(Exam exam, {bool isNew = true}) async {
    final result = await _repository.saveExam(exam, isNew: isNew);
    _flush();
    return result;
  }

  Future<Result<Exam>> createExam({
    required String title,
    required DateTime examAt,
    ExamType examType = ExamType.midterm,
    int durationMinutes = 60,
    String? courseId,
    String? location,
    String? seatNumber,
    String? syllabusNotes,
  }) async {
    final student = _student;
    final universityId = student?.universityId;
    if (student == null || universityId == null) {
      return const Err<Exam>(AuthFailure('Sign in to add exams.'));
    }
    final exam = Exam(
      id: _uuid.v4(),
      userId: student.id,
      universityId: universityId,
      title: title,
      examAt: examAt.toUtc(),
      examType: examType,
      durationMinutes: durationMinutes,
      courseId: courseId,
      location: location,
      seatNumber: seatNumber,
      syllabusNotes: syllabusNotes,
    );
    final result = await _repository.saveExam(exam);
    _flush();
    return result.map((_) => exam);
  }

  Future<Result<void>> deleteExam(String id) async {
    final result = await _repository.deleteExam(id);
    _flush();
    return result;
  }

  Future<Result<void>> setTaskStatus({
    required TaskKind taskKind,
    required String taskId,
    required TaskState state,
    int? progressPercent,
  }) async {
    final student = _student;
    if (student == null) {
      return const Err<void>(AuthFailure('Sign in to update progress.'));
    }
    final result = await _repository.setTaskStatus(
      userId: student.id,
      taskKind: taskKind,
      taskId: taskId,
      state: state,
      progressPercent: progressPercent,
    );
    _flush();
    return result;
  }

  Future<Result<void>> toggleAssignment(TrackedAssignment tracked) {
    final next = tracked.status.isCompleted
        ? TaskState.todo
        : TaskState.completed;
    return setTaskStatus(
      taskKind: TaskKind.assignment,
      taskId: tracked.id,
      state: next,
    );
  }

  Future<Result<void>> enroll(Course course, {String? colorHex}) async {
    final student = _student;
    if (student == null) {
      return const Err<void>(AuthFailure('Sign in to enroll in courses.'));
    }
    final result = await _repository.enroll(
      userId: student.id,
      course: course,
      colorHex: colorHex ?? Course.defaultColorHex,
    );
    _flush();
    return result;
  }

  Future<Result<void>> updateEnrollmentColor(
    String enrollmentId,
    String colorHex,
  ) async {
    final result = await _repository.updateEnrollmentColor(
      enrollmentId: enrollmentId,
      colorHex: colorHex,
    );
    _flush();
    return result;
  }

  Future<Result<void>> updateEnrollmentStatus(
    String enrollmentId,
    EnrollmentStatus status,
  ) async {
    final result = await _repository.updateEnrollmentStatus(
      enrollmentId: enrollmentId,
      status: status,
    );
    _flush();
    return result;
  }

  Future<Result<Course>> createCustomCourse({
    required String name,
    required String code,
    double creditHours = 3,
    String? facultyId,
  }) async {
    final student = _student;
    final universityId = student?.universityId;
    if (student == null || universityId == null) {
      return const Err<Course>(
        AuthFailure('Finish onboarding before adding courses.'),
      );
    }
    final result = await _repository.createCustomCourse(
      userId: student.id,
      universityId: universityId,
      name: name,
      code: code,
      creditHours: creditHours,
      facultyId: facultyId,
    );
    _flush();
    return result;
  }
}

final Provider<AcademicActions> academicActionsProvider =
    Provider<AcademicActions>((ref) => AcademicActions(ref));

// ── AsyncValue helpers ──────────────────────────────────────────────────────

AsyncValue<R> _combine3<A, B, C, R>(
  AsyncValue<A> first,
  AsyncValue<B> second,
  AsyncValue<C> third,
  R Function(A, B, C) combine,
) {
  final error = first.error ?? second.error ?? third.error;
  if (error != null) {
    final stack = first.error != null
        ? first.stackTrace
        : second.error != null
            ? second.stackTrace
            : third.stackTrace;
    return AsyncError<R>(error, stack ?? StackTrace.current);
  }
  if (first is AsyncData<A> && second is AsyncData<B> && third is AsyncData<C>) {
    return AsyncData<R>(combine(first.value, second.value, third.value));
  }
  return const AsyncLoading<R>();
}
