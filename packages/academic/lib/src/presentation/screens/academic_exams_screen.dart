import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/exam.dart';
import '../../domain/entities/task_status.dart';
import '../l10n/academic_strings.dart';
import '../providers/academic_providers.dart';
import '../utils/academic_format.dart';
import '../widgets/academic_widgets.dart';
import 'exam_editor_sheet.dart';

/// Upcoming and past exams with CRUD and progress toggles.
class AcademicExamsScreen extends ConsumerStatefulWidget {
  const AcademicExamsScreen({super.key});

  @override
  ConsumerState<AcademicExamsScreen> createState() =>
      _AcademicExamsScreenState();
}

class _AcademicExamsScreenState extends ConsumerState<AcademicExamsScreen> {
  bool _showPast = false;

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final trackedAsync = ref.watch(trackedExamsProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ExamEditorSheet.show(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(strings.add),
      ),
      body: switch (trackedAsync) {
        AsyncData(value: final exams) => _build(strings, exams),
        AsyncError() => AcademicPage(
            children: <Widget>[
              CampusEmptyState(
                title: strings.somethingWentWrong,
                icon: Icons.error_outline,
              ),
            ],
          ),
        _ => AcademicPage(
            children: const <Widget>[
              Padding(
                padding: EdgeInsets.all(16),
                child: CampusLoadingSkeleton(height: 64),
              ),
            ],
          ),
      },
    );
  }

  Widget _build(AcademicStrings strings, List<TrackedExam> exams) {
    final now = DateTime.now();
    final upcoming = exams
        .where((exam) => exam.task.endsAt.isAfter(now) || !exam.isCompleted)
        .toList(growable: false);
    final past = exams
        .where((exam) => exam.task.endsAt.isBefore(now))
        .toList(growable: false);

    final visible = _showPast ? past : upcoming;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  strings.exams,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: <ButtonSegment<bool>>[
                  ButtonSegment<bool>(
                    value: false,
                    label: Text(strings.isArabic ? 'القادمة' : 'Upcoming'),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text(strings.isArabic ? 'السابقة' : 'Past'),
                  ),
                ],
                selected: <bool>{_showPast},
                onSelectionChanged: (selection) =>
                    setState(() => _showPast = selection.first),
              ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? AcademicPage(
                  children: <Widget>[
                    CampusEmptyState(
                      title: strings.noExams,
                      icon: Icons.event_note_outlined,
                      action: CampusButton(
                        label: strings.add,
                        icon: Icons.add_rounded,
                        onPressed: () => ExamEditorSheet.show(context),
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final exam = visible[index];
                    return _ExamTile(
                      exam: exam,
                      onToggle: () => ref
                          .read(academicActionsProvider)
                          .setTaskStatus(
                            taskKind: TaskKind.exam,
                            taskId: exam.id,
                            state: exam.isCompleted
                                ? TaskState.todo
                                : TaskState.completed,
                          ),
                      onEdit: () =>
                          ExamEditorSheet.show(context, existing: exam.task),
                      onDelete: () async {
                        final result = await ref
                            .read(academicActionsProvider)
                            .deleteExam(exam.id);
                        if (context.mounted && result.isErr) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(result.failureOrNull!.userMessage),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ExamTile extends StatelessWidget {
  const _ExamTile({
    required this.exam,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final TrackedExam exam;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AcademicStrings.of(context);
    final now = DateTime.now();
    final days = exam.task.daysRemaining(now);
    final danger = days < 0 && !exam.isCompleted;
    final warning = days >= 0 && days <= 2 && !exam.isCompleted;

    return CampusCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      onTap: onEdit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Checkbox(
            value: exam.isCompleted,
            onChanged: (_) => onToggle(),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  exam.task.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    decoration: exam.isCompleted
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${strings.weekday(exam.task.examAt.toLocal().weekday)} · '
                  '${formatClock(exam.task.examAt)} · '
                  '${exam.task.durationMinutes} ${strings.isArabic ? 'د' : 'min'}',
                  style: theme.textTheme.bodySmall,
                ),
                if (exam.courseName != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(exam.courseName!, style: theme.textTheme.bodySmall),
                ],
                if (exam.task.location != null &&
                    exam.task.location!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    '${strings.location}: ${exam.task.location}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              DueChip(
                label: relativeDueLabel(strings, exam.task.examAt, now: now),
                danger: danger,
                warning: warning,
              ),
              PopupMenuButton<String>(
                iconSize: 18,
                onSelected: (value) {
                  if (value == 'edit') {
                    onEdit();
                  } else if (value == 'delete') {
                    onDelete();
                  }
                },
                itemBuilder: (context) => <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                      value: 'edit', child: Text(strings.edit)),
                  PopupMenuItem<String>(
                      value: 'delete', child: Text(strings.delete)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
