import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_community/src/domain/entities/announcement.dart';
import 'package:campuslink_community/src/domain/entities/campus_event.dart';
import 'package:campuslink_community/src/domain/entities/community_post.dart';
import 'package:campuslink_community/src/domain/entities/content_report.dart';

/// Repository contract for Campus Community (feed, comments, reactions, offline drafts,
/// announcements, events, reporting & moderation queue).
abstract interface class CampusCommunityRepository {
  Future<Result<List<Announcement>>> listAnnouncements({
    required String universityId,
  });

  Future<Result<List<CampusEvent>>> listEvents({required String universityId});

  Future<Result<List<CommunityPost>>> listPosts({
    required String universityId,
    String? tag,
  });

  Future<Result<CommunityPost>> getPostById({
    required String universityId,
    required String postId,
  });

  Future<Result<CommunityPost>> createPost({
    required String universityId,
    required String authorId,
    required String title,
    required String content,
    String? authorName,
    List<String> tags = const <String>[],
  });

  /// Saves a post draft locally in Drift (`LocalPostDrafts`) when offline or saved by user.
  Future<Result<PostDraft>> saveDraft({
    required String universityId,
    required String authorId,
    required String title,
    required String content,
    String? draftId,
    List<String> tags = const <String>[],
    bool isAnonymous = false,
  });

  Stream<List<PostDraft>> watchDrafts({
    required String universityId,
    required String authorId,
  });

  Future<Result<void>> deleteDraft(String draftId);

  /// Publishes a locally saved Drift draft once online and deletes the draft.
  Future<Result<CommunityPost>> publishDraft({
    required PostDraft draft,
    String? authorName,
  });

  Future<Result<List<PostComment>>> listComments(String postId);

  Future<Result<PostComment>> addComment({
    required String postId,
    required String authorId,
    required String content,
    String? authorName,
    String? parentCommentId,
  });

  Future<Result<CommunityPost>> toggleReaction({
    required String universityId,
    required String postId,
    required String userId,
    required ReactionKind kind,
  });

  Future<Result<ContentReport>> submitReport({
    required String reporterId,
    required String universityId,
    required ReportTargetType targetType,
    required String targetId,
    required String reason,
    String? details,
  });

  Future<Result<List<ContentReport>>> listModerationReports({
    required String universityId,
    required String actorRole,
    ReportStatus? statusFilter,
  });

  Future<Result<ContentReport>> updateReportStatus({
    required String universityId,
    required String reportId,
    required String moderatorId,
    required String moderatorRole,
    required ReportStatus newStatus,
  });
}
