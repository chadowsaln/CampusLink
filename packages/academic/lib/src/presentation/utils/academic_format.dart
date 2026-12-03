import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/schedule_slot.dart';
import '../l10n/academic_strings.dart';

/// Shared date/time formatting for the academic screens.
String formatDayMonth(BuildContext context, DateTime dateTime) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return DateFormat.MMMEd(locale).format(dateTime.toLocal());
}

String formatFullDate(BuildContext context, DateTime dateTime) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return DateFormat.yMMMEd(locale).format(dateTime.toLocal());
}

String formatClock(DateTime dateTime) {
  final local = dateTime.toLocal();
  return ScheduleSlot.formatMinuteOfDay(local.hour * 60 + local.minute);
}

/// "Today", "Tomorrow", "In 3 days" or "2 days overdue".
String relativeDueLabel(
  AcademicStrings strings,
  DateTime dueAt, {
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final local = dueAt.toLocal();
  final dueDay = DateTime(local.year, local.month, local.day);
  final days = dueDay.difference(today).inDays;

  if (days < 0) {
    final count = days.abs();
    return strings.isArabic ? 'متأخر $count يوم' : '$count day(s) overdue';
  }
  if (days == 0) {
    return strings.dueToday;
  }
  if (days == 1) {
    return strings.dueTomorrow;
  }
  return strings.isArabic
      ? '${strings.dueInDays} $days ${strings.days}'
      : '${strings.dueInDays} $days ${strings.days}';
}

/// "2h 15m" / "3d 4h" style countdown for the next-class card.
String countdownLabel(Duration duration, AcademicStrings strings) {
  if (duration.isNegative) {
    return strings.isArabic ? 'الآن' : 'Now';
  }
  final days = duration.inDays;
  final hours = duration.inHours % 24;
  final minutes = duration.inMinutes % 60;
  if (days > 0) {
    return strings.isArabic ? '$days ي $hours س' : '${days}d ${hours}h';
  }
  if (hours > 0) {
    return strings.isArabic ? '$hours س $minutes د' : '${hours}h ${minutes}m';
  }
  return strings.isArabic ? '$minutes د' : '${minutes}m';
}

String formatRange(int startMinute, int endMinute) =>
    '${ScheduleSlot.formatMinuteOfDay(startMinute)} – '
    '${ScheduleSlot.formatMinuteOfDay(endMinute)}';
