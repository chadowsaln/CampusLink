import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart'
    show pendingSyncCountProvider, syncStatusProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/task_status.dart';
import '../l10n/academic_strings.dart';
import '../models/agenda_entry.dart';
import '../providers/academic_providers.dart';
import '../utils/academic_format.dart';
import '../widgets/academic_widgets.dart';

/// Student home: next class, today's agenda, completion and upcoming deadlines.
class AcademicDashboardScreen extends ConsumerWidget {
  const AcademicDashboardScreen({this.onOpenTab, super.key});

  /// Optional hook so the host shell can switch tabs from dashboard links.
  final void Function(int index)? onOpenTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
    final student = ref.watch(academicStudentProvider);
    final next = ref.watch(nextClassProvider);
    final agenda = ref.watch(todayAgendaProvider);
    final progress = ref.watch(progressSummaryProvider);
    final assignments = ref.watch(trackedAssignmentsProvider);
    final exams = ref.watch(trackedExamsProvider);
    final connectivity = ref.watch(connectivityStatusProvider);
    final syncStatus = ref.watch(syncStatusProvider);
    final pending = ref.watch(pendingSyncCountProvider);
    final now = DateTime.now();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: () async {
          final universityId = student?.universityId;
          final actions = ref.read(academicActionsProvider);
          if (universityId != null) {
            await actions.refreshCatalogue(universityId);
          }
          await ref.read(academicRepositoryProvider).syncNow();
        },
        child: AcademicPage(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        now.hour < 12 ? strings.goodMorning : strings.goodAfternoon,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              student?.fullName.isNotEmpty == true
                                  ? student!.fullName
                                  : student?.email ?? '',
                              style: theme.textTheme.titleLarge,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (student?.isUniversityVerified == true) ...<Widget>[
                            const SizedBox(width: 6),
                            const Tooltip(
                              message: 'Verified student',
                              child: Icon(
                                Icons.verified_rounded,
                                size: 18,
                                color: CampusColors.success,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                SyncStatusBadge(status: syncStatus, pendingCount: pending),
              ],
            ),
            if (connectivity.valueOrNull == ConnectivityStatus.offline) ...<Widget>[
              const SizedBox(height: 12),
              CampusCard(
                color: CampusColors.warning.withValues(alpha: 0.1),
                borderColor: CampusColors.warning.withValues(alpha: 0.4),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.cloud_off_outlined,
                        size: 18, color: CampusColors.warning),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        strings.offlineBanner,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            SectionHeader(title: strings.nextClass),
            _NextClassCard(upcoming: next, strings: strings),
            const SizedBox(height: 20),
            SectionHeader(
              title: strings.todayAgenda,
              trailing: onOpenTab == null
                  ? null
                  : TextButton(
                      onPressed: () => onOpenTab!(1),
                      child: Text(strings.viewAll),
                    ),
            ),
            if (agenda.isEmpty)
              CampusEmptyState(
                title: strings.noClassesToday,
                icon: Icons.event_available_outlined,
                compact: true,
              )
            else
              CampusCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: <Widget>[
                    for (var index = 0; index < agenda.length; index++) ...<Widget>[
                      _AgendaTile(entry: agenda[index]),
                      if (index != agenda.length - 1)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 20),
            SectionHeader(title: strings.completionRate),
            CampusCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        '${progress.completionPercent}%',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${progress.completed}/${progress.total} ${strings.tasksCompleted}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress.completionPercent / 100,
                      minHeight: 8,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      DueChip(
                        label:
                            '${progress.completedThisWeek} ${strings.thisWeek}',
                      ),
                      DueChip(
                        label: '${progress.remaining} ${strings.tasksRemaining}',
                      ),
                      if (progress.overdue > 0)
                        DueChip(
                          label: '${progress.overdue} ${strings.overdue}',
                          danger: true,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SectionHeader(
              title: strings.assignments,
              trailing: onOpenTab == null
                  ? null
                  : TextButton(
                      onPressed: () => onOpenTab!(2),
                      child: Text(strings.viewAll),
                    ),
            ),
            switch (assignments) {
              AsyncData(value: final tasks) when tasks.isNotEmpty => CampusCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      for (final task in tasks.take(4))
                        _DeadlineRow(task: task),
                    ],
                  ),
                ),
              AsyncData() => CampusEmptyState(
                  title: strings.noAssignments,
                  icon: Icons.assignment_outlined,
                  compact: true,
                ),
              AsyncError() => CampusEmptyState(
                  title: strings.somethingWentWrong,
                  icon: Icons.error_outline,
                  compact: true,
                ),
              _ => const Padding(
                  padding: EdgeInsets.all(16),
                  child: CampusLoadingSkeleton(height: 64),
                ),
            },
            const SizedBox(height: 20),
            SectionHeader(
              title: strings.exams,
              trailing: onOpenTab == null
                  ? null
                  : TextButton(
                      onPressed: () => onOpenTab!(3),
                      child: Text(strings.viewAll),
                    ),
            ),
            switch (exams) {
              AsyncData(value: final items) when items.isNotEmpty => CampusCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      for (final exam in items.take(3))
                        _ExamRow(exam: exam),
                    ],
                  ),
                ),
              AsyncData() => CampusEmptyState(
                  title: strings.noExams,
                  icon: Icons.school_outlined,
                  compact: true,
                ),
              AsyncError() => CampusEmptyState(
                  title: strings.somethingWentWrong,
                  icon: Icons.error_outline,
                  compact: true,
                ),
              _ => const Padding(
                  padding: EdgeInsets.all(16),
                  child: CampusLoadingSkeleton(height: 64),
                ),
            },
          ],
        ),
      ),
    );
  }
}

class _NextClassCard extends StatelessWidget {
  const _NextClassCard({required this.upcoming, required this.strings});

  final UpcomingClass? upcoming;
  final AcademicStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = upcoming;
    if (item == null) {
      return CampusEmptyState(
        title: strings.noUpcomingClass,
        icon: Icons.free_breakfast_outlined,
        compact: true,
      );
    }

    final color = courseColor(item.colorHex);
    final remaining = item.session.timeUntil(DateTime.now());
    return CampusCard(
      borderColor: color.withValues(alpha: 0.5),
      child: Row(
        children: <Widget>[
          Container(
            width: 4,
            height: 64,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.courseName.isNotEmpty
                      ? item.courseName
                      : item.session.slot.sessionType.name,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${strings.weekday(item.session.startsAt.weekday)} · '
                  '${formatRange(item.session.slot.startMinute, item.session.slot.endMinute)}',
                  style: theme.textTheme.bodySmall,
                ),
                if (item.session.slot.location != null &&
                    item.session.slot.location!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    '${strings.location}: ${item.session.slot.location}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                countdownLabel(remaining, strings),
                style: theme.textTheme.titleMedium?.copyWith(color: color),
              ),
              const SizedBox(height: 2),
              Text(formatClock(item.session.startsAt),
                  style: theme.textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _AgendaTile extends StatelessWidget {
  const _AgendaTile({required this.entry});

  final AgendaEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = courseColor(entry.colorHex);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          CourseDot(hex: entry.colorHex, size: 8),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              formatRange(entry.slot.startMinute, entry.slot.endMinute),
              style: theme.textTheme.labelMedium,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.courseName.isNotEmpty
                      ? entry.courseName
                      : entry.slot.sessionType.name,
                  style: theme.textTheme.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (entry.slot.location != null &&
                    entry.slot.location!.isNotEmpty)
                  Text(entry.slot.location!, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              entry.slot.sessionType.name,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeadlineRow extends StatelessWidget {
  const _DeadlineRow({required this.task});

  final TrackedAssignment task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AcademicStrings.of(context);
    final now = DateTime.now();
    final overdue = task.status.state == TaskState.overdue;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          CourseDot(hex: task.courseColorHex ?? '#7C3AED'),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  task.task.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    decoration: task.isCompleted
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (task.courseName != null)
                  Text(task.courseName!, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DueChip(
            label: relativeDueLabel(strings, task.task.dueAt, now: now),
            danger: overdue,
          ),
        ],
      ),
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow({required this.exam});

  final TrackedExam exam;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AcademicStrings.of(context);
    final now = DateTime.now();
    final days = exam.task.daysRemaining(now);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          const Icon(Icons.event_note_outlined, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  exam.task.title,
                  style: theme.textTheme.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${formatFullDate(context, exam.task.examAt)} · '
                  '${formatClock(exam.task.examAt)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DueChip(
            label: relativeDueLabel(strings, exam.task.examAt, now: now),
            danger: days < 0,
            warning: days >= 0 && days <= 2,
          ),
        ],
      ),
    );
  }
}
