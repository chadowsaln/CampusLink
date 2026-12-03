import 'package:campuslink_community/src/domain/entities/announcement.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';

/// Displays pinned and priority-badged official university announcements.
class AnnouncementsBanner extends StatelessWidget {
  const AnnouncementsBanner({required this.announcements, super.key});

  final List<Announcement> announcements;

  @override
  Widget build(BuildContext context) {
    if (announcements.isEmpty) {
      return const SizedBox.shrink();
    }
    final s = CommunityStrings.of(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Icon(
              Icons.campaign_outlined,
              size: 18,
              color: CampusColors.electricPurple,
            ),
            const SizedBox(width: 6),
            Text(s.announcementsTitle, style: theme.textTheme.titleSmall),
          ],
        ),
        const SizedBox(height: 8),
        ...announcements.take(3).map((ann) {
          final accent = switch (ann.priority) {
            AnnouncementPriority.urgent => CampusColors.error,
            AnnouncementPriority.important => CampusColors.warning,
            AnnouncementPriority.normal => CampusColors.royalBlue,
          };
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: CampusCard(
              color: accent.withValues(alpha: 0.10),
              borderColor: accent.withValues(alpha: 0.45),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        ann.priority == AnnouncementPriority.urgent
                            ? Icons.priority_high_rounded
                            : Icons.verified_outlined,
                        size: 18,
                        color: accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          ann.title,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (ann.isPinned)
                        const Icon(Icons.push_pin_outlined, size: 16),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(ann.body, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
