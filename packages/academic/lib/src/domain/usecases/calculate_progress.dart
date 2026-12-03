import 'package:meta/meta.dart';

import '../entities/task_status.dart';

/// Aggregate completion metrics for the dashboard.
@immutable
class ProgressSummary {
  const ProgressSummary({
    required this.total,
    required this.completed,
    required this.inProgress,
    required this.overdue,
    required this.completedThisWeek,
  });

  const ProgressSummary.empty()
      : total = 0,
        completed = 0,
        inProgress = 0,
        overdue = 0,
        completedThisWeek = 0;

  final int total;
  final int completed;
  final int inProgress;
  final int overdue;
  final int completedThisWeek;

  int get remaining => total - completed;

  /// Completion rate in percent (`0..100`), rounded.
  int get completionPercent {
    if (total == 0) {
      return 0;
    }
    return ((completed / total) * 100).round().clamp(0, 100);
  }
}

/// Computes assignment/exam completion for the dashboard and stats cards.
///
/// This is pure domain logic: callers pass the already joined tasks, so it is
/// trivially unit-testable and works identically offline.
class CalculateProgress {
  const CalculateProgress();

  ProgressSummary call(
    Iterable<TrackedTask<Object>> tasks, {
    required DateTime now,
  }) {
    final weekAgo = now.subtract(const Duration(days: 7));
    var total = 0;
    var completed = 0;
    var inProgress = 0;
    var overdue = 0;
    var completedThisWeek = 0;

    for (final tracked in tasks) {
      total++;
      final status = tracked.status;
      if (status.isCompleted) {
        completed++;
        final completedAt = status.completedAt;
        if (completedAt != null && completedAt.isAfter(weekAgo)) {
          completedThisWeek++;
        }
        continue;
      }
      if (status.state == TaskState.overdue) {
        overdue++;
        continue;
      }
      if (status.state == TaskState.inProgress ||
          status.progressPercent > 0) {
        inProgress++;
      }
    }

    return ProgressSummary(
      total: total,
      completed: completed,
      inProgress: inProgress,
      overdue: overdue,
      completedThisWeek: completedThisWeek,
    );
  }
}
