import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import '../../domain/entities/quota_status.dart';
import '../providers/quota_controller.dart';

/// A compact horizontal bar showing the student's remaining daily AI quota.
/// Tapping it expands a bottom sheet with full quota details.
class QuotaMeterWidget extends ConsumerWidget {
  const QuotaMeterWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quotaAsync = ref.watch(quotaStatusProvider);

    return quotaAsync.when(
      loading: () => const _QuotaMeterSkeleton(),
      error: (_, __) => const SizedBox.shrink(),
      data: (quota) => _QuotaMeterBar(quota: quota),
    );
  }
}

class _QuotaMeterBar extends StatelessWidget {
  const _QuotaMeterBar({required this.quota});

  final QuotaStatus quota;

  Color _barColor(BuildContext context) {
    final fraction = quota.aiUsageFraction;
    if (fraction >= 0.9) return CampusColors.error;
    if (fraction >= 0.7) return CampusColors.warning;
    return CampusColors.electricPurple;
  }

  @override
  Widget build(BuildContext context) {
    final remaining = quota.aiRequestsRemaining;
    final limit = quota.aiRequestsLimit;
    final fraction = quota.aiUsageFraction.clamp(0.0, 1.0);

    return GestureDetector(
      onTap: () => _showQuotaDetails(context, quota),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.auto_awesome_rounded,
                size: 18, color: CampusColors.electricPurple),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'الحصة اليومية',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      Text(
                        '$remaining / $limit طلب',
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: _barColor(context)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: fraction,
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .outline
                          .withOpacity(0.15),
                      valueColor:
                          AlwaysStoppedAnimation<Color>(_barColor(context)),
                      minHeight: 6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4)),
          ],
        ),
      ),
    );
  }

  void _showQuotaDetails(BuildContext context, QuotaStatus quota) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _QuotaDetailsSheet(quota: quota),
    );
  }
}

class _QuotaDetailsSheet extends StatelessWidget {
  const _QuotaDetailsSheet({required this.quota});

  final QuotaStatus quota;

  String _planLabel(PlanTier tier) => switch (tier) {
        PlanTier.studentPlus => 'Student Plus ✨',
        PlanTier.universityEnterprise => 'University Enterprise 🏛',
        _ => 'Free',
      };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color:
                  Theme.of(context).colorScheme.outline.withOpacity(0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded),
              const SizedBox(width: 10),
              Text(
                'الحصة اليومية',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Spacer(),
              Chip(
                label: Text(_planLabel(quota.planTier),
                    style: const TextStyle(fontSize: 12)),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const SizedBox(height: 20),
          _QuotaRow(
            icon: Icons.smart_toy_outlined,
            label: 'طلبات الذكاء الاصطناعي',
            used: quota.aiRequestsUsed,
            limit: quota.aiRequestsLimit,
          ),
          const SizedBox(height: 12),
          _QuotaRow(
            icon: Icons.upload_file_rounded,
            label: 'رفع ملفات PDF',
            used: quota.uploadsUsed,
            limit: quota.uploadsLimit,
          ),
          const SizedBox(height: 12),
          _QuotaRow(
            icon: Icons.quiz_outlined,
            label: 'اختبارات مولّدة',
            used: quota.quizzesGeneratedToday,
            limit: quota.quizzesLimit,
          ),
          const SizedBox(height: 20),
          Text(
            'تتجدد الحصة في ${_formatTime(quota.resetsAt)}',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.outline),
          ),
          if (quota.planTier == PlanTier.free) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.upgrade_rounded),
              label: const Text('ترقية إلى Student Plus'),
            ),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

class _QuotaRow extends StatelessWidget {
  const _QuotaRow({
    required this.icon,
    required this.label,
    required this.used,
    required this.limit,
  });

  final IconData icon;
  final String label;
  final int used;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final fraction = limit == 0 ? 0.0 : (used / limit).clamp(0.0, 1.0);
    return Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(label,
                      style: Theme.of(context).textTheme.bodySmall),
                  Text('$used / $limit',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fraction,
                  minHeight: 5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuotaMeterSkeleton extends StatelessWidget {
  const _QuotaMeterSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }
}
