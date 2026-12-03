import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/course.dart';
import '../../domain/entities/schedule_slot.dart';
import '../l10n/academic_strings.dart';
import '../providers/academic_providers.dart';
import '../utils/academic_format.dart';

/// Create/edit sheet for a weekly class slot.
///
/// The conflict check runs locally against the Drift cache before saving, so it
/// works in airplane mode exactly like online.
class ScheduleEditorSheet extends ConsumerStatefulWidget {
  const ScheduleEditorSheet({this.existing, super.key});

  final ScheduleSlot? existing;

  static Future<bool?> show(BuildContext context, {ScheduleSlot? existing}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ScheduleEditorSheet(existing: existing),
    );
  }

  @override
  ConsumerState<ScheduleEditorSheet> createState() =>
      _ScheduleEditorSheetState();
}

class _ScheduleEditorSheetState extends ConsumerState<ScheduleEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  final _locationController = TextEditingController();

  String? _courseId;
  late int _dayOfWeek;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  SessionType _sessionType = SessionType.lecture;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _courseId = existing?.courseId;
    _dayOfWeek = existing?.dayOfWeek ?? DateTime.now().weekday;
    _startTime = _timeOf(existing?.startMinute ?? 9 * 60);
    _endTime = _timeOf(existing?.endMinute ?? 10 * 60);
    _sessionType = existing?.sessionType ?? SessionType.lecture;
    _locationController.text = existing?.location ?? '';
  }

  @override
  void dispose() {
    _locationController.dispose();
    super.dispose();
  }

  TimeOfDay _timeOf(int minute) =>
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60);

  int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final theme = Theme.of(context);
    final registrations = ref.watch(registrationsProvider).valueOrNull ??
        const <CourseRegistration>[];
    final courses = registrations
        .where((registration) => registration.isActive)
        .map((registration) => registration.course)
        .toList(growable: false);

    final effectiveCourseId = courses.any((course) => course.id == _courseId)
        ? _courseId
        : (courses.isEmpty ? null : courses.first.id);
    _courseId = effectiveCourseId;

    final candidate = _buildCandidate(effectiveCourseId);
    final conflicts = candidate == null
        ? const <ScheduleConflict>[]
        : ref.read(scheduleConflictsProvider(candidate));

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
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
                      _isEditing ? strings.edit : strings.addSlot,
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
              if (courses.isEmpty)
                CampusEmptyState(
                  title: strings.noCourses,
                  message: strings.browseCatalogue,
                  icon: Icons.menu_book_outlined,
                  compact: true,
                )
              else ...<Widget>[
                DropdownButtonFormField<String>(
                  initialValue: effectiveCourseId,
                  decoration: InputDecoration(labelText: strings.selectCourse),
                  items: <DropdownMenuItem<String>>[
                    for (final course in courses)
                      DropdownMenuItem<String>(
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
                DropdownButtonFormField<int>(
                  initialValue: _dayOfWeek,
                  decoration: InputDecoration(labelText: strings.day),
                  items: <DropdownMenuItem<int>>[
                    for (var day = 1; day <= 7; day++)
                      DropdownMenuItem<int>(
                        value: day,
                        child: Text(strings.weekday(day)),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _dayOfWeek = value ?? _dayOfWeek),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _TimeField(
                        label: strings.startTime,
                        value: _startTime,
                        onPick: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: _startTime,
                          );
                          if (picked != null) {
                            setState(() => _startTime = picked);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TimeField(
                        label: strings.endTime,
                        value: _endTime,
                        onPick: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: _endTime,
                          );
                          if (picked != null) {
                            setState(() => _endTime = picked);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<SessionType>(
                  initialValue: _sessionType,
                  decoration: InputDecoration(labelText: strings.sessionType),
                  items: <DropdownMenuItem<SessionType>>[
                    DropdownMenuItem(
                        value: SessionType.lecture, child: Text(strings.lecture)),
                    DropdownMenuItem(
                        value: SessionType.lab, child: Text(strings.lab)),
                    DropdownMenuItem(
                        value: SessionType.section, child: Text(strings.section)),
                    DropdownMenuItem(
                        value: SessionType.online, child: Text(strings.online)),
                  ],
                  onChanged: (value) =>
                      setState(() => _sessionType = value ?? _sessionType),
                ),
                const SizedBox(height: 12),
                CampusTextField(
                  controller: _locationController,
                  label: strings.location,
                  textInputAction: TextInputAction.done,
                ),
                if (conflicts.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  CampusCard(
                    color: CampusColors.error.withValues(alpha: 0.1),
                    borderColor: CampusColors.error.withValues(alpha: 0.4),
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: <Widget>[
                        const Icon(Icons.warning_amber_rounded,
                            color: CampusColors.error, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            strings.conflictMessage(
                              conflicts
                                  .map((conflict) => formatRange(
                                        conflict.existing.startMinute,
                                        conflict.existing.endMinute,
                                      ))
                                  .join(', '),
                            ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                  onPressed: _saving || conflicts.isNotEmpty
                      ? null
                      : () => _save(effectiveCourseId, strings),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  ScheduleSlot? _buildCandidate(String? courseId) {
    if (courseId == null) {
      return null;
    }
    final student = ref.read(academicStudentProvider);
    final universityId = student?.universityId;
    if (student == null || universityId == null) {
      return null;
    }
    final start = _minutes(_startTime);
    final end = _minutes(_endTime);
    if (end <= start) {
      return null;
    }
    return ScheduleSlot(
      id: widget.existing?.id ?? 'draft',
      userId: student.id,
      courseId: courseId,
      universityId: universityId,
      dayOfWeek: _dayOfWeek,
      startMinute: start,
      endMinute: end,
    );
  }

  Future<void> _save(String? courseId, AcademicStrings strings) async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    if (courseId == null) {
      return;
    }
    final start = _minutes(_startTime);
    final end = _minutes(_endTime);
    if (end <= start) {
      setState(() => _error = strings.invalidTime);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    final actions = ref.read(academicActionsProvider);
    final existing = widget.existing;
    final location = _locationController.text.trim();
    final result = existing == null
        ? await actions.createSlot(
            courseId: courseId,
            dayOfWeek: _dayOfWeek,
            startMinute: start,
            endMinute: end,
            location: location.isEmpty ? null : location,
            sessionType: _sessionType,
          )
        : await actions.saveSlot(
            existing.copyWith(
              courseId: courseId,
              dayOfWeek: _dayOfWeek,
              startMinute: start,
              endMinute: end,
              location: location.isEmpty ? null : location,
              clearLocation: location.isEmpty,
              sessionType: _sessionType,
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

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.onPick,
  });

  final String label;
  final TimeOfDay value;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(
          '${value.hour.toString().padLeft(2, "0")}:'
          '${value.minute.toString().padLeft(2, "0")}',
        ),
      ),
    );
  }
}
