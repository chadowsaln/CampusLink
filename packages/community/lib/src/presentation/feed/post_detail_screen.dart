import 'dart:async';

import 'package:campuslink_community/src/domain/entities/community_post.dart';
import 'package:campuslink_community/src/domain/entities/content_report.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/moderation/report_content_dialog.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Post discussion screen with reactions, comments composer, and reporting.
class PostDetailScreen extends ConsumerStatefulWidget {
  const PostDetailScreen({required this.postId, super.key});

  final String postId;

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final TextEditingController _commentController = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = CommunityStrings.of(context);
    final postAsync = ref.watch(postDetailProvider(widget.postId));
    final commentsAsync = ref.watch(postCommentsProvider(widget.postId));
    final isOnline = ref.watch(communityIsOnlineProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.postDetailTitle),
        actions: <Widget>[
          IconButton(
            tooltip: s.reportContent,
            icon: const Icon(Icons.flag_outlined),
            onPressed: isOnline
                ? () => unawaited(
                    ReportContentDialog.show(
                      context,
                      targetType: ReportTargetType.post,
                      targetId: widget.postId,
                    ),
                  )
                : null,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: postAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(16),
                child: CampusLoadingSkeleton(height: 160, borderRadius: 16),
              ),
              error: (err, _) => CampusEmptyState(
                icon: Icons.error_outline,
                title: s.postDetailTitle,
                message: err.toString(),
              ),
              data: (post) => ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  CampusCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          post.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          post.authorName ?? post.authorId,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: CampusColors.electricPurple),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          post.content,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (post.tags.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            children: post.tags
                                .map((t) => Chip(label: Text('#$t')))
                                .toList(growable: false),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: ReactionKind.values
                              .map(
                                (kind) => FilterChip(
                                  selected: post.userReaction == kind,
                                  label: Text(kind.name),
                                  onSelected: isOnline
                                      ? (_) => _toggleReaction(kind)
                                      : null,
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${s.commentsHeader} (${post.commentsCount})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  commentsAsync.when(
                    loading: () => const CampusLoadingSkeleton(
                      height: 68,
                      borderRadius: 12,
                    ),
                    error: (err, _) => Text(err.toString()),
                    data: (comments) => Column(
                      children: comments
                          .map(
                            (comment) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: CampusCard(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            comment.authorName ??
                                                comment.authorId,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.labelLarge,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(comment.content),
                                        ],
                                      ),
                                    ),
                                    if (isOnline)
                                      IconButton(
                                        iconSize: 18,
                                        icon: const Icon(Icons.flag_outlined),
                                        onPressed: () => unawaited(
                                          ReportContentDialog.show(
                                            context,
                                            targetType:
                                                ReportTargetType.comment,
                                            targetId: comment.id,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: CampusTextField(
                      controller: _commentController,
                      hint: s.commentHint,
                      enabled: isOnline && !_sending,
                      onSubmitted: (_) => _addComment(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: (isOnline && !_sending) ? _addComment : null,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleReaction(ReactionKind kind) {
    final session = ref.read(communitySessionProvider);
    unawaited(
      ref
          .read(campusCommunityRepositoryProvider)
          .toggleReaction(
            universityId: session.universityId,
            postId: widget.postId,
            userId: session.userId,
            kind: kind,
          )
          .then((_) {
            ref.invalidate(postDetailProvider(widget.postId));
            ref.invalidate(campusPostsProvider);
          }),
    );
  }

  Future<void> _addComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) {
      return;
    }
    setState(() => _sending = true);
    final session = ref.read(communitySessionProvider);
    final result = await ref
        .read(campusCommunityRepositoryProvider)
        .addComment(
          postId: widget.postId,
          authorId: session.userId,
          authorName: session.displayName,
          content: text,
        );
    if (!mounted) {
      return;
    }
    setState(() => _sending = false);
    result.fold(
      (_) {
        _commentController.clear();
        ref.invalidate(postCommentsProvider(widget.postId));
        ref.invalidate(postDetailProvider(widget.postId));
        ref.invalidate(campusPostsProvider);
      },
      (failure) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.userMessage))),
    );
  }
}
