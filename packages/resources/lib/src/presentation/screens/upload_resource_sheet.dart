import 'dart:convert';
import 'dart:typed_data';

import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:campuslink_resources/src/domain/entities/resource_category.dart';
import 'package:campuslink_resources/src/domain/entities/resource_item.dart';
import 'package:campuslink_resources/src/domain/repositories/resource_repository.dart';
import 'package:campuslink_resources/src/presentation/l10n/resources_strings.dart';
import 'package:campuslink_resources/src/presentation/providers/resource_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Modal bottom sheet for uploading a new summary, textbook, or past exam
/// scoped strictly to the authenticated student's `universityId`.
class UploadResourceSheet extends ConsumerStatefulWidget {
  const UploadResourceSheet({
    this.categories = const <ResourceCategory>[],
    this.initialBytes,
    this.initialFileName,
    super.key,
  });

  final List<ResourceCategory> categories;
  final Uint8List? initialBytes;
  final String? initialFileName;

  static Future<ResourceItem?> show(
    BuildContext context, {
    required List<ResourceCategory> categories,
  }) {
    return showModalBottomSheet<ResourceItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => UploadResourceSheet(categories: categories),
    );
  }

  @override
  ConsumerState<UploadResourceSheet> createState() =>
      _UploadResourceSheetState();
}

class _UploadResourceSheetState extends ConsumerState<UploadResourceSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _courseController = TextEditingController();
  late final TextEditingController _fileNameController = TextEditingController(
    text: widget.initialFileName ?? 'lecture_summary.pdf',
  );

  String? _selectedCategoryId;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.categories.isNotEmpty) {
      _selectedCategoryId = widget.categories.first.id;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _courseController.dispose();
    _fileNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ResourcesStrings.of(context);
    final isOnline = ref.watch(resourcesIsOnlineProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                s.uploadResource,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              if (!isOnline) ...<Widget>[
                CampusCard(
                  color: CampusColors.warning.withValues(alpha: 0.14),
                  borderColor: CampusColors.warning,
                  padding: const EdgeInsets.all(12),
                  child: Text(s.offlineUploadDisabled),
                ),
                const SizedBox(height: 12),
              ],
              CampusTextField(
                controller: _titleController,
                label: s.titleLabel,
                validator: (val) => (val == null || val.trim().length < 3)
                    ? s.titleLabel
                    : null,
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: _courseController,
                label: s.courseLabel,
              ),
              const SizedBox(height: 12),
              if (widget.categories.isNotEmpty) ...<Widget>[
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategoryId,
                  decoration: InputDecoration(labelText: s.categoryLabel),
                  items: widget.categories
                      .map(
                        (c) => DropdownMenuItem<String>(
                          value: c.id,
                          child: Text(c.localizedName(s.languageCode)),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (val) => setState(() => _selectedCategoryId = val),
                ),
                const SizedBox(height: 12),
              ],
              CampusTextField(
                controller: _fileNameController,
                label: s.fileNameLabel,
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? s.fileNameLabel
                    : null,
              ),
              const SizedBox(height: 12),
              CampusTextField(
                controller: _descriptionController,
                label: s.descriptionLabel,
                maxLines: 3,
              ),
              if (_errorMessage != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: CampusButton(
                      label: s.cancel,
                      variant: CampusButtonVariant.outline,
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CampusButton(
                      label: s.publishNow,
                      icon: Icons.cloud_upload_outlined,
                      isLoading: _submitting,
                      onPressed: (!isOnline || _submitting) ? null : _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final session = ref.read(resourceSessionProvider);
    final payloadBytes =
        widget.initialBytes ??
        Uint8List.fromList(utf8.encode('%PDF-1.4\n${_titleController.text}\n'));

    final result = await ref
        .read(resourceRepositoryProvider)
        .uploadResource(
          UploadResourceInput(
            uploaderId: session.userId,
            uploaderName: session.displayName,
            universityId: session.universityId,
            facultyId: session.facultyId,
            courseName: _courseController.text.trim().isEmpty
                ? null
                : _courseController.text.trim(),
            categoryId: _selectedCategoryId,
            title: _titleController.text.trim(),
            description: _descriptionController.text.trim().isEmpty
                ? null
                : _descriptionController.text.trim(),
            fileName: _fileNameController.text.trim(),
            mimeType: 'application/pdf',
            bytes: payloadBytes,
          ),
        );

    if (!mounted) {
      return;
    }

    result.fold(
      (created) {
        ref.invalidate(resourceItemsProvider);
        Navigator.of(context).pop(created);
      },
      (failure) {
        setState(() {
          _submitting = false;
          _errorMessage = failure.userMessage;
        });
      },
    );
  }
}
