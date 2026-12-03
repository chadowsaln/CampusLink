import 'package:meta/meta.dart';

enum ReactionKind {
  like,
  helpful,
  celebrate,
  insightful;

  static ReactionKind fromString(String? raw) {
    return switch (raw) {
      'helpful' => ReactionKind.helpful,
      'celebrate' => ReactionKind.celebrate,
      'insightful' => ReactionKind.insightful,
      _ => ReactionKind.like,
    };
  }
}

enum PostModerationStatus {
  pending,
  approved,
  rejected,
  flagged;

  static PostModerationStatus fromString(String? raw) {
    return switch (raw) {
      'pending' => PostModerationStatus.pending,
      'rejected' => PostModerationStatus.rejected,
      'flagged' => PostModerationStatus.flagged,
      _ => PostModerationStatus.approved,
    };
  }
}

@immutable
class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.authorId,
    required this.universityId,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.authorName,
    this.facultyId,
    this.courseId,
    this.mediaPaths = const <String>[],
    this.tags = const <String>[],
    this.likesCount = 0,
    this.commentsCount = 0,
    this.isPinned = false,
    this.moderationStatus = PostModerationStatus.approved,
    this.userReaction,
    this.isDeleted = false,
  });

  final String id;
  final String authorId;
  final String? authorName;
  final String universityId;
  final String? facultyId;
  final String? courseId;
  final String title;
  final String content;
  final List<String> mediaPaths;
  final List<String> tags;
  final int likesCount;
  final int commentsCount;
  final bool isPinned;
  final PostModerationStatus moderationStatus;
  final ReactionKind? userReaction;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  CommunityPost copyWith({
    int? likesCount,
    int? commentsCount,
    bool? isPinned,
    PostModerationStatus? moderationStatus,
    ReactionKind? userReaction,
    bool clearReaction = false,
    DateTime? updatedAt,
  }) {
    return CommunityPost(
      id: id,
      authorId: authorId,
      authorName: authorName,
      universityId: universityId,
      facultyId: facultyId,
      courseId: courseId,
      title: title,
      content: content,
      mediaPaths: mediaPaths,
      tags: tags,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      isPinned: isPinned ?? this.isPinned,
      moderationStatus: moderationStatus ?? this.moderationStatus,
      userReaction: clearReaction ? null : (userReaction ?? this.userReaction),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted,
    );
  }

  factory CommunityPost.fromJson(Map<String, Object?> json) {
    return CommunityPost(
      id: (json['id'] as String?) ?? '',
      authorId: (json['author_id'] as String?) ?? '',
      authorName: json['author_name'] as String?,
      universityId: (json['university_id'] as String?) ?? '',
      facultyId: json['faculty_id'] as String?,
      courseId: json['course_id'] as String?,
      title: (json['title'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      mediaPaths: ((json['media_paths'] as List<Object?>?) ?? const <Object?>[])
          .map((e) => e.toString())
          .toList(growable: false),
      tags: ((json['tags'] as List<Object?>?) ?? const <Object?>[])
          .map((e) => e.toString())
          .toList(growable: false),
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      isPinned: (json['is_pinned'] as bool?) ?? false,
      moderationStatus: PostModerationStatus.fromString(
        json['moderation_status'] as String?,
      ),
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse((json['updated_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      isDeleted: (json['is_deleted'] as bool?) ?? false,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'author_id': authorId,
    'author_name': authorName,
    'university_id': universityId,
    'faculty_id': facultyId,
    'course_id': courseId,
    'title': title,
    'content': content,
    'media_paths': mediaPaths,
    'tags': tags,
    'likes_count': likesCount,
    'comments_count': commentsCount,
    'is_pinned': isPinned,
    'moderation_status': moderationStatus.name,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_deleted': isDeleted,
  };
}

@immutable
class PostComment {
  const PostComment({
    required this.id,
    required this.postId,
    required this.authorId,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.authorName,
    this.parentCommentId,
    this.isDeleted = false,
  });

  final String id;
  final String postId;
  final String authorId;
  final String? authorName;
  final String? parentCommentId;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  factory PostComment.fromJson(Map<String, Object?> json) {
    return PostComment(
      id: (json['id'] as String?) ?? '',
      postId: (json['post_id'] as String?) ?? '',
      authorId: (json['author_id'] as String?) ?? '',
      authorName: json['author_name'] as String?,
      parentCommentId: json['parent_comment_id'] as String?,
      content: (json['content'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse((json['updated_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      isDeleted: (json['is_deleted'] as bool?) ?? false,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'post_id': postId,
    'author_id': authorId,
    'author_name': authorName,
    'parent_comment_id': parentCommentId,
    'content': content,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_deleted': isDeleted,
  };
}

/// Offline community post draft persisted locally in Drift (`LocalPostDrafts`).
@immutable
class PostDraft {
  const PostDraft({
    required this.id,
    required this.universityId,
    required this.authorId,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.tags = const <String>[],
    this.attachmentUrls = const <String>[],
    this.isAnonymous = false,
  });

  final String id;
  final String universityId;
  final String authorId;
  final String title;
  final String content;
  final List<String> tags;
  final List<String> attachmentUrls;
  final bool isAnonymous;
  final DateTime createdAt;
  final DateTime updatedAt;
}
