import 'package:campuslink_community/src/domain/entities/campus_event.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// University-isolated campus events and student activities directory.
class CampusEventsScreen extends ConsumerWidget {
  const CampusEventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = CommunityStrings.of(context);
    final eventsAsync = ref.watch(campusEventsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.eventsTitle)),
      body: eventsAsync.when(
        loading: () => ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: 3,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) =>
              const CampusLoadingSkeleton(height: 120, borderRadius: 16),
        ),
        error: (err, _) => CampusEmptyState(
          icon: Icons.event_busy_outlined,
          title: s.eventsTitle,
          message: err.toString(),
        ),
        data: (events) {
          if (events.isEmpty) {
            return CampusEmptyState(
              icon: Icons.event_available_outlined,
              title: s.emptyEventsTitle,
              message: s.emptyEventsMessage,
            );
          }
          return LayoutBuilder(
            builder: (context, constraints) {
              final columns =
                  CampusBreakpoints.windowSizeFor(constraints.maxWidth) ==
                      CampusWindowSize.mobile
                  ? 1
                  : 2;
              return GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 176,
                ),
                itemCount: events.length,
                itemBuilder: (context, index) =>
                    _EventCard(event: events[index], strings: s),
              );
            },
          );
        },
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event, required this.strings});

  final CampusEvent event;
  final CommunityStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateText = DateFormat.yMMMd().add_jm().format(
      event.startsAt.toLocal(),
    );

    return CampusCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  event.title,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (event.isOfficial)
                Chip(
                  avatar: const Icon(
                    Icons.verified,
                    size: 16,
                    color: CampusColors.success,
                  ),
                  label: Text(strings.officialBadge),
                ),
            ],
          ),
          if (event.description != null) ...<Widget>[
            const SizedBox(height: 6),
            Expanded(
              child: Text(
                event.description!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ] else
            const Spacer(),
          Row(
            children: <Widget>[
              const Icon(Icons.schedule, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  dateText,
                  style: theme.textTheme.labelMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (event.location != null) ...<Widget>[
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                const Icon(Icons.location_on_outlined, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    event.location!,
                    style: theme.textTheme.labelSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
