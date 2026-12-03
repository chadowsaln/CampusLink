import 'dart:async';

import 'package:campuslink_community/src/domain/entities/announcement.dart';
import 'package:campuslink_community/src/domain/entities/community_post.dart';
import 'package:campuslink_community/src/domain/entities/content_report.dart';
import 'package:campuslink_community/src/presentation/events/announcements_banner.dart';
import 'package:campuslink_community/src/presentation/events/campus_events_screen.dart';
import 'package:campuslink_community/src/presentation/feed/create_post_screen.dart';
import 'package:campuslink_community/src/presentation/feed/post_detail_screen.dart';
import 'package:campuslink_community/src/presentation/groups/study_groups_list_screen.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/moderation/moderator_queue_screen.dart';
import 'package:campuslink_community/src/presentation/moderation/report_content_dialog.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Main Campus Community hub uniting official announcements, offline post drafts
/// (`LocalPostDrafts`), university-isolated feed, Study Groups, Events, and
/// role-gated Moderation Queue.
class CampusFeedScreen extends ConsumerWidget {
  const CampusFeedScreen({
    this.onOpenGroups,
    this.onOpenEvents,
    this.onOpenModeration,
    this.onOpenPost,
    this.onOpenCreatePost,
    super.key,
  });

  final VoidCallback? onOpenGroups;
  final VoidCallback? onOpenEvents;
  final VoidCallback? onOpenModeration;
  final void Function(CommunityPost post)? onOpenPost;
  final VoidCallback? onOpenCreatePost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = CommunityStrings.of(context);
    final session = ref.watch(communitySessionProvider);
    final isOnline = ref.watch(communityIsOnlineProvider);
    final announcementsAsync = ref.watch(campusAnnouncementsProvider);
    final postsAsync = ref.watch(campusPostsProvider);
    final draftsAsync = ref.watch(postDraftsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.communityTitle),
        actions: <Widget>[
          IconButton(
            tooltip: s.studyGroupsTitle,
            icon: const Icon(Icons.groups_outlined),
            onPressed: () {
              if (onOpenGroups != null) {
                onOpenGroups!();
              } else {
                unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const StudyGroupsListScreen(),
                    ),
                  ),
                );
              }
            },
          ),
          IconButton(
            tooltip: s.eventsTitle,
            icon: const Icon(Icons.event_outlined),
            onPressed: () {
              if (onOpenEvents != null) {
                onOpenEvents!();
              } else {
                unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CampusEventsScreen(),
                    ),
                  ),
                );
              }
            },
          ),
          if (session.isModerator)
            IconButton(
              key: const ValueKey<String>('moderator-queue-button'),
              tooltip: s.moderationTitle,
              icon: const Icon(Icons.shield_outlined),
              onPressed: () {
                if (onOpenModeration != null) {
                  onOpenModeration!();
                } else {
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ModeratorQueueScreen(),
                      ),
                    ),
                  );
                }
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (onOpenCreatePost != null) {
            onOpenCreatePost!();
          } else {
            unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CreatePostScreen(),
                ),
              ),
            );
          }
        },
        icon: const Icon(Icons.edit_outlined),
        label: Text(s.newPost),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(campusAnnouncementsProvider);
          ref.invalidate(campusPostsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: <Widget>[
            // Quick section pills
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ActionChip(
                  avatar: const Icon(Icons.groups_outlined, size: 18),
                  label: Text(s.studyGroupsTitle),
                  onPressed: () {
                    if (onOpenGroups != null) {
                      onOpenGroups!();
                    } else {
                      unawaited(
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const StudyGroupsListScreen(),
                          ),
                        ),
                      );
                    }
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.event_outlined, size: 18),
                  label: Text(s.eventsTitle),
                  onPressed: () {
                    if (onOpenEvents != null) {
                      onOpenEvents!();
                    } else {
                      unawaited(
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CampusEventsScreen(),
                          ),
                        ),
                      );
                    }
                  },
                ),
                if (session.isModerator)
                  ActionChip(
                    avatar: const Icon(Icons.shield_outlined, size: 18),
                    label: Text(s.moderationTitle),
                    onPressed: () {
                      if (onOpenModeration != null) {
                        onOpenModeration!();
                      } else {
                        unawaited(
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ModeratorQueueScreen(),
                            ),
                          ),
                        );
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            announcementsAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (List<Announcement> items) =>
                  AnnouncementsBanner(announcements: items),
            ),
            draftsAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (drafts) {
                if (drafts.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: CampusCard(
                    color: CampusColors.info.withValues(alpha: 0.12),
                    borderColor: CampusColors.info,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            const Icon(
                              Icons.drafts_outlined,
                              color: CampusColors.info,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${s.draftsBannerTitle} (${drafts.length})',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ...drafts.map(
                          (draft) => Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    draft.title.isEmpty
                                        ? draft.content
                                        : draft.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                CampusButton(
                                  label: s.publishDraft,
                                  size: CampusButtonSize.small,
                                  onPressed: isOnline
                                      ? () => unawaited(
                                          ref
                                              .read(
                                                campusCommunityRepositoryProvider,
                                              )
                                              .publishDraft(
                                                draft: draft,
                                                authorName: session.displayName,
                                              )
                                              .then(
                                                (_) => ref.invalidate(
                                                  campusPostsProvider,
                                                ),
                                              ),
                                        )
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            postsAsync.when(
              loading: () => const Column(
                children: <Widget>[
                  CampusLoadingSkeleton(height: 128, borderRadius: 16),
                  SizedBox(height: 12),
                  CampusLoadingSkeleton(height: 128, borderRadius: 16),
                ],
              ),
              error: (err, _) => CampusEmptyState(
                icon: Icons.cloud_off_outlined,
                title: s.emptyFeedTitle,
                message: err.toString(),
              ),
              data: (posts) {
                if (posts.isEmpty) {
                  return CampusEmptyState(
                    icon: Icons.forum_outlined,
                    title: s.emptyFeedTitle,
                    message: s.emptyFeedMessage,
                  );
                }
                return Column(
                  children: posts
                      .map(
                        (post) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _PostFeedCard(
                            post: post,
                            isOnline: isOnline,
                            onTap: () {
                              if (onOpenPost != null) {
                                onOpenPost!(post);
                              } else {
                                unawaited(
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          PostDetailScreen(postId: post.id),
                                    ),
                                  ),
                                );
                              }
                            },
                            onReact: () {
                              unawaited(
                                ref
                                    .read(campusCommunityRepositoryProvider)
                                    .toggleReaction(
                                      universityId: session.universityId,
                                      postId: post.id,
                                      userId: session.userId,
                                      kind: ReactionKind.like,
                                    )
                                    .then(
                                      (_) =>
                                          ref.invalidate(campusPostsProvider),
                                    ),
                              );
                            },
                            onReport: () => unawaited(
                              ReportContentDialog.show(
                                context,
                                targetType: ReportTargetType.post,
                                targetId: post.id,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(growable: false),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PostFeedCard extends StatelessWidget {
  const _PostFeedCard({
    required this.post,
    required this.isOnline,
    required this.onTap,
    required this.onReact,
    required this.onReport,
  });

  final CommunityPost post;
  final bool isOnline;
  final VoidCallback onTap;
  final VoidCallback onReact;
  final VoidCallback onReport;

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
              Expanded(
                child: Text(post.title, style: theme.textTheme.titleMedium),
              ),
              if (post.isPinned) const Icon(Icons.push_pin_outlined, size: 16),
              if (isOnline)
                IconButton(
                  iconSize: 18,
                  onPressed: onReport,
                  icon: const Icon(Icons.flag_outlined),
                ),
            ],
          ),
          Text(
            post.authorName ?? post.authorId,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            post.content,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
          if (post.tags.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: post.tags
                  .map((t) => Chip(label: Text('#$t')))
                  .toList(growable: false),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              TextButton.icon(
                onPressed: isOnline ? onReact : null,
                icon: Icon(
                  post.userReaction != null
                      ? Icons.thumb_up_alt
                      : Icons.thumb_up_alt_outlined,
                  size: 16,
                ),
                label: Text('${post.likesCount}'),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.mode_comment_outlined, size: 16),
              const SizedBox(width: 4),
              Text('${post.commentsCount}', style: theme.textTheme.labelMedium),
            ],
          ),
        ],
      ),
    );
  }
}
