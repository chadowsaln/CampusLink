import 'package:flutter/material.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import '../../domain/entities/ai_document.dart';

/// An animated banner shown while a document is being processed by the backend.
class ProcessingStatusBanner extends StatelessWidget {
  const ProcessingStatusBanner({
    super.key,
    required this.document,
  });

  final AiDocument document;

  @override
  Widget build(BuildContext context) {
    return switch (document.status) {
      DocumentStatus.pending => _banner(
          context,
          icon: Icons.hourglass_top_rounded,
          color: CampusColors.warning,
          label: 'في الانتظار للمعالجة…',
        ),
      DocumentStatus.processing => _banner(
          context,
          icon: Icons.sync_rounded,
          color: CampusColors.electricPurple,
          label: 'جاري تحليل الملف وفهرسته…',
          spinning: true,
        ),
      DocumentStatus.ready => _banner(
          context,
          icon: Icons.check_circle_rounded,
          color: CampusColors.success,
          label: 'جاهز للمذاكرة ✓',
        ),
      DocumentStatus.failed => _banner(
          context,
          icon: Icons.error_outline_rounded,
          color: CampusColors.error,
          label: document.errorMessage ?? 'فشلت المعالجة. حاول مجدداً.',
        ),
    };
  }

  Widget _banner(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    bool spinning = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          spinning
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                )
              : Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
