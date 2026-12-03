import '../entities/schedule_slot.dart';

/// Pure, offline schedule validator.
///
/// The student's device is the first and only line of defence while offline, so
/// this use case must never touch the network or the database.
class DetectScheduleConflicts {
  const DetectScheduleConflicts();

  /// Returns every clash between [candidate] and the student's other slots.
  ///
  /// A slot never conflicts with itself, which makes the same call valid for
  /// both "create" and "edit" flows.
  List<ScheduleConflict> call(
    ScheduleSlot candidate, {
    required Iterable<ScheduleSlot> existing,
  }) {
    if (!candidate.isValid) {
      return const <ScheduleConflict>[];
    }
    return <ScheduleConflict>[
      for (final slot in existing)
        if (slot.id != candidate.id && slot.overlaps(candidate))
          ScheduleConflict(existing: slot, candidate: candidate),
    ]..sort((a, b) => a.existing.startMinute.compareTo(b.existing.startMinute));
  }

  /// True when [candidate] can be saved without clashing with anything else.
  bool isConflictFree(
    ScheduleSlot candidate, {
    required Iterable<ScheduleSlot> existing,
  }) =>
      call(candidate, existing: existing).isEmpty;
}

/// Orders slots for a single day: start time first, then end time.
List<ScheduleSlot> sortSlotsByTime(Iterable<ScheduleSlot> slots) {
  final sorted = slots.toList()
    ..sort((a, b) {
      final byStart = a.startMinute.compareTo(b.startMinute);
      if (byStart != 0) {
        return byStart;
      }
      return a.endMinute.compareTo(b.endMinute);
    });
  return sorted;
}

/// Groups slots by ISO-8601 weekday (`1..7`).
Map<int, List<ScheduleSlot>> groupSlotsByDay(Iterable<ScheduleSlot> slots) {
  final grouped = <int, List<ScheduleSlot>>{};
  for (final slot in slots) {
    grouped.putIfAbsent(slot.dayOfWeek, () => <ScheduleSlot>[]).add(slot);
  }
  for (final entry in grouped.entries) {
    grouped[entry.key] = sortSlotsByTime(entry.value);
  }
  return grouped;
}
