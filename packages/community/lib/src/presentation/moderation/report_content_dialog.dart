import 'package:campuslink_community/src/domain/entities/content_report.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Unified reporting modal triggered from any post, comment, resource, message, or user.
class ReportContentDialog extends ConsumerStatefulWidget {
  const ReportContentDialog({
    required this.targetType,
    required this.targetId,
    super.key,
  });

  final ReportTargetType targetType;
  final String targetId;

  static Future<bool?> show(
    BuildContext context, {
    required ReportTargetType targetType,
    required String targetId,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) =>
          ReportContentDialog(targetType: targetType, targetId: targetId),
    );
  }

  @override
  ConsumerState<ReportContentDialog> createState() =>
      _ReportContentDialogState();
}

class _ReportContentDialogState extends ConsumerState<ReportContentDialog> {
  final TextEditingController _detailsController = TextEditingController();
  int _selectedReasonIdx = 0;
  bool _submitting = false;

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = CommunityStrings.of(context);
    final reasons = s.reportReasons;

    return AlertDialog(
      title: Text(s.reportContent),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              s.reportReasonLabel,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            RadioGroup<int>(
              groupValue: _selectedReasonIdx,
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedReasonIdx = val);
                }
              },
              child: Column(
                children: List<Widget>.generate(reasons.length, (idx) {
                  return RadioListTile<int>(
                    value: idx,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(reasons[idx]),
                  );
                }),
              ),
            ),
            const SizedBox(height: 8),
            CampusTextField(
              controller: _detailsController,
              label: s.reportDetailsLabel,
              maxLines: 3,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: _submitting
              ? null
              : () => _submit(s, reasons[_selectedReasonIdx]),
          child: Text(s.submitReport),
        ),
      ],
    );
  }

  Future<void> _submit(CommunityStrings s, String reason) async {
    setState(() => _submitting = true);
    final session = ref.read(communitySessionProvider);
    final result = await ref
        .read(campusCommunityRepositoryProvider)
        .submitReport(
          reporterId: session.userId,
          universityId: session.universityId,
          targetType: widget.targetType,
          targetId: widget.targetId,
          reason: reason,
          details: _detailsController.text.trim().isEmpty
              ? null
              : _detailsController.text.trim(),
        );
    if (!mounted) {
      return;
    }
    setState(() => _submitting = false);
    result.fold(
      (_) {
        ref.invalidate(moderationQueueProvider);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.reportSentToast)));
        Navigator.of(context).pop(true);
      },
      (failure) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.userMessage)));
      },
    );
  }
}
