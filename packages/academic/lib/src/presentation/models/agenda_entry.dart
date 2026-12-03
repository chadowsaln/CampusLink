import 'package:meta/meta.dart';

import '../../domain/entities/course.dart';
import '../../domain/entities/schedule_slot.dart';
import '../../domain/usecases/find_next_session.dart';

/// One row of the daily agenda: a schedule slot plus its course details.
@immutable
class AgendaEntry {
  const AgendaEntry({required this.slot, this.registration});

  final ScheduleSlot slot;
  final CourseRegistration? registration;

  String get courseName => registration?.course.name ?? '';
  String get colorHex => registration?.colorHex ?? Course.defaultColorHex;
}

/// The "next class" card model.
@immutable
class UpcomingClass {
  const UpcomingClass({required this.session, this.registration});

  final UpcomingSession session;
  final CourseRegistration? registration;

  String get courseName => registration?.course.name ?? '';
  String get colorHex => registration?.colorHex ?? Course.defaultColorHex;
}
