import '../entities/assignment.dart';
import '../entities/course.dart';
import '../entities/exam.dart';
import '../entities/task_status.dart';

/// Combines tasks with their progress records and course metadata for the UI.
///
/// Keeping this in the domain layer means the "overdue" rule (a task whose
/// deadline passed but is not completed) is applied identically everywhere,
/// including while completely offline.
class BuildTrackedTasks {
  const BuildTrackedTasks();

  List<TrackedAssignment> assignments({
    required Iterable<Assignment> assignments,
    required Iterable<TaskStatusEntry> statuses,
    required Iterable<CourseRegistration> registrations,
    required DateTime now,
  }) {
    final statusByTask = _index(statuses, TaskKind.assignment);
    final courses = _courseIndex(registrations);
    final result = <TrackedAssignment>[];

    for (final assignment in assignments) {
      final registration = assignment.courseId == null
          ? null
          : courses[assignment.courseId];
      result.add(
        TrackedAssignment(
          task: assignment,
          status: _effectiveStatus(
            status: statusByTask[assignment.id],
            userId: assignment.userId,
            taskId: assignment.id,
            kind: TaskKind.assignment,
            isOverdue: !assignment.dueAt.isAfter(now),
          ),
          courseName: registration?.course.name,
          courseColorHex: registration?.colorHex,
        ),
      );
    }

    result.sort((a, b) {
      final aDone = a.status.isCompleted ? 1 : 0;
      final bDone = b.status.isCompleted ? 1 : 0;
      if (aDone != bDone) {
        return aDone - bDone;
      }
      return a.task.dueAt.compareTo(b.task.dueAt);
    });
    return result;
  }

  List<TrackedExam> exams({
    required Iterable<Exam> exams,
    required Iterable<TaskStatusEntry> statuses,
    required Iterable<CourseRegistration> registrations,
    required DateTime now,
  }) {
    final statusByTask = _index(statuses, TaskKind.exam);
    final courses = _courseIndex(registrations);
    final result = <TrackedExam>[];

    for (final exam in exams) {
      final registration =
          exam.courseId == null ? null : courses[exam.courseId];
      result.add(
        TrackedExam(
          task: exam,
          status: _effectiveStatus(
            status: statusByTask[exam.id],
            userId: exam.userId,
            taskId: exam.id,
            kind: TaskKind.exam,
            isOverdue: exam.isPast(now),
          ),
          courseName: registration?.course.name,
          courseColorHex: registration?.colorHex,
        ),
      );
    }

    result.sort((a, b) => a.task.examAt.compareTo(b.task.examAt));
    return result;
  }

  Map<String, TaskStatusEntry> _index(
    Iterable<TaskStatusEntry> statuses,
    TaskKind kind,
  ) {
    return <String, TaskStatusEntry>{
      for (final status in statuses)
        if (status.taskKind == kind) status.taskId: status,
    };
  }

  Map<String, CourseRegistration> _courseIndex(
    Iterable<CourseRegistration> registrations,
  ) {
    return <String, CourseRegistration>{
      for (final registration in registrations)
        registration.course.id: registration,
    };
  }

  TaskStatusEntry _effectiveStatus({
    required TaskStatusEntry? status,
    required String userId,
    required String taskId,
    required TaskKind kind,
    required bool isOverdue,
  }) {
    if (status != null && status.isCompleted) {
      return status;
    }
    final base = status ??
        TaskStatusEntry(
          id: 'progress-$taskId',
          userId: userId,
          taskKind: kind,
          taskId: taskId,
        );
    if (isOverdue && base.state != TaskState.overdue) {
      return TaskStatusEntry(
        id: base.id,
        userId: base.userId,
        taskKind: base.taskKind,
        taskId: base.taskId,
        state: TaskState.overdue,
        progressPercent: base.progressPercent,
        completedAt: null,
      );
    }
    return base;
  }
}
