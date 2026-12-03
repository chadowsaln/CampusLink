import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/course.dart';
import '../../domain/entities/institution.dart';
import '../l10n/academic_strings.dart';
import '../providers/academic_providers.dart';
import '../widgets/academic_widgets.dart';

/// Course management: enrolled list, catalogue browser, custom course creation.
class AcademicCoursesScreen extends ConsumerStatefulWidget {
  const AcademicCoursesScreen({super.key});

  @override
  ConsumerState<AcademicCoursesScreen> createState() =>
      _AcademicCoursesScreenState();
}

class _AcademicCoursesScreenState extends ConsumerState<AcademicCoursesScreen> {
  bool _showArchived = false;
  String _catalogueQuery = '';

  @override
  Widget build(BuildContext context) {
    final strings = AcademicStrings.of(context);
    final student = ref.watch(academicStudentProvider);
    final registrationsAsync = ref.watch(registrationsProvider);
    final universityId = student?.universityId;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: universityId == null
            ? null
            : () => _showCatalogue(context, universityId, strings),
        icon: const Icon(Icons.search_rounded),
        label: Text(strings.browseCatalogue),
      ),
      body: switch (registrationsAsync) {
        AsyncData(value: final registrations) => _build(
            context,
            strings,
            registrations,
            universityId,
          ),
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

  Widget _build(
    BuildContext context,
    AcademicStrings strings,
    List<CourseRegistration> registrations,
    String? universityId,
  ) {
    final active = registrations.where((r) => r.isActive).toList(growable: false);
    final archived =
        registrations.where((r) => !r.isActive).toList(growable: false);

    final visible = _showArchived ? archived : active;

    return AcademicPage(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                strings.courses,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: false,
                  label: Text(strings.activeCourses),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text(strings.archivedCourses),
                ),
              ],
              selected: <bool>{_showArchived},
              onSelectionChanged: (selection) =>
                  setState(() => _showArchived = selection.first),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          CampusEmptyState(
            title: _showArchived
                ? strings.isArabic
                    ? 'لا توجد مقررات مؤرشفة'
                    : 'No archived courses'
                : strings.noCourses,
            icon: Icons.menu_book_outlined,
            action: universityId == null
                ? null
                : CampusButton(
                    label: strings.browseCatalogue,
                    icon: Icons.search_rounded,
                    onPressed: () => _showCatalogue(context, universityId, strings),
                  ),
          )
        else
          for (final registration in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _CourseCard(
                registration: registration,
                strings: strings,
                onArchive: () => ref
                    .read(academicActionsProvider)
                    .updateEnrollmentStatus(
                      registration.id,
                      registration.isActive
                          ? EnrollmentStatus.completed
                          : EnrollmentStatus.active,
                    ),
                onChangeColor: (color) => ref
                    .read(academicActionsProvider)
                    .updateEnrollmentColor(registration.id, color),
              ),
            ),
        if (universityId != null) ...<Widget>[
          const SizedBox(height: 16),
          CampusButton(
            label: strings.customCourse,
            icon: Icons.add_circle_outline_rounded,
            variant: CampusButtonVariant.outline,
            onPressed: () => _showCustomCourseDialog(context, universityId, strings),
          ),
        ],
      ],
    );
  }

  Future<void> _showCatalogue(
    BuildContext context,
    String universityId,
    AcademicStrings strings,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _CatalogueSheet(
        universityId: universityId,
        strings: strings,
      ),
    );
  }

  Future<void> _showCustomCourseDialog(
    BuildContext context,
    String universityId,
    AcademicStrings strings,
  ) async {
    final nameController = TextEditingController();
    final codeController = TextEditingController();
    final creditController = TextEditingController(text: '3');
    final facultyId = ref.read(academicStudentProvider)?.facultyId;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.customCourse),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CampusTextField(
                controller: nameController,
                label: strings.courseName,
                autofocus: true,
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: codeController,
                label: strings.courseCode,
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: creditController,
                label: strings.creditHours,
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.save),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }
    final name = nameController.text.trim();
    final code = codeController.text.trim();
    if (name.isEmpty || code.isEmpty) {
      return;
    }
    final creditHours = double.tryParse(creditController.text.trim()) ?? 3;
    final result = await ref.read(academicActionsProvider).createCustomCourse(
          name: name,
          code: code,
          creditHours: creditHours,
          facultyId: facultyId,
        );
    if (!context.mounted) {
      return;
    }
    if (result.isErr) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.failureOrNull!.userMessage)),
      );
      return;
    }
    await ref.read(academicActionsProvider).enroll(result.requireValue);
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.saved)),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.registration,
    required this.strings,
    required this.onArchive,
    required this.onChangeColor,
  });

  final CourseRegistration registration;
  final AcademicStrings strings;
  final VoidCallback onArchive;
  final ValueChanged<String> onChangeColor;

  static const List<String> _palette = <String>[
    '#7C3AED',
    '#2563EB',
    '#10B981',
    '#F59E0B',
    '#EF4444',
    '#0EA5E9',
    '#A78BFA',
    '#64748B',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final course = registration.course;
    final color = courseColor(registration.colorHex);

    return CampusCard(
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                course.code.length > 3
                    ? course.code.substring(0, 3)
                    : course.code,
                style: theme.textTheme.labelMedium?.copyWith(color: color),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  course.name,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${course.code} · ${course.creditHours.toStringAsFixed(1)} ${strings.isArabic ? 'س.م' : 'cr'}',
                  style: theme.textTheme.bodySmall,
                ),
                if (course.instructorName != null &&
                    course.instructorName!.isNotEmpty)
                  Text(
                    '${strings.instructor}: ${course.instructorName}',
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'archive') {
                onArchive();
              } else if (value.startsWith('color:')) {
                onChangeColor(value.substring(6));
              }
            },
            itemBuilder: (context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'archive',
                child: Text(
                  registration.isActive ? strings.archive : strings.unarchive,
                ),
              ),
              const PopupMenuDivider(),
              for (final hex in _palette)
                PopupMenuItem<String>(
                  value: 'color:$hex',
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: courseColor(hex),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(hex),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CatalogueSheet extends ConsumerStatefulWidget {
  const _CatalogueSheet({
    required this.universityId,
    required this.strings,
  });

  final String universityId;
  final AcademicStrings strings;

  @override
  ConsumerState<_CatalogueSheet> createState() => _CatalogueSheetState();
}

class _CatalogueSheetState extends ConsumerState<_CatalogueSheet> {
  String _catalogueQuery = '';
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final catalogueAsync = ref.watch(catalogueProvider((
      universityId: widget.universityId,
      query: _catalogueQuery,
    )));
    final registrations = ref.watch(registrationsProvider).valueOrNull ??
        const <CourseRegistration>[];
    final enrolledIds = registrations.map((r) => r.course.id).toSet();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      strings.browseCatalogue,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: _searchController,
                onChanged: (value) =>
                    setState(() => _catalogueQuery = value),
                decoration: InputDecoration(
                  hintText: strings.searchCourses,
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => ref
                      .read(academicActionsProvider)
                      .refreshCatalogue(widget.universityId),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(strings.retry),
                ),
              ),
            ),
            Expanded(
              child: switch (catalogueAsync) {
                AsyncData(value: final courses) when courses.isNotEmpty =>
                  ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: courses.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final course = courses[index];
                      final enrolled = enrolledIds.contains(course.id);
                      return CampusCard(
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    course.name,
                                    style: Theme.of(context).textTheme.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${course.code} · ${course.creditHours.toStringAsFixed(1)} ${strings.isArabic ? 'س.م' : 'cr'}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  if (course.instructorName != null &&
                                      course.instructorName!.isNotEmpty)
                                    Text(
                                      course.instructorName!,
                                      style: Theme.of(context).textTheme.bodySmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            enrolled
                                ? Text(
                                    strings.enrolled,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: CampusColors.success,
                                        ),
                                  )
                                : CampusButton(
                                    label: strings.enroll,
                                    size: CampusButtonSize.small,
                                    onPressed: () async {
                                      final result = await ref
                                          .read(academicActionsProvider)
                                          .enroll(course);
                                      if (context.mounted && result.isErr) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              result.failureOrNull!.userMessage,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                          ],
                        ),
                      );
                    },
                  ),
                AsyncData() => AcademicPage(
                    children: <Widget>[
                      CampusEmptyState(
                        title: strings.isArabic
                            ? 'لا توجد مقررات'
                            : 'No courses found',
                        icon: Icons.search_off_rounded,
                      ),
                    ],
                  ),
                AsyncError() => AcademicPage(
                    children: <Widget>[
                      CampusEmptyState(
                        title: strings.somethingWentWrong,
                        icon: Icons.error_outline,
                      ),
                    ],
                  ),
                _ => const Padding(
                    padding: EdgeInsets.all(16),
                    child: CampusLoadingSkeleton(height: 64),
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }
}
