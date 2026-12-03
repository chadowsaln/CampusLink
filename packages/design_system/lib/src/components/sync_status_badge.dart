import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/src/theme/campus_colors.dart';
import 'package:flutter/material.dart';

/// Live offline-sync indicator (`Synced`, `Syncing`, `Offline`, `Error`).
///
/// Localized labels can be injected by the app shell; the defaults are English
/// so the widget is usable in isolation and in tests.
class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({
    required this.status,
    this.pendingCount = 0,
    this.compact = false,
    this.labels = const <SyncStatus, String>{},
    this.onTap,
    super.key,
  });

  final SyncStatus status;
  final int pendingCount;
  final bool compact;
  final Map<SyncStatus, String> labels;
  final VoidCallback? onTap;

  static const Map<SyncStatus, String> defaultLabels = <SyncStatus, String>{
    SyncStatus.synced: 'Synced',
    SyncStatus.syncing: 'Syncing',
    SyncStatus.offline: 'Offline',
    SyncStatus.error: 'Error',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color color, IconData icon) = switch (status) {
      SyncStatus.synced => (CampusColors.success, Icons.cloud_done_outlined),
      SyncStatus.syncing => (scheme.primary, Icons.sync_rounded),
      SyncStatus.offline => (CampusColors.warning, Icons.cloud_off_outlined),
      SyncStatus.error => (scheme.error, Icons.error_outline_rounded),
    };

    final label = labels[status] ?? defaultLabels[status]!;
    final countSuffix = pendingCount > 0 ? ' · $pendingCount' : '';
    final tooltip = pendingCount > 0
        ? '$label · $pendingCount pending change(s)'
        : label;

    final body = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 6 : 7,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (status == SyncStatus.syncing)
            SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            )
          else
            Icon(icon, size: 15, color: color),
          if (!compact) ...<Widget>[
            const SizedBox(width: 6),
            Text(
              '$label$countSuffix',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );

    final interactive = onTap == null
        ? body
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: body,
          );

    return Tooltip(
      message: tooltip,
      child: Semantics(label: tooltip, liveRegion: true, child: interactive),
    );
  }
}
