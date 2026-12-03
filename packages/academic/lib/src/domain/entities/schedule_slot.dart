import 'package:meta/meta.dart';

/// Lecture kind mirrors the PostgreSQL `session_type_kind` enum.
enum SessionType {
  lecture('lecture'),
  lab('lab'),
  section('section'),
  online('online');

  const SessionType(this.wireName);

  final String wireName;

  static SessionType fromWire(String? value) {
    return SessionType.values.firstWhere(
      (type) => type.wireName == value,
      orElse: () => SessionType.lecture,
    );
  }
}

/// A recurring weekly class slot (`schedules` table).
///
/// Times are stored as minutes from midnight, which is timezone- and
/// DST-independent and keeps the offline conflict detector trivial.
@immutable
class ScheduleSlot {
  const ScheduleSlot({
    required this.id,
    required this.userId,
    required this.courseId,
    required this.universityId,
    required this.dayOfWeek,
    required this.startMinute,
    required this.endMinute,
    this.location,
    this.sessionType = SessionType.lecture,
    this.fieldTimestamps = const <String, DateTime>{},
  });

  final String id;
  final String userId;
  final String courseId;
  final String universityId;

  /// ISO-8601 weekday: 1 = Monday … 7 = Sunday.
  final int dayOfWeek;

  /// Minutes from midnight, `0..1439`.
  final int startMinute;

  /// Minutes from midnight, `0..1440`.
  final int endMinute;

  final String? location;
  final SessionType sessionType;

  /// Per-field timestamps used by field-level last-write-wins conflict
  /// resolution during delta sync.
  final Map<String, DateTime> fieldTimestamps;

  Duration get duration => Duration(minutes: endMinute - startMinute);

  bool get isValid => endMinute > startMinute;

  bool overlaps(ScheduleSlot other) {
    if (dayOfWeek != other.dayOfWeek) {
      return false;
    }
    return startMinute < other.endMinute && other.startMinute < endMinute;
  }

  int overlapMinutes(ScheduleSlot other) {
    if (!overlaps(other)) {
      return 0;
    }
    final start = startMinute > other.startMinute ? startMinute : other.startMinute;
    final end = endMinute < other.endMinute ? endMinute : other.endMinute;
    return end - start;
  }

  ScheduleSlot copyWith({
    String? courseId,
    int? dayOfWeek,
    int? startMinute,
    int? endMinute,
    String? location,
    bool clearLocation = false,
    SessionType? sessionType,
    Map<String, DateTime>? fieldTimestamps,
  }) {
    return ScheduleSlot(
      id: id,
      userId: userId,
      courseId: courseId ?? this.courseId,
      universityId: universityId,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startMinute: startMinute ?? this.startMinute,
      endMinute: endMinute ?? this.endMinute,
      location: clearLocation ? null : (location ?? this.location),
      sessionType: sessionType ?? this.sessionType,
      fieldTimestamps: fieldTimestamps ?? this.fieldTimestamps,
    );
  }

  /// "09:30" style rendering in 24h form.
  String get startLabel => formatMinuteOfDay(startMinute);

  String get endLabel => formatMinuteOfDay(endMinute);

  String get timeRangeLabel => '$startLabel – $endLabel';

  static String formatMinuteOfDay(int minute) {
    final normalized = minute.clamp(0, 1440);
    final hours = (normalized ~/ 60).toString().padLeft(2, '0');
    final minutes = (normalized % 60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  static int minutesOfDay(int hour, int minute) => hour * 60 + minute;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ScheduleSlot && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A clash between an existing slot and a slot the student wants to save.
@immutable
class ScheduleConflict {
  const ScheduleConflict({
    required this.existing,
    required this.candidate,
  });

  final ScheduleSlot existing;
  final ScheduleSlot candidate;

  int get overlapMinutes => existing.overlapMinutes(candidate);

  @override
  String toString() =>
      'ScheduleConflict(day ${existing.dayOfWeek}, '
      '${existing.startLabel}-${existing.endLabel} vs '
      '${candidate.startLabel}-${candidate.endLabel}, '
      '${overlapMinutes}min)';
}
