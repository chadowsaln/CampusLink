import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/assignment.dart';
import '../l10n/academic_strings.dart';
import '../providers/academic_providers.dart';
import '../utils/academic_format.dart';

/// Create/edit sheet for an assignment with priority, weight and due date.
class AssignmentEditorSheet extends ConsumerStatefulWidget {
  const AssignmentEditorSheet({this.existing, super.key});

  final Assignment? existing;

  static Future<bool?> show(BuildContext context, {Assignment? existing}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AssignmentEditorSheet(existing: existing),
    );
  }

  @override
  ConsumerState<AssignmentEditorSheet> createState() =>
      _AssignmentEditorSheetState();
}

class _AssignmentEditorSheetState
    extends ConsumerState<AssignmentEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _weightController;
  late final TextEditingController _estimatedController;

  String? _courseId;
  late DateTime _dueAt;
  AssignmentPriority _priority = AssignmentPriority.medium;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _descriptionController =
        TextEditingController(text: existing?.description ?? '');
    _weightController = TextEditingController(
      text: existing?.weightPercent == null
          ? ''
          : existing!.weightPercent!.toStringAsFixed(0),
    );
    _estimatedController = TextEditingController(
      text: existing?.estimatedMinutes?.toString() ?? '',
    );
    _courseId = existing?.courseId;
    _dueAt = existing?.dueAt.toLocal() ??
        DateTime.now().add(const Duration(days: 1));
    _priority = existing?.priority ?? AssignmentPriority.medium;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _weightController.dispose();
    _estimatedController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
    final registrations = ref.watch(registrationsProvider).valueOrNull ??
        const <Object>[];
    final courses = ref
            .watch(registrationsProvider)
            .valueOrNull
            ?.map((registration) => registration.course)
            .toList(growable: false) ??
        const [];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _isEditing ? strings.edit : strings.assignments,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: _titleController,
                label: strings.title,
                autofocus: !_isEditing,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? strings.requiredField
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _courseId,
                decoration: InputDecoration(labelText: strings.selectCourse),
                items: <DropdownMenuItem<String?>>[
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(strings.noCourse),
                  ),
                  for (final course in courses)
                    DropdownMenuItem<String?>(
                      value: course.id,
                      child: Text(
                        '${course.code} · ${course.name}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _courseId = value),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _PickerTile(
                      label: strings.dueDate,
                      value: formatDayMonth(context, _dueAt),
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PickerTile(
                      label: strings.startTime,
                      value: formatClock(_dueAt),
                      onTap: _pickTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<AssignmentPriority>(
                initialValue: _priority,
                decoration: InputDecoration(labelText: strings.priority),
                items: <DropdownMenuItem<AssignmentPriority>>[
                  for (final priority in AssignmentPriority.values)
                    DropdownMenuItem<AssignmentPriority>(
                      value: priority,
                      child: Text(_priorityLabel(strings, priority)),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _priority = value ?? _priority),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: CampusTextField(
                      controller: _weightController,
                      label: strings.weight,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CampusTextField(
                      controller: _estimatedController,
                      label: strings.estimatedMinutes,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: _descriptionController,
                label: strings.description,
                maxLines: 3,
                textInputAction: TextInputAction.newline,
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              CampusButton(
                label: strings.save,
                expands: true,
                isLoading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _priorityLabel(AcademicStrings strings, AssignmentPriority priority) {
    return switch (priority) {
      AssignmentPriority.low => strings.isArabic ? 'منخفضة' : 'Low',
      AssignmentPriority.medium => strings.isArabic ? 'متوسطة' : 'Medium',
      AssignmentPriority.high => strings.isArabic ? 'عالية' : 'High',
      AssignmentPriority.urgent => strings.isArabic ? 'عاجلة' : 'Urgent',
    };
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked != null) {
      setState(() {
        _dueAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _dueAt.hour,
          _dueAt.minute,
        );
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dueAt),
    );
    if (picked != null) {
      setState(() {
        _dueAt = DateTime(
          _dueAt.year,
          _dueAt.month,
          _dueAt.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final weight = double.tryParse(_weightController.text.trim());
    if (weight != null && (weight < 0 || weight > 100)) {
      setState(() => _error = '0 – 100');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    final description = _descriptionController.text.trim();
    final actions = ref.read(academicActionsProvider);
    final existing = widget.existing;
    final result = existing == null
        ? await actions.createAssignment(
            title: _titleController.text.trim(),
            dueAt: _dueAt,
            courseId: _courseId,
            description: description.isEmpty ? null : description,
            priority: _priority,
            weightPercent: weight,
            estimatedMinutes: int.tryParse(_estimatedController.text.trim()),
          )
        : await actions.saveAssignment(
            existing.copyWith(
              title: _titleController.text.trim(),
              dueAt: _dueAt.toUtc(),
              courseId: _courseId,
              clearCourseId: _courseId == null,
              description: description.isEmpty ? null : description,
              clearDescription: description.isEmpty,
              priority: _priority,
              weightPercent: weight,
              clearWeightPercent: weight == null,
              estimatedMinutes:
                  int.tryParse(_estimatedController.text.trim()),
              clearEstimatedMinutes:
                  int.tryParse(_estimatedController.text.trim()) == null,
            ),
            isNew: false,
          );

    if (!mounted) {
      return;
    }
    setState(() => _saving = false);
    if (result.isErr) {
      setState(() => _error = result.failureOrNull!.userMessage);
      return;
    }
    Navigator.of(context).pop(true);
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(value),
      ),
    );
  }
}
