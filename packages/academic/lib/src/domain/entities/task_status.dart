import 'package:meta/meta.dart';

import 'assignment.dart';
import 'exam.dart';

/// Which table a [`TaskStatusEntry`] points at (`task_kind` enum).
enum TaskKind {
  assignment('assignment'),
  exam('exam');

  const TaskKind(this.wireName);

  final String wireName;

  static TaskKind fromWire(String? value) {
    return TaskKind.values.firstWhere(
      (kind) => kind.wireName == value,
      orElse: () => TaskKind.assignment,
    );
  }
}

/// Progress state mirrors the PostgreSQL `task_status_enum` enum.
enum TaskState {
  todo('todo'),
  inProgress('in_progress'),
  completed('completed'),
  overdue('overdue');

  const TaskState(this.wireName);

  final String wireName;

  static TaskState fromWire(String? value) {
    return TaskState.values.firstWhere(
      (state) => state.wireName == value,
      orElse: () => TaskState.todo,
    );
  }

  bool get isDone => this == TaskState.completed;
}

/// Per-task progress record (`task_status` table).
@immutable
class TaskStatusEntry {
  const TaskStatusEntry({
    required this.id,
    required this.userId,
    required this.taskKind,
    required this.taskId,
    this.state = TaskState.todo,
    this.progressPercent = 0,
    this.completedAt,
  });

  final String id;
  final String userId;
  final TaskKind taskKind;
  final String taskId;
  final TaskState state;
  final int progressPercent;
  final DateTime? completedAt;

  bool get isCompleted => state.isDone;

  TaskStatusEntry copyWith({
    TaskState? state,
    int? progressPercent,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) {
    final nextState = state ?? this.state;
    final nextProgress = progressPercent ??
        (nextState.isDone ? 100 : this.progressPercent);
    return TaskStatusEntry(
      id: id,
      userId: userId,
      taskKind: taskKind,
      taskId: taskId,
      state: nextState,
      progressPercent: nextProgress.clamp(0, 100),
      completedAt: clearCompletedAt
          ? null
          : (completedAt ??
              (nextState.isDone ? DateTime.now().toUtc() : this.completedAt)),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is TaskStatusEntry && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// An assignment/exam joined with its progress record, ready for list UIs.
@immutable
class TrackedTask<T> {
  const TrackedTask({
    required this.task,
    required this.status,
    this.courseName,
    this.courseColorHex,
  });

  final T task;
  final TaskStatusEntry status;
  final String? courseName;
  final String? courseColorHex;

  bool get isCompleted => status.isCompleted;

  int get progressPercent => status.progressPercent;

  String get id => status.taskId;
}

typedef TrackedAssignment = TrackedTask<Assignment>;
typedef TrackedExam = TrackedTask<Exam>;
