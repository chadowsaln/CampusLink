import 'package:meta/meta.dart';

import '../entities/schedule_slot.dart';
import 'detect_schedule_conflicts.dart';

/// The next class occurrence resolved to a concrete local date-time.
@immutable
class UpcomingSession {
  const UpcomingSession({
    required this.slot,
    required this.startsAt,
    required this.endsAt,
  });

  final ScheduleSlot slot;
  final DateTime startsAt;
  final DateTime endsAt;

  Duration timeUntil(DateTime now) => startsAt.difference(now);

  bool isWithin(DateTime now, Duration window) =>
      startsAt.difference(now) <= window;
}

/// Finds the next lecture/lab for the "next class" dashboard card.
class FindNextSession {
  const FindNextSession();

  UpcomingSession? call({
    required Iterable<ScheduleSlot> slots,
    required DateTime now,
    Duration lookAhead = const Duration(days: 7),
  }) {
    final local = now.toLocal();
    UpcomingSession? best;

    for (final slot in slots) {
      for (var offset = 0; offset <= lookAhead.inDays; offset++) {
        final day = DateTime(local.year, local.month, local.day)
            .add(Duration(days: offset));
        if (day.weekday != slot.dayOfWeek) {
          continue;
        }
        final startsAt = DateTime(
          day.year,
          day.month,
          day.day,
        ).add(Duration(minutes: slot.startMinute));
        final endsAt = startsAt.add(Duration(minutes: slot.endMinute - slot.startMinute));
        if (!endsAt.isAfter(local)) {
          continue;
        }
        if (best == null || startsAt.isBefore(best.startsAt)) {
          best = UpcomingSession(slot: slot, startsAt: startsAt, endsAt: endsAt);
        }
        break;
      }
    }

    return best;
  }
}

/// Slots that occur on [now]'s weekday, ordered by start time.
List<ScheduleSlot> todaySlots(Iterable<ScheduleSlot> slots, DateTime now) {
  final weekday = now.toLocal().weekday;
  return sortSlotsByTime(slots.where((slot) => slot.dayOfWeek == weekday));
}
