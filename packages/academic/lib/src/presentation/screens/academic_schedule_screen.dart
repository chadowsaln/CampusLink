import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/course.dart';
import '../../domain/entities/schedule_slot.dart';
import '../l10n/academic_strings.dart';
import '../providers/academic_providers.dart';
import '../utils/academic_format.dart';
import '../widgets/academic_widgets.dart';
import 'schedule_editor_sheet.dart';

/// Weekly grid (tablet/web) and day list (phone) for the student's classes.
class AcademicScheduleScreen extends ConsumerStatefulWidget {
  const AcademicScheduleScreen({super.key});

  @override
  ConsumerState<AcademicScheduleScreen> createState() =>
      _AcademicScheduleScreenState();
}

class _AcademicScheduleScreenState
    extends ConsumerState<AcademicScheduleScreen> {
  bool _weekly = false;
  int _selectedDay = DateTime.now().weekday;

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
    final byDay = ref.watch(scheduleByDayProvider);
    final registrations = ref.watch(registrationsByIdProvider);
    final width = MediaQuery.sizeOf(context).width;
    final isMobile =
        CampusBreakpoints.windowSizeFor(width) == CampusWindowSize.mobile;
    final showGrid = _weekly || !isMobile;
    final hasAny = byDay.values.any((slots) => slots.isNotEmpty);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ScheduleEditorSheet.show(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(strings.addSlot),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    strings.schedule,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (isMobile)
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: <ButtonSegment<bool>>[
                      ButtonSegment<bool>(
                        value: false,
                        label: Text(strings.dailyView),
                        icon: const Icon(Icons.view_day_outlined, size: 16),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text(strings.weeklyView),
                        icon: const Icon(Icons.grid_view_rounded, size: 16),
                      ),
                    ],
                    selected: <bool>{_weekly},
                    onSelectionChanged: (selection) =>
                        setState(() => _weekly = selection.first),
                  ),
              ],
            ),
          ),
          Expanded(
            child: hasAny
                ? (showGrid
                    ? _WeeklyGrid(
                        byDay: byDay,
                        registrations: registrations,
                        isMobile: isMobile,
                        todayWeekday: DateTime.now().weekday,
                      )
                    : _DailyList(
                        byDay: byDay,
                        registrations: registrations,
                        selectedDay: _selectedDay,
                        onDaySelected: (day) =>
                            setState(() => _selectedDay = day),
                      ))
                : AcademicPage(
                    children: <Widget>[
                      CampusEmptyState(
                        title: strings.noSchedule,
                        icon: Icons.calendar_month_outlined,
                        action: CampusButton(
                          label: strings.addSlot,
                          icon: Icons.add_rounded,
                          onPressed: () => ScheduleEditorSheet.show(context),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyGrid extends StatelessWidget {
  const _WeeklyGrid({
    required this.byDay,
    required this.registrations,
    required this.isMobile,
    required this.todayWeekday,
  });

  final Map<int, List<ScheduleSlot>> byDay;
  final Map<String, CourseRegistration> registrations;
  final bool isMobile;
  final int todayWeekday;

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        const columnWidth = 168.0;
        final totalWidth = columnWidth * 7;
        final fitWidth = totalWidth > constraints.maxWidth;
        final grid = SizedBox(
          width: fitWidth ? totalWidth : constraints.maxWidth,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var day = 1; day <= 7; day++)
                Expanded(
                  flex: 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: day == todayWeekday
                                    ? theme.colorScheme.primary
                                        .withValues(alpha: 0.15)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                strings.weekdayShort(day),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: day == todayWeekday
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if ((byDay[day] ?? const <ScheduleSlot>[]).isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              '—',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall,
                            ),
                          )
                        else
                          for (final slot
                              in byDay[day] ?? const <ScheduleSlot>[])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: _SlotTile(
                                slot: slot,
                                registration: registrations[slot.courseId],
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: grid,
          ),
        );
      },
    );
  }
}

class _DailyList extends StatelessWidget {
  const _DailyList({
    required this.byDay,
    required this.registrations,
    required this.selectedDay,
    required this.onDaySelected,
  });

  final Map<int, List<ScheduleSlot>> byDay;
  final Map<String, CourseRegistration> registrations;
  final int selectedDay;
  final ValueChanged<int> onDaySelected;

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
    final slots = byDay[selectedDay] ?? const <ScheduleSlot>[];

    return Column(
      children: <Widget>[
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            itemCount: 7,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final day = index + 1;
              final selected = day == selectedDay;
              return ChoiceChip(
                label: Text(strings.weekdayShort(day)),
                selected: selected,
                onSelected: (_) => onDaySelected(day),
              );
            },
          ),
        ),
        Expanded(
          child: slots.isEmpty
              ? AcademicPage(
                  children: <Widget>[
                    CampusEmptyState(
                      title: strings.noClassesToday,
                      icon: Icons.event_busy_outlined,
                      compact: true,
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: slots.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final slot = slots[index];
                    return _SlotTile(
                      slot: slot,
                      registration: registrations[slot.courseId],
                      large: true,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SlotTile extends ConsumerWidget {
  const _SlotTile({
    required this.slot,
    required this.registration,
    this.large = false,
  });

  final ScheduleSlot slot;
  final CourseRegistration? registration;
  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
    final color = courseColor(registration?.colorHex ?? Course.defaultColorHex);
    final courseName = registration?.course.name ?? '';

    return CampusCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      borderColor: color.withValues(alpha: 0.35),
      onTap: () => ScheduleEditorSheet.show(context, existing: slot),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 3,
            height: large ? 52 : 38,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  formatRange(slot.startMinute, slot.endMinute),
                  style: theme.textTheme.labelSmall?.copyWith(color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  courseName.isNotEmpty ? courseName : slot.sessionType.name,
                  style: large
                      ? theme.textTheme.titleSmall
                      : theme.textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (slot.location != null && slot.location!.isNotEmpty)
                  Text(
                    slot.location!,
                    style: theme.textTheme.labelSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            iconSize: 18,
            tooltip: strings.edit,
            onSelected: (value) async {
              if (value == 'edit') {
                await ScheduleEditorSheet.show(context, existing: slot);
              } else if (value == 'delete') {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(strings.delete),
                    content: Text(courseName),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: Text(strings.cancel),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: Text(strings.delete),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  final result = await ref
                      .read(academicActionsProvider)
                      .deleteSlot(slot.id);
                  if (context.mounted && result.isErr) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(result.failureOrNull!.userMessage)),
                    );
                  }
                }
              }
            },
            itemBuilder: (context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'edit',
                child: Text(strings.edit),
              ),
              PopupMenuItem<String>(
                value: 'delete',
                child: Text(strings.delete),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
