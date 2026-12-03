import 'package:meta/meta.dart';

/// Exam kind mirrors the PostgreSQL `exam_type_kind` enum.
enum ExamType {
  quiz('quiz'),
  midterm('midterm'),
  finalExam('final'),
  practical('practical');

  const ExamType(this.wireName);

  final String wireName;

  static ExamType fromWire(String? value) {
    return ExamType.values.firstWhere(
      (type) => type.wireName == value,
      orElse: () => ExamType.midterm,
    );
  }
}

/// A scheduled exam (`exams` table).
@immutable
class Exam {
  const Exam({
    required this.id,
    required this.userId,
    required this.universityId,
    required this.title,
    required this.examAt,
    this.courseId,
    this.examType = ExamType.midterm,
    this.durationMinutes = 60,
    this.location,
    this.seatNumber,
    this.syllabusNotes,
    this.fieldTimestamps = const <String, DateTime>{},
  });

  final String id;
  final String userId;
  final String universityId;
  final String title;

  /// Always stored in UTC.
  final DateTime examAt;

  final String? courseId;
  final ExamType examType;
  final int durationMinutes;
  final String? location;
  final String? seatNumber;
  final String? syllabusNotes;
  final Map<String, DateTime> fieldTimestamps;

  DateTime get endsAt => examAt.add(Duration(minutes: durationMinutes));

  bool isPast(DateTime now) => endsAt.isBefore(now);

  int daysRemaining(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final local = examAt.toLocal();
    final examDay = DateTime(local.year, local.month, local.day);
    return examDay.difference(today).inDays;
  }

  Exam copyWith({
    String? title,
    String? courseId,
    bool clearCourseId = false,
    DateTime? examAt,
    ExamType? examType,
    int? durationMinutes,
    String? location,
    bool clearLocation = false,
    String? seatNumber,
    bool clearSeatNumber = false,
    String? syllabusNotes,
    bool clearSyllabusNotes = false,
    Map<String, DateTime>? fieldTimestamps,
  }) {
    return Exam(
      id: id,
      userId: userId,
      universityId: universityId,
      title: title ?? this.title,
      examAt: examAt ?? this.examAt,
      courseId: clearCourseId ? null : (courseId ?? this.courseId),
      examType: examType ?? this.examType,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      location: clearLocation ? null : (location ?? this.location),
      seatNumber: clearSeatNumber ? null : (seatNumber ?? this.seatNumber),
      syllabusNotes:
          clearSyllabusNotes ? null : (syllabusNotes ?? this.syllabusNotes),
      fieldTimestamps: fieldTimestamps ?? this.fieldTimestamps,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Exam && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
