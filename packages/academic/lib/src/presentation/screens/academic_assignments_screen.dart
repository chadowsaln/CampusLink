import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/assignment.dart';
import '../../domain/entities/task_status.dart';
import '../../domain/usecases/calculate_progress.dart';
import '../l10n/academic_strings.dart';
import '../models/agenda_entry.dart';
import '../providers/academic_providers.dart';
import '../utils/academic_format.dart';
import '../widgets/academic_widgets.dart';
import 'assignment_editor_sheet.dart';

/// Assignments list with filters, progress and CRUD.
class AcademicAssignmentsScreen extends ConsumerStatefulWidget {
  const AcademicAssignmentsScreen({super.key});

  @override
  ConsumerState<AcademicAssignmentsScreen> createState() =>
      _AcademicAssignmentsScreenState();
}

class _AcademicAssignmentsScreenState
    extends ConsumerState<AcademicAssignmentsScreen> {
  _AssignmentFilter _filter = _AssignmentFilter.all;

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
    final trackedAsync = ref.watch(trackedAssignmentsProvider);
    final progress = ref.watch(progressSummaryProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => AssignmentEditorSheet.show(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(strings.add),
      ),
      body: switch (trackedAsync) {
        AsyncData(value: final tasks) => _buildContent(strings, tasks, progress),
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

  Widget _buildContent(
    AcademicStrings strings,
    List<TrackedAssignment> tasks,
    ProgressSummary progress,
  ) {
    final visible = tasks.where((task) {
      return switch (_filter) {
        _AssignmentFilter.all => true,
        _AssignmentFilter.todo => !task.isCompleted,
        _AssignmentFilter.completed => task.isCompleted,
        _AssignmentFilter.overdue =>
            task.status.state == TaskState.overdue,
      };
    }).toList(growable: false);

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  strings.assignments,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Text(
                '${progress.completionPercent}%',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            itemCount: _AssignmentFilter.values.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = _AssignmentFilter.values[index];
              return ChoiceChip(
                label: Text(_filterLabel(strings, filter)),
                selected: filter == _filter,
                onSelected: (_) => setState(() => _filter = filter),
              );
            },
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? AcademicPage(
                  children: <Widget>[
                    CampusEmptyState(
                      title: strings.noAssignments,
                      icon: Icons.assignment_outlined,
                      action: CampusButton(
                        label: strings.add,
                        icon: Icons.add_rounded,
                        onPressed: () =>
                            AssignmentEditorSheet.show(context),
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final task = visible[index];
                    return _AssignmentTile(
                      task: task,
                      onToggle: () => ref
                          .read(academicActionsProvider)
                          .toggleAssignment(task),
                      onEdit: () =>
                          AssignmentEditorSheet.show(context, existing: task.task),
                      onDelete: () async {
                        final result = await ref
                            .read(academicActionsProvider)
                            .deleteAssignment(task.id);
                        if (context.mounted && result.isErr) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                  result.failureOrNull!.userMessage),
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

  String _filterLabel(
    AcademicStrings strings,
    _AssignmentFilter filter,
  ) {
    return switch (filter) {
      _AssignmentFilter.all => strings.isArabic ? 'الكل' : 'All',
      _AssignmentFilter.todo => strings.todo,
      _AssignmentFilter.completed => strings.completed,
      _AssignmentFilter.overdue => strings.overdue,
    };
  }
}

enum _AssignmentFilter { all, todo, completed, overdue }

class _AssignmentTile extends StatelessWidget {
  const _AssignmentTile({
    required this.task,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final TrackedAssignment task;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AcademicStrings.of(context);
    final now = DateTime.now();
    final overdue = task.status.state == TaskState.overdue;

    return CampusCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      borderColor: task.isCompleted
          ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.2)
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Checkbox(
            value: task.isCompleted,
            onChanged: (_) => onToggle(),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: InkWell(
              onTap: onEdit,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    task.task.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      decoration: task.isCompleted
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      color: task.isCompleted
                          ? theme.colorScheme.onSurfaceVariant
                          : null,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      if (task.courseName != null) ...<Widget>[
                        CourseDot(hex: task.courseColorHex ?? '#7C3AED'),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            task.courseName!,
                            style: theme.textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      DueChip(
                        label: relativeDueLabel(
                          strings,
                          task.task.dueAt,
                          now: now,
                        ),
                        danger: overdue,
                        warning: !task.isCompleted &&
                            !overdue &&
                            task.task.dueAt
                                .toLocal()
                                .difference(now)
                                .inDays <=
                                2,
                      ),
                    ],
                  ),
                  if (task.task.priority == AssignmentPriority.urgent ||
                      task.task.priority == AssignmentPriority.high) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      task.task.priority.wireName.toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: CampusColors.warning,
                      ),
                    ),
                  ],
                ],
              ),
            ),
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
              PopupMenuItem<String>(value: 'edit', child: Text(strings.edit)),
              PopupMenuItem<String>(value: 'delete', child: Text(strings.delete)),
            ],
          ),
        ],
      ),
    );
  }
}
