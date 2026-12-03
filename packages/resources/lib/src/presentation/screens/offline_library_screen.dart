import 'dart:async';

import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:campuslink_resources/src/domain/entities/downloaded_resource.dart';
import 'package:campuslink_resources/src/presentation/l10n/resources_strings.dart';
import 'package:campuslink_resources/src/presentation/providers/resource_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Displays all study materials downloaded locally in Drift (`LocalDownloadedResources`)
/// so students can open and review them even with zero internet connectivity.
class OfflineLibraryScreen extends ConsumerWidget {
  const OfflineLibraryScreen({this.onOpenDownloadedFile, super.key});

  final void Function(DownloadedResource resource)? onOpenDownloadedFile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ResourcesStrings.of(context);
    final downloadsAsync = ref.watch(downloadedResourcesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(s.offlineLibraryTitle)),
      body: downloadsAsync.when(
        loading: () => ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: 4,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) =>
              const CampusLoadingSkeleton(height: 84, borderRadius: 16),
        ),
        error: (err, _) => CampusEmptyState(
          icon: Icons.error_outline,
          title: s.offlineLibraryTitle,
          message: err.toString(),
        ),
        data: (items) {
          if (items.isEmpty) {
            return CampusEmptyState(
              icon: Icons.offline_pin_outlined,
              title: s.emptyOfflineTitle,
              message: s.emptyOfflineMessage,
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final item = items[index];
              final formattedDate = DateFormat.yMMMd().format(
                item.downloadedAt.toLocal(),
              );
              return CampusCard(
                onTap: () => _handleOpen(context, ref, item, s),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: CampusColors.success.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.offline_pin,
                        color: CampusColors.success,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.title,
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${item.fileName} · ${item.formattedSize} · $formattedDate',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: s.removeOffline,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        unawaited(
                          ref
                              .read(resourceRepositoryProvider)
                              .removeDownloadedResource(item.resourceId),
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _handleOpen(
    BuildContext context,
    WidgetRef ref,
    DownloadedResource item,
    ResourcesStrings s,
  ) async {
    if (onOpenDownloadedFile != null) {
      onOpenDownloadedFile!(item);
      return;
    }
    final bytesResult = await ref
        .read(resourceRepositoryProvider)
        .readOfflineFileBytes(item.resourceId);
    if (!context.mounted) {
      return;
    }
    final byteCount = bytesResult.valueOrNull?.length ?? item.fileSizeBytes;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.offlineViewerTitle),
        content: Text(
          '${item.title}\n${item.fileName}\n${item.localPath}\n($byteCount bytes)',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }
}
