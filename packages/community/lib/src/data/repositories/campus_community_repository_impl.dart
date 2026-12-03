import 'package:campuslink_community/src/data/datasources/community_remote_datasource.dart';
import 'package:campuslink_community/src/data/datasources/local_post_drafts_datasource.dart';
import 'package:campuslink_community/src/domain/entities/announcement.dart';
import 'package:campuslink_community/src/domain/entities/campus_event.dart';
import 'package:campuslink_community/src/domain/entities/community_post.dart';
import 'package:campuslink_community/src/domain/entities/content_report.dart';
import 'package:campuslink_community/src/domain/repositories/campus_community_repository.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:uuid/uuid.dart';

/// Concrete Campus Community repository enforcing `university_id` isolation,
/// offline post drafts in Drift (`LocalPostDrafts`), and moderator role gating.
class CampusCommunityRepositoryImpl implements CampusCommunityRepository {
  CampusCommunityRepositoryImpl({
    required CommunityRemoteDataSource remote,
    required LocalPostDraftsDataSource draftsDataSource,
  }) : _remote = remote,
       _drafts = draftsDataSource;

  final CommunityRemoteDataSource _remote;
  final LocalPostDraftsDataSource _drafts;
  static const Uuid _uuid = Uuid();

  static bool _canModerate(String role) =>
      role == 'moderator' ||
      role == 'university_admin' ||
      role == 'super_admin';

  @override
  Future<Result<List<Announcement>>> listAnnouncements({
    required String universityId,
  }) {
    return Result.guard<List<Announcement>>(
      () => _remote.fetchAnnouncements(universityId: universityId),
    );
  }

  @override
  Future<Result<List<CampusEvent>>> listEvents({required String universityId}) {
    return Result.guard<List<CampusEvent>>(
      () => _remote.fetchEvents(universityId: universityId),
    );
  }

  @override
  Future<Result<List<CommunityPost>>> listPosts({
    required String universityId,
    String? tag,
  }) {
    return Result.guard<List<CommunityPost>>(
      () => _remote.fetchPosts(universityId: universityId, tag: tag),
    );
  }

  @override
  Future<Result<CommunityPost>> getPostById({
    required String universityId,
    required String postId,
  }) {
    return Result.guard<CommunityPost>(() async {
      final post = await _remote.fetchPostById(
        universityId: universityId,
        postId: postId,
      );
      if (post == null) {
        throw const ValidationFailure(
          'Post not found in your university feed.',
          code: 'not_found',
          statusCode: 404,
        );
      }
      return post;
    });
  }

  @override
  Future<Result<CommunityPost>> createPost({
    required String universityId,
    required String authorId,
    required String title,
    required String content,
    String? authorName,
    List<String> tags = const <String>[],
  }) {
    if (title.trim().length < 3 || content.trim().isEmpty) {
      return Future<Result<CommunityPost>>.value(
        const Result<CommunityPost>.err(
          ValidationFailure('Post title and content are required.'),
        ),
      );
    }
    return Result.guard<CommunityPost>(
      () => _remote.createPost(
        universityId: universityId,
        authorId: authorId,
        authorName: authorName,
        title: title,
        content: content,
        tags: tags,
      ),
    );
  }

  @override
  Future<Result<PostDraft>> saveDraft({
    required String universityId,
    required String authorId,
    required String title,
    required String content,
    String? draftId,
    List<String> tags = const <String>[],
    bool isAnonymous = false,
  }) {
    if (title.trim().isEmpty && content.trim().isEmpty) {
      return Future<Result<PostDraft>>.value(
        const Result<PostDraft>.err(
          ValidationFailure('Write a title or body before saving a draft.'),
        ),
      );
    }
    return Result.guard<PostDraft>(() async {
      final now = DateTime.now().toUtc();
      final draft = PostDraft(
        id: draftId ?? _uuid.v4(),
        universityId: universityId,
        authorId: authorId,
        title: title.trim(),
        content: content.trim(),
        tags: tags,
        isAnonymous: isAnonymous,
        createdAt: now,
        updatedAt: now,
      );
      await _drafts.saveDraft(draft);
      return draft;
    });
  }

  @override
  Stream<List<PostDraft>> watchDrafts({
    required String universityId,
    required String authorId,
  }) {
    return _drafts.watchDrafts(universityId: universityId, authorId: authorId);
  }

  @override
  Future<Result<void>> deleteDraft(String draftId) {
    return Result.guard<void>(() => _drafts.deleteDraft(draftId));
  }

  @override
  Future<Result<CommunityPost>> publishDraft({
    required PostDraft draft,
    String? authorName,
  }) {
    return Result.guard<CommunityPost>(() async {
      final published = await _remote.createPost(
        universityId: draft.universityId,
        authorId: draft.authorId,
        authorName: authorName,
        title: draft.title.isEmpty ? 'Campus Update' : draft.title,
        content: draft.content,
        tags: draft.tags,
      );
      await _drafts.deleteDraft(draft.id);
      return published;
    });
  }

  @override
  Future<Result<List<PostComment>>> listComments(String postId) {
    return Result.guard<List<PostComment>>(() => _remote.fetchComments(postId));
  }

  @override
  Future<Result<PostComment>> addComment({
    required String postId,
    required String authorId,
    required String content,
    String? authorName,
    String? parentCommentId,
  }) {
    if (content.trim().isEmpty) {
      return Future<Result<PostComment>>.value(
        const Result<PostComment>.err(
          ValidationFailure('Comment cannot be empty.'),
        ),
      );
    }
    return Result.guard<PostComment>(
      () => _remote.addComment(
        postId: postId,
        authorId: authorId,
        authorName: authorName,
        content: content,
        parentCommentId: parentCommentId,
      ),
    );
  }

  @override
  Future<Result<CommunityPost>> toggleReaction({
    required String universityId,
    required String postId,
    required String userId,
    required ReactionKind kind,
  }) {
    return Result.guard<CommunityPost>(
      () => _remote.toggleReaction(
        universityId: universityId,
        postId: postId,
        userId: userId,
        kind: kind,
      ),
    );
  }

  @override
  Future<Result<ContentReport>> submitReport({
    required String reporterId,
    required String universityId,
    required ReportTargetType targetType,
    required String targetId,
    required String reason,
    String? details,
  }) {
    if (reason.trim().isEmpty) {
      return Future<Result<ContentReport>>.value(
        const Result<ContentReport>.err(
          ValidationFailure('Please provide a reason for your report.'),
        ),
      );
    }
    return Result.guard<ContentReport>(
      () => _remote.submitReport(
        reporterId: reporterId,
        universityId: universityId,
        targetType: targetType,
        targetId: targetId,
        reason: reason,
        details: details,
      ),
    );
  }

  @override
  Future<Result<List<ContentReport>>> listModerationReports({
    required String universityId,
    required String actorRole,
    ReportStatus? statusFilter,
  }) {
    if (!_canModerate(actorRole)) {
      return Future<Result<List<ContentReport>>>.value(
        const Result<List<ContentReport>>.err(
          AuthFailure(
            'Moderation queue is restricted to university moderators and admins.',
            code: 'forbidden',
            statusCode: 403,
          ),
        ),
      );
    }
    return Result.guard<List<ContentReport>>(
      () => _remote.fetchReports(
        universityId: universityId,
        statusFilter: statusFilter,
      ),
    );
  }

  @override
  Future<Result<ContentReport>> updateReportStatus({
    required String universityId,
    required String reportId,
    required String moderatorId,
    required String moderatorRole,
    required ReportStatus newStatus,
  }) {
    if (!_canModerate(moderatorRole)) {
      return Future<Result<ContentReport>>.value(
        const Result<ContentReport>.err(
          AuthFailure(
            'Only moderators and university admins can update report status.',
            code: 'forbidden',
            statusCode: 403,
          ),
        ),
      );
    }
    return Result.guard<ContentReport>(
      () => _remote.updateReportStatus(
        universityId: universityId,
        reportId: reportId,
        moderatorId: moderatorId,
        newStatus: newStatus,
      ),
    );
  }
}
