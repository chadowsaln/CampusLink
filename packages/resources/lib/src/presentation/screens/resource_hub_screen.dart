import 'dart:async';

import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:campuslink_resources/src/domain/entities/resource_category.dart';
import 'package:campuslink_resources/src/domain/entities/resource_filter.dart';
import 'package:campuslink_resources/src/domain/entities/resource_item.dart';
import 'package:campuslink_resources/src/presentation/l10n/resources_strings.dart';
import 'package:campuslink_resources/src/presentation/providers/resource_providers.dart';
import 'package:campuslink_resources/src/presentation/screens/offline_library_screen.dart';
import 'package:campuslink_resources/src/presentation/screens/resource_detail_screen.dart';
import 'package:campuslink_resources/src/presentation/screens/upload_resource_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Main university-isolated Resource Hub screen with responsive grid layout,
/// search, category filter chips, offline library shortcut, and upload sheet.
class ResourceHubScreen extends ConsumerWidget {
  const ResourceHubScreen({
    this.onOpenResource,
    this.onOpenOfflineLibrary,
    super.key,
  });

  final void Function(ResourceItem item)? onOpenResource;
  final VoidCallback? onOpenOfflineLibrary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ResourcesStrings.of(context);
    final filter = ref.watch(resourceFilterProvider);
    final categoriesAsync = ref.watch(resourceCategoriesProvider);
    final resourcesAsync = ref.watch(resourceItemsProvider);
    final downloadedIds = ref.watch(downloadedResourceIdsProvider);
    final isOnline = ref.watch(resourcesIsOnlineProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.hubTitle),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () {
              if (onOpenOfflineLibrary != null) {
                onOpenOfflineLibrary!();
              } else {
                unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const OfflineLibraryScreen(),
                    ),
                  ),
                );
              }
            },
            icon: Badge(
              isLabelVisible: downloadedIds.isNotEmpty,
              label: Text('${downloadedIds.length}'),
              child: const Icon(Icons.offline_pin_outlined),
            ),
            label: Text(s.openOfflineLibrary),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isOnline
            ? () {
                final categories =
                    categoriesAsync.valueOrNull ?? const <ResourceCategory>[];
                unawaited(
                  UploadResourceSheet.show(context, categories: categories),
                );
              }
            : null,
        icon: const Icon(Icons.upload_file_outlined),
        label: Text(s.uploadResource),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final windowSize = CampusBreakpoints.windowSizeFor(
            constraints.maxWidth,
          );
          final columns = switch (windowSize) {
            CampusWindowSize.mobile => 1,
            CampusWindowSize.tablet => 2,
            CampusWindowSize.desktop => 3,
          };

          return CustomScrollView(
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (!isOnline) ...<Widget>[
                        CampusCard(
                          color: CampusColors.warning.withValues(alpha: 0.14),
                          borderColor: CampusColors.warning,
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                Icons.wifi_off_rounded,
                                color: CampusColors.warning,
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(s.offlineBanner)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: CampusTextField(
                              hint: s.searchHint,
                              prefixIcon: const Icon(Icons.search),
                              onChanged: (value) {
                                ref
                                    .read(resourceFilterProvider.notifier)
                                    .state = filter.copyWith(
                                  query: value,
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          PopupMenuButton<ResourceSortOrder>(
                            initialValue: filter.sortOrder,
                            icon: const Icon(Icons.sort_rounded),
                            onSelected: (order) {
                              ref.read(resourceFilterProvider.notifier).state =
                                  filter.copyWith(sortOrder: order);
                            },
                            itemBuilder: (_) =>
                                <PopupMenuEntry<ResourceSortOrder>>[
                                  PopupMenuItem<ResourceSortOrder>(
                                    value: ResourceSortOrder.newest,
                                    child: Text(s.sortNewest),
                                  ),
                                  PopupMenuItem<ResourceSortOrder>(
                                    value: ResourceSortOrder.highestRated,
                                    child: Text(s.sortTopRated),
                                  ),
                                  PopupMenuItem<ResourceSortOrder>(
                                    value: ResourceSortOrder.mostDownloaded,
                                    child: Text(s.sortMostDownloaded),
                                  ),
                                ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      categoriesAsync.when(
                        loading: () => const SizedBox(
                          height: 36,
                          child: CampusLoadingSkeleton(height: 32),
                        ),
                        error: (_, _) => const SizedBox.shrink(),
                        data: (categories) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: <Widget>[
                              FilterChip(
                                selected: filter.categoryId == null,
                                label: Text(s.allCategories),
                                onSelected: (_) {
                                  ref
                                      .read(resourceFilterProvider.notifier)
                                      .state = filter.copyWith(
                                    clearCategory: true,
                                  );
                                },
                              ),
                              ...categories.map(
                                (cat) => Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: 8,
                                  ),
                                  child: FilterChip(
                                    selected: filter.categoryId == cat.id,
                                    label: Text(
                                      cat.localizedName(s.languageCode),
                                    ),
                                    onSelected: (_) {
                                      ref
                                          .read(resourceFilterProvider.notifier)
                                          .state = filter.copyWith(
                                        categoryId: cat.id,
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              resourcesAsync.when(
                loading: () => SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => const CampusLoadingSkeleton(
                        height: 148,
                        borderRadius: 18,
                      ),
                      childCount: columns * 2,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 164,
                    ),
                  ),
                ),
                error: (err, _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: CampusEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: s.emptyResourcesTitle,
                    message: err.toString(),
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: CampusEmptyState(
                        icon: Icons.folder_open_outlined,
                        title: s.emptyResourcesTitle,
                        message: s.emptyResourcesMessage,
                      ),
                    );
                  }
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = items[index];
                        final isSaved = downloadedIds.contains(item.id);
                        return _ResourceGridCard(
                          item: item,
                          isSavedOffline: isSaved,
                          strings: s,
                          onTap: () {
                            if (onOpenResource != null) {
                              onOpenResource!(item);
                            } else {
                              unawaited(
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ResourceDetailScreen(
                                      resourceId: item.id,
                                    ),
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      }, childCount: items.length),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: 176,
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ResourceGridCard extends StatelessWidget {
  const _ResourceGridCard({
    required this.item,
    required this.isSavedOffline,
    required this.strings,
    required this.onTap,
  });

  final ResourceItem item;
  final bool isSavedOffline;
  final ResourcesStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CampusCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.description_outlined,
                color: CampusColors.electricPurple,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.title,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isSavedOffline)
                const Icon(
                  Icons.offline_pin,
                  size: 18,
                  color: CampusColors.success,
                ),
            ],
          ),
          if (item.courseName != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              item.courseName!,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (item.description != null) ...<Widget>[
            const SizedBox(height: 6),
            Expanded(
              child: Text(
                item.description!,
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
              const Icon(
                Icons.star_rounded,
                size: 16,
                color: CampusColors.warning,
              ),
              const SizedBox(width: 4),
              Text(
                item.avgRating.toStringAsFixed(1),
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(width: 12),
              const Icon(Icons.download_outlined, size: 16),
              const SizedBox(width: 4),
              Text('${item.downloadCount}', style: theme.textTheme.labelMedium),
              const Spacer(),
              Text(
                item.formattedSize,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
