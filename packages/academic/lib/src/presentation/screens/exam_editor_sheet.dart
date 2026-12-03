import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/exam.dart';
import '../l10n/academic_strings.dart';
import '../providers/academic_providers.dart';
import '../utils/academic_format.dart';

/// Create/edit sheet for an exam, quiz, midterm, final or practical.
class ExamEditorSheet extends ConsumerStatefulWidget {
  const ExamEditorSheet({this.existing, super.key});

  final Exam? existing;

  static Future<bool?> show(BuildContext context, {Exam? existing}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ExamEditorSheet(existing: existing),
    );
  }

  @override
  ConsumerState<ExamEditorSheet> createState() => _ExamEditorSheetState();
}

class _ExamEditorSheetState extends ConsumerState<ExamEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _locationController;
  late final TextEditingController _seatController;
  late final TextEditingController _notesController;
  late final TextEditingController _durationController;

  String? _courseId;
  ExamType _type = ExamType.midterm;
  late DateTime _examAt;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _locationController =
        TextEditingController(text: existing?.location ?? '');
    _seatController = TextEditingController(text: existing?.seatNumber ?? '');
    _notesController =
        TextEditingController(text: existing?.syllabusNotes ?? '');
    _durationController = TextEditingController(
      text: (existing?.durationMinutes ?? 60).toString(),
    );
    _courseId = existing?.courseId;
    _type = existing?.examType ?? ExamType.midterm;
    _examAt = existing?.examAt.toLocal() ??
        DateTime.now().add(const Duration(days: 7));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _seatController.dispose();
    _notesController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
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
                      _isEditing ? strings.edit : strings.exams,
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
              DropdownButtonFormField<ExamType>(
                initialValue: _type,
                decoration: InputDecoration(labelText: strings.examType),
                items: <DropdownMenuItem<ExamType>>[
                  DropdownMenuItem(
                      value: ExamType.quiz, child: Text(strings.quiz)),
                  DropdownMenuItem(
                      value: ExamType.midterm, child: Text(strings.midterm)),
                  DropdownMenuItem(
                      value: ExamType.finalExam, child: Text(strings.finalExam)),
                  DropdownMenuItem(
                      value: ExamType.practical,
                      child: Text(strings.practical)),
                ],
                onChanged: (value) => setState(() => _type = value ?? _type),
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
                      label: strings.examDate,
                      value: formatFullDate(context, _examAt),
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PickerTile(
                      label: strings.startTime,
                      value: formatClock(_examAt),
                      onTap: _pickTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: _durationController,
                label: strings.duration,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: _locationController,
                label: strings.location,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: _seatController,
                label: strings.seatNumber,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: _notesController,
                label: strings.syllabusNotes,
                maxLines: 3,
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

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _examAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked != null) {
      setState(() {
        _examAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _examAt.hour,
          _examAt.minute,
        );
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_examAt),
    );
    if (picked != null) {
      setState(() {
        _examAt = DateTime(
          _examAt.year,
          _examAt.month,
          _examAt.day,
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
    final duration = int.tryParse(_durationController.text.trim()) ?? 60;
    if (duration <= 0) {
      setState(() => _error = 'Duration must be greater than zero.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    final location = _locationController.text.trim();
    final seat = _seatController.text.trim();
    final notes = _notesController.text.trim();
    final actions = ref.read(academicActionsProvider);
    final existing = widget.existing;
    final result = existing == null
        ? await actions.createExam(
            title: _titleController.text.trim(),
            examAt: _examAt,
            examType: _type,
            durationMinutes: duration,
            courseId: _courseId,
            location: location.isEmpty ? null : location,
            seatNumber: seat.isEmpty ? null : seat,
            syllabusNotes: notes.isEmpty ? null : notes,
          )
        : await actions.saveExam(
            existing.copyWith(
              title: _titleController.text.trim(),
              examAt: _examAt.toUtc(),
              examType: _type,
              durationMinutes: duration,
              courseId: _courseId,
              clearCourseId: _courseId == null,
              location: location.isEmpty ? null : location,
              clearLocation: location.isEmpty,
              seatNumber: seat.isEmpty ? null : seat,
              clearSeatNumber: seat.isEmpty,
              syllabusNotes: notes.isEmpty ? null : notes,
              clearSyllabusNotes: notes.isEmpty,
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
