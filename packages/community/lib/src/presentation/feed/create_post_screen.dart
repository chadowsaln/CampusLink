import 'package:campuslink_community/src/domain/entities/community_post.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Post composer supporting seamless offline drafting in Drift (`LocalPostDrafts`).
class CreatePostScreen extends ConsumerStatefulWidget {
  const CreatePostScreen({this.initialDraft, super.key});

  final PostDraft? initialDraft;

  @override
  ConsumerState<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends ConsumerState<CreatePostScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController = TextEditingController(
    text: widget.initialDraft?.title ?? '',
  );
  late final TextEditingController _bodyController = TextEditingController(
    text: widget.initialDraft?.content ?? '',
  );
  late final TextEditingController _tagsController = TextEditingController(
    text: widget.initialDraft?.tags.join(', ') ?? '',
  );

  bool _submitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  List<String> _parseTags() {
    return _tagsController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final s = CommunityStrings.of(context);
    final isOnline = ref.watch(communityIsOnlineProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.createPostTitle)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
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
                    Expanded(child: Text(s.offlineDraftNotice)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            CampusTextField(
              controller: _titleController,
              label: s.postTitleLabel,
              validator: (val) => (val == null || val.trim().length < 3)
                  ? s.postTitleLabel
                  : null,
            ),
            const SizedBox(height: 12),
            CampusTextField(
              controller: _bodyController,
              label: s.postBodyLabel,
              maxLines: 6,
              validator: (val) =>
                  (val == null || val.trim().isEmpty) ? s.postBodyLabel : null,
            ),
            const SizedBox(height: 12),
            CampusTextField(controller: _tagsController, label: s.tagsLabel),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                Expanded(
                  child: CampusButton(
                    key: const ValueKey<String>('save-draft-button'),
                    label: s.saveAsDraft,
                    icon: Icons.save_outlined,
                    variant: isOnline
                        ? CampusButtonVariant.outline
                        : CampusButtonVariant.primary,
                    isLoading: _submitting && !isOnline,
                    onPressed: _submitting ? null : () => _saveDraft(s),
                  ),
                ),
                if (isOnline) ...<Widget>[
                  const SizedBox(width: 12),
                  Expanded(
                    child: CampusButton(
                      key: const ValueKey<String>('publish-post-button'),
                      label: s.publishPost,
                      icon: Icons.send_outlined,
                      isLoading: _submitting,
                      onPressed: _submitting ? null : () => _publishOnline(s),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveDraft(CommunityStrings s) async {
    setState(() => _submitting = true);
    final session = ref.read(communitySessionProvider);
    final result = await ref
        .read(campusCommunityRepositoryProvider)
        .saveDraft(
          draftId: widget.initialDraft?.id,
          universityId: session.universityId,
          authorId: session.userId,
          title: _titleController.text.trim(),
          content: _bodyController.text.trim(),
          tags: _parseTags(),
        );
    if (!mounted) {
      return;
    }
    setState(() => _submitting = false);
    result.fold(
      (_) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.draftSavedToast)));
        Navigator.of(context).pop(true);
      },
      (failure) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.userMessage))),
    );
  }

  Future<void> _publishOnline(CommunityStrings s) async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _submitting = true);
    final session = ref.read(communitySessionProvider);
    final repo = ref.read(campusCommunityRepositoryProvider);

    final result = await repo.createPost(
      universityId: session.universityId,
      authorId: session.userId,
      authorName: session.displayName,
      title: _titleController.text.trim(),
      content: _bodyController.text.trim(),
      tags: _parseTags(),
    );

    if (!mounted) {
      return;
    }
    setState(() => _submitting = false);
    await result.fold(
      (post) async {
        if (widget.initialDraft != null) {
          await repo.deleteDraft(widget.initialDraft!.id);
        }
        ref.invalidate(campusPostsProvider);
        if (mounted) {
          Navigator.of(context).pop(post);
        }
      },
      (failure) async {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.userMessage)));
      },
    );
  }
}
