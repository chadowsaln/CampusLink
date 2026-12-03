import 'package:meta/meta.dart';

/// Assignment priority mirrors the PostgreSQL `priority_level` enum.
enum AssignmentPriority {
  low('low'),
  medium('medium'),
  high('high'),
  urgent('urgent');

  const AssignmentPriority(this.wireName);

  final String wireName;

  static AssignmentPriority fromWire(String? value) {
    return AssignmentPriority.values.firstWhere(
      (priority) => priority.wireName == value,
      orElse: () => AssignmentPriority.medium,
    );
  }
}

/// A graded task with a deadline (`assignments` table).
@immutable
class Assignment {
  const Assignment({
    required this.id,
    required this.userId,
    required this.universityId,
    required this.title,
    required this.dueAt,
    this.courseId,
    this.description,
    this.priority = AssignmentPriority.medium,
    this.weightPercent,
    this.estimatedMinutes,
    this.fieldTimestamps = const <String, DateTime>{},
  });

  final String id;
  final String userId;
  final String universityId;
  final String title;

  /// Always stored in UTC.
  final DateTime dueAt;

  final String? courseId;
  final String? description;
  final AssignmentPriority priority;

  /// Contribution to the final course grade, `0..100`.
  final double? weightPercent;

  /// Student's own effort estimate in minutes.
  final int? estimatedMinutes;

  final Map<String, DateTime> fieldTimestamps;

  bool isOverdue(DateTime now) => dueAt.isBefore(now);

  /// Whole days remaining until [dueAt] (negative when overdue).
  int daysRemaining(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(dueAt.toLocal().year, dueAt.toLocal().month,
        dueAt.toLocal().day);
    return dueDay.difference(today).inDays;
  }

  Assignment copyWith({
    String? title,
    String? description,
    bool clearDescription = false,
    String? courseId,
    bool clearCourseId = false,
    DateTime? dueAt,
    AssignmentPriority? priority,
    double? weightPercent,
    bool clearWeightPercent = false,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    Map<String, DateTime>? fieldTimestamps,
  }) {
    return Assignment(
      id: id,
      userId: userId,
      universityId: universityId,
      title: title ?? this.title,
      dueAt: dueAt ?? this.dueAt,
      courseId: clearCourseId ? null : (courseId ?? this.courseId),
      description:
          clearDescription ? null : (description ?? this.description),
      priority: priority ?? this.priority,
      weightPercent:
          clearWeightPercent ? null : (weightPercent ?? this.weightPercent),
      estimatedMinutes:
          clearEstimatedMinutes ? null : (estimatedMinutes ?? this.estimatedMinutes),
      fieldTimestamps: fieldTimestamps ?? this.fieldTimestamps,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Assignment && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
