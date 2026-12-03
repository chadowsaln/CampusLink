import 'dart:async';

import 'package:campuslink_community/src/domain/entities/content_report.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// University-isolated moderation queue visible exclusively to `moderator`,
/// `university_admin`, and `super_admin` roles.
class ModeratorQueueScreen extends ConsumerWidget {
  const ModeratorQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = CommunityStrings.of(context);
    final session = ref.watch(communitySessionProvider);
    final selectedStatus = ref.watch(moderationStatusFilterProvider);

    if (!session.isModerator) {
      return Scaffold(
        appBar: AppBar(title: Text(s.moderationTitle)),
        body: CampusEmptyState(
          icon: Icons.shield_outlined,
          title: s.moderationTitle,
          message: s.moderatorOnlyMessage,
        ),
      );
    }

    final reportsAsync = ref.watch(moderationQueueProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.moderationTitle)),
      body: Column(
        children: <Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: <Widget>[
                FilterChip(
                  selected: selectedStatus == null,
                  label: Text(s.all),
                  onSelected: (_) =>
                      ref.read(moderationStatusFilterProvider.notifier).state =
                          null,
                ),
                ...ReportStatus.values.map(
                  (status) => Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: FilterChip(
                      selected: selectedStatus == status,
                      label: Text(status.name.toUpperCase()),
                      onSelected: (_) =>
                          ref
                                  .read(moderationStatusFilterProvider.notifier)
                                  .state =
                              status,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: reportsAsync.when(
              loading: () => ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: 3,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 12),
                itemBuilder: (context, index) =>
                    const CampusLoadingSkeleton(height: 110, borderRadius: 16),
              ),
              error: (err, _) => CampusEmptyState(
                icon: Icons.error_outline,
                title: s.moderationTitle,
                message: err.toString(),
              ),
              data: (reports) {
                if (reports.isEmpty) {
                  return CampusEmptyState(
                    icon: Icons.verified_user_outlined,
                    title: s.emptyReportsTitle,
                    message: s.emptyReportsMessage,
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: reports.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final report = reports[index];
                    return CampusCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Chip(
                                label: Text(
                                  report.targetType.name.toUpperCase(),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Chip(label: Text(report.status.name)),
                              const Spacer(),
                              Text(
                                '#${report.targetId.length > 8 ? report.targetId.substring(0, 8) : report.targetId}',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            report.reason,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          if (report.details != null &&
                              report.details!.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(report.details!),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              CampusButton(
                                label: s.markReviewing,
                                size: CampusButtonSize.small,
                                variant: CampusButtonVariant.outline,
                                onPressed: () => _updateStatus(
                                  ref,
                                  report.id,
                                  ReportStatus.reviewing,
                                ),
                              ),
                              CampusButton(
                                label: s.resolve,
                                size: CampusButtonSize.small,
                                onPressed: () => _updateStatus(
                                  ref,
                                  report.id,
                                  ReportStatus.resolved,
                                ),
                              ),
                              CampusButton(
                                label: s.dismiss,
                                size: CampusButtonSize.small,
                                variant: CampusButtonVariant.ghost,
                                onPressed: () => _updateStatus(
                                  ref,
                                  report.id,
                                  ReportStatus.dismissed,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _updateStatus(WidgetRef ref, String reportId, ReportStatus nextStatus) {
    final session = ref.read(communitySessionProvider);
    unawaited(
      ref
          .read(campusCommunityRepositoryProvider)
          .updateReportStatus(
            universityId: session.universityId,
            reportId: reportId,
            moderatorId: session.userId,
            moderatorRole: session.role,
            newStatus: nextStatus,
          )
          .then((_) => ref.invalidate(moderationQueueProvider)),
    );
  }
}
