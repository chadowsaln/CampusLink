import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:campuslink_resources/src/domain/entities/resource_item.dart';
import 'package:campuslink_resources/src/domain/entities/resource_rating.dart';
import 'package:campuslink_resources/src/presentation/l10n/resources_strings.dart';
import 'package:campuslink_resources/src/presentation/providers/resource_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Resource detail page with offline download, 1-5 star ratings & reviews,
/// and content reporting.
class ResourceDetailScreen extends ConsumerStatefulWidget {
  const ResourceDetailScreen({required this.resourceId, super.key});

  final String resourceId;

  @override
  ConsumerState<ResourceDetailScreen> createState() =>
      _ResourceDetailScreenState();
}

class _ResourceDetailScreenState extends ConsumerState<ResourceDetailScreen> {
  final TextEditingController _reviewController = TextEditingController();
  int _selectedStars = 5;
  bool _downloading = false;
  bool _submittingRating = false;

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ResourcesStrings.of(context);
    final detailAsync = ref.watch(resourceDetailProvider(widget.resourceId));
    final ratingsAsync = ref.watch(resourceRatingsProvider(widget.resourceId));
    final downloadedIds = ref.watch(downloadedResourceIdsProvider);
    final isOnline = ref.watch(resourcesIsOnlineProvider);
    final isDownloaded = downloadedIds.contains(widget.resourceId);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.hubTitle),
        actions: <Widget>[
          IconButton(
            tooltip: s.reportResource,
            icon: const Icon(Icons.flag_outlined),
            onPressed: isOnline ? () => _showReportDialog(context, s) : null,
          ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            children: <Widget>[
              CampusLoadingSkeleton(height: 160, borderRadius: 18),
              SizedBox(height: 16),
              CampusLoadingSkeleton(height: 120, borderRadius: 18),
            ],
          ),
        ),
        error: (err, _) => CampusEmptyState(
          icon: Icons.error_outline,
          title: s.emptyResourcesTitle,
          message: err.toString(),
        ),
        data: (item) => ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            _buildHeaderCard(context, item, isDownloaded, isOnline, s),
            const SizedBox(height: 16),
            _buildRatingComposer(context, isOnline, s),
            const SizedBox(height: 16),
            Text(
              s.ratingsHeader,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            ratingsAsync.when(
              loading: () =>
                  const CampusLoadingSkeleton(height: 80, borderRadius: 14),
              error: (err, _) => Text(err.toString()),
              data: (ratings) => _buildRatingsList(context, ratings),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard(
    BuildContext context,
    ResourceItem item,
    bool isDownloaded,
    bool isOnline,
    ResourcesStrings s,
  ) {
    final theme = Theme.of(context);
    return CampusCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(item.title, style: theme.textTheme.titleLarge),
              ),
              if (isDownloaded)
                Chip(
                  avatar: const Icon(
                    Icons.offline_pin,
                    size: 16,
                    color: CampusColors.success,
                  ),
                  label: Text(s.savedOfflineBadge),
                ),
            ],
          ),
          if (item.description != null &&
              item.description!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(item.description!, style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: <Widget>[
              if (item.courseName != null)
                Chip(
                  avatar: const Icon(Icons.book_outlined, size: 16),
                  label: Text(item.courseName!),
                ),
              Chip(
                avatar: const Icon(Icons.insert_drive_file_outlined, size: 16),
                label: Text('${item.fileName} (${item.formattedSize})'),
              ),
              Chip(
                avatar: const Icon(
                  Icons.star_rounded,
                  size: 16,
                  color: CampusColors.warning,
                ),
                label: Text(
                  '${item.avgRating.toStringAsFixed(1)} (${item.ratingsCount})',
                ),
              ),
              Chip(
                avatar: const Icon(Icons.download_outlined, size: 16),
                label: Text('${item.downloadCount} ${s.downloadsLabel}'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          CampusButton(
            label: isDownloaded ? s.openOfflineFile : s.downloadForOffline,
            icon: isDownloaded
                ? Icons.offline_pin_outlined
                : Icons.download_for_offline_outlined,
            isLoading: _downloading,
            expands: true,
            onPressed: (!isDownloaded && !isOnline)
                ? null
                : () => _handleDownloadOrOpen(item, isDownloaded, s),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingComposer(
    BuildContext context,
    bool isOnline,
    ResourcesStrings s,
  ) {
    return CampusCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(s.addRating, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(
            children: List<Widget>.generate(5, (index) {
              final starValue = index + 1;
              return IconButton(
                key: ValueKey<String>('rating-star-$starValue'),
                onPressed: isOnline
                    ? () => setState(() => _selectedStars = starValue)
                    : null,
                icon: Icon(
                  starValue <= _selectedStars
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: CampusColors.warning,
                ),
              );
            }),
          ),
          CampusTextField(
            controller: _reviewController,
            hint: s.reviewHint,
            maxLines: 2,
            enabled: isOnline,
          ),
          const SizedBox(height: 12),
          CampusButton(
            label: s.submitRating,
            icon: Icons.send_outlined,
            isLoading: _submittingRating,
            onPressed: (!isOnline || _submittingRating)
                ? null
                : () => _submitRating(s),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingsList(BuildContext context, List<ResourceRating> ratings) {
    if (ratings.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      children: ratings
          .map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CampusCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            r.reviewerName ?? r.userId,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        Row(
                          children: List<Widget>.generate(
                            r.rating,
                            (_) => const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: CampusColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (r.review != null && r.review!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(r.review!),
                    ],
                  ],
                ),
              ),
            ),
          )
          .toList(growable: false),
    );
  }

  Future<void> _handleDownloadOrOpen(
    ResourceItem item,
    bool isDownloaded,
    ResourcesStrings s,
  ) async {
    if (isDownloaded) {
      final result = await ref
          .read(resourceRepositoryProvider)
          .readOfflineFileBytes(item.id);
      if (!mounted) {
        return;
      }
      final bytesLen = result.valueOrNull?.length ?? item.fileSizeBytes;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${item.fileName} ($bytesLen bytes)')),
      );
      return;
    }

    setState(() => _downloading = true);
    final session = ref.read(resourceSessionProvider);
    final result = await ref
        .read(resourceRepositoryProvider)
        .downloadForOffline(universityId: session.universityId, resource: item);

    if (!mounted) {
      return;
    }
    setState(() => _downloading = false);
    result.fold(
      (_) {
        ref.invalidate(resourceDetailProvider(widget.resourceId));
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.downloadedSuccess)));
      },
      (failure) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.userMessage)));
      },
    );
  }

  Future<void> _submitRating(ResourcesStrings s) async {
    setState(() => _submittingRating = true);
    final session = ref.read(resourceSessionProvider);
    final result = await ref
        .read(resourceRepositoryProvider)
        .rateResource(
          resourceId: widget.resourceId,
          userId: session.userId,
          reviewerName: session.displayName,
          rating: _selectedStars,
          review: _reviewController.text.trim().isEmpty
              ? null
              : _reviewController.text.trim(),
        );

    if (!mounted) {
      return;
    }
    setState(() => _submittingRating = false);
    result.fold(
      (_) {
        _reviewController.clear();
        ref.invalidate(resourceRatingsProvider(widget.resourceId));
        ref.invalidate(resourceDetailProvider(widget.resourceId));
        ref.invalidate(resourceItemsProvider);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.ratingSubmitted)));
      },
      (failure) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.userMessage)));
      },
    );
  }

  Future<void> _showReportDialog(
    BuildContext context,
    ResourcesStrings s,
  ) async {
    final reasonCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.reportResource),
        content: CampusTextField(
          controller: reasonCtrl,
          hint: s.reportReasonHint,
          maxLines: 3,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.submitReport),
          ),
        ],
      ),
    );

    if (submitted == true && reasonCtrl.text.trim().isNotEmpty) {
      final session = ref.read(resourceSessionProvider);
      await ref
          .read(resourceRepositoryProvider)
          .reportResource(
            reporterId: session.userId,
            universityId: session.universityId,
            resourceId: widget.resourceId,
            reason: reasonCtrl.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(
          this.context,
        ).showSnackBar(SnackBar(content: Text(s.reportSubmitted)));
      }
    }
    reasonCtrl.dispose();
  }
}
