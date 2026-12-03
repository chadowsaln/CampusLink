import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:campuslink_community/src/domain/entities/announcement.dart';
import 'package:campuslink_community/src/domain/entities/campus_event.dart';
import 'package:campuslink_community/src/domain/entities/chat_message.dart';
import 'package:campuslink_community/src/domain/entities/community_post.dart';
import 'package:campuslink_community/src/domain/entities/content_report.dart';
import 'package:campuslink_community/src/domain/entities/study_group.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

typedef CommunityIdTokenProvider = Future<String?> Function();

/// Cloud backend contract for Study Groups, Realtime Chat, Feed, Events,
/// Announcements, and Moderation Reports (backed by Firebase Firestore + Functions).
abstract interface class CommunityRemoteDataSource {
  // Study Groups & Chat
  Future<List<StudyGroup>> fetchGroups({
    required String universityId,
    required String userId,
    String? courseId,
  });

  Future<StudyGroup> createGroup({
    required String universityId,
    required String creatorId,
    required String name,
    String? creatorName,
    String? description,
    String? courseId,
    String? courseName,
    bool isPrivate = false,
  });

  Future<StudyGroup> joinPublicGroup({
    required String universityId,
    required String groupId,
    required String userId,
    String? displayName,
  });

  Future<StudyGroup> joinGroupByInviteCode({
    required String universityId,
    required String inviteCode,
    required String userId,
    String? displayName,
  });

  Future<List<GroupMember>> fetchGroupMembers(String groupId);

  Future<GroupMember> updateMemberRole({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required GroupMemberRole newRole,
  });

  Future<GroupMember> muteMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required DateTime? mutedUntil,
  });

  Future<void> removeMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
  });

  Future<List<ChatMessage>> fetchMessages(String conversationId);

  Stream<ChatMessage> liveMessagesStream(String conversationId);

  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    required String content,
    String? senderName,
    ChatMessageType messageType = ChatMessageType.text,
    String? attachmentPath,
    String? replyToId,
  });

  // Campus Community (Feed, Comments, Reactions, Events, Announcements, Reports)
  Future<List<Announcement>> fetchAnnouncements({required String universityId});

  Future<List<CampusEvent>> fetchEvents({required String universityId});

  Future<List<CommunityPost>> fetchPosts({
    required String universityId,
    String? tag,
  });

  Future<CommunityPost?> fetchPostById({
    required String universityId,
    required String postId,
  });

  Future<CommunityPost> createPost({
    required String universityId,
    required String authorId,
    required String title,
    required String content,
    String? authorName,
    List<String> tags = const <String>[],
  });

  Future<List<PostComment>> fetchComments(String postId);

  Future<PostComment> addComment({
    required String postId,
    required String authorId,
    required String content,
    String? authorName,
    String? parentCommentId,
  });

  Future<CommunityPost> toggleReaction({
    required String universityId,
    required String postId,
    required String userId,
    required ReactionKind kind,
  });

  Future<ContentReport> submitReport({
    required String reporterId,
    required String universityId,
    required ReportTargetType targetType,
    required String targetId,
    required String reason,
    String? details,
  });

  Future<List<ContentReport>> fetchReports({
    required String universityId,
    ReportStatus? statusFilter,
  });

  Future<ContentReport> updateReportStatus({
    required String universityId,
    required String reportId,
    required String moderatorId,
    required ReportStatus newStatus,
  });
}

/// Firebase implementation communicating with Cloud Firestore REST API v1
/// and Cloud Functions (`joinStudyGroupByInviteCode`), respecting all
/// deterministic composite IDs defined in `firebase/firestore.rules`.
class FirebaseCommunityRemoteDataSource implements CommunityRemoteDataSource {
  FirebaseCommunityRemoteDataSource({
    required this.projectId,
    required this.getIdToken,
    http.Client? httpClient,
    this.firestoreBaseUrl,
    this.functionsBaseUrl,
  }) : _client = httpClient ?? http.Client();

  final String projectId;
  final CommunityIdTokenProvider getIdToken;
  final http.Client _client;
  final String? firestoreBaseUrl;
  final String? functionsBaseUrl;
  final StreamController<ChatMessage> _liveStream =
      StreamController<ChatMessage>.broadcast();
  static const Uuid _uuid = Uuid();

  String get _docsBase =>
      '${firestoreBaseUrl ?? 'https://firestore.googleapis.com'}/v1/projects/$projectId/databases/(default)/documents';

  String get _functionsBase =>
      functionsBaseUrl ?? 'https://us-central1-$projectId.cloudfunctions.net';

  Future<Map<String, String>> _headers() async {
    final token = await getIdToken();
    return <String, String>{
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<List<Map<String, Object?>>> _runQuery(
    Map<String, Object?> structuredQuery,
  ) async {
    final resp = await _client.post(
      Uri.parse('$_docsBase:runQuery'),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{'structuredQuery': structuredQuery}),
    );
    _assertOk(resp, 'runQuery');
    final rows = jsonDecode(resp.body) as List<Object?>;
    return rows
        .whereType<Map<String, Object?>>()
        .where((row) => row['document'] is Map<String, Object?>)
        .map((row) => _decodeDoc(row['document']! as Map<String, Object?>))
        .toList(growable: false);
  }

  @override
  Future<List<StudyGroup>> fetchGroups({
    required String universityId,
    required String userId,
    String? courseId,
  }) async {
    final docs = await _runQuery(<String, Object?>{
      'from': <Map<String, Object?>>[
        <String, Object?>{'collectionId': 'study_groups'},
      ],
      'where': <String, Object?>{
        'compositeFilter': <String, Object?>{
          'op': 'AND',
          'filters': <Map<String, Object?>>[
            _filter('university_id', 'EQUAL', universityId),
            _filter('is_deleted', 'EQUAL', false),
          ],
        },
      },
      'limit': 100,
    });
    return docs
        .map(StudyGroup.fromJson)
        .where((g) => courseId == null || g.courseId == courseId)
        .toList(growable: false);
  }

  @override
  Future<StudyGroup> createGroup({
    required String universityId,
    required String creatorId,
    required String name,
    String? creatorName,
    String? description,
    String? courseId,
    String? courseName,
    bool isPrivate = false,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final inviteCode = isPrivate ? _generateInviteCode() : null;
    final group = StudyGroup(
      id: id,
      universityId: universityId,
      courseId: courseId,
      courseName: courseName,
      createdBy: creatorId,
      name: name.trim(),
      description: description?.trim(),
      isPrivate: isPrivate,
      inviteCode: inviteCode,
      createdAt: now,
      updatedAt: now,
    );
    final resp = await _client.patch(
      Uri.parse('$_docsBase/study_groups/$id'),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(group.toJson()),
      }),
    );
    _assertOk(resp, 'createGroup');
    return group;
  }

  @override
  Future<StudyGroup> joinPublicGroup({
    required String universityId,
    required String groupId,
    required String userId,
    String? displayName,
  }) async {
    final memberDocId = '${groupId}_$userId';
    final now = DateTime.now().toUtc();
    final resp = await _client.patch(
      Uri.parse('$_docsBase/group_members/$memberDocId'),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(<String, Object?>{
          'id': memberDocId,
          'group_id': groupId,
          'user_id': userId,
          'display_name': displayName,
          'role': 'member',
          'joined_at': now.toIso8601String(),
          'muted_until': null,
        }),
      }),
    );
    _assertOk(resp, 'joinPublicGroup');
    final groupResp = await _client.get(
      Uri.parse('$_docsBase/study_groups/$groupId'),
      headers: await _headers(),
    );
    _assertOk(groupResp, 'getGroup');
    return StudyGroup.fromJson(
      _decodeDoc(jsonDecode(groupResp.body) as Map<String, Object?>),
    );
  }

  @override
  Future<StudyGroup> joinGroupByInviteCode({
    required String universityId,
    required String inviteCode,
    required String userId,
    String? displayName,
  }) async {
    final resp = await _client.post(
      Uri.parse('$_functionsBase/joinStudyGroupByInviteCode'),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'data': <String, Object?>{'invite_code': inviteCode.trim()},
      }),
    );
    _assertOk(resp, 'joinStudyGroupByInviteCode');
    final body = jsonDecode(resp.body) as Map<String, Object?>;
    final result = (body['result'] as Map<String, Object?>?) ?? body;
    final groupId = (result['group_id'] as String?) ?? '';
    final groupResp = await _client.get(
      Uri.parse('$_docsBase/study_groups/$groupId'),
      headers: await _headers(),
    );
    _assertOk(groupResp, 'getJoinedGroup');
    return StudyGroup.fromJson(
      _decodeDoc(jsonDecode(groupResp.body) as Map<String, Object?>),
    );
  }

  @override
  Future<List<GroupMember>> fetchGroupMembers(String groupId) async {
    final docs = await _runQuery(<String, Object?>{
      'from': <Map<String, Object?>>[
        <String, Object?>{'collectionId': 'group_members'},
      ],
      'where': _filter('group_id', 'EQUAL', groupId),
      'limit': 200,
    });
    return docs.map(GroupMember.fromJson).toList(growable: false);
  }

  @override
  Future<GroupMember> updateMemberRole({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required GroupMemberRole newRole,
  }) async {
    final memberDocId = '${groupId}_$targetUserId';
    final resp = await _client.patch(
      Uri.parse(
        '$_docsBase/group_members/$memberDocId?updateMask.fieldPaths=role',
      ),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(<String, Object?>{'role': newRole.name}),
      }),
    );
    _assertOk(resp, 'updateMemberRole');
    return GroupMember.fromJson(
      _decodeDoc(jsonDecode(resp.body) as Map<String, Object?>),
    );
  }

  @override
  Future<GroupMember> muteMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required DateTime? mutedUntil,
  }) async {
    final memberDocId = '${groupId}_$targetUserId';
    final resp = await _client.patch(
      Uri.parse(
        '$_docsBase/group_members/$memberDocId?updateMask.fieldPaths=muted_until',
      ),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(<String, Object?>{
          'muted_until': mutedUntil?.toUtc().toIso8601String(),
        }),
      }),
    );
    _assertOk(resp, 'muteMember');
    return GroupMember.fromJson(
      _decodeDoc(jsonDecode(resp.body) as Map<String, Object?>),
    );
  }

  @override
  Future<void> removeMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
  }) async {
    final memberDocId = '${groupId}_$targetUserId';
    final resp = await _client.delete(
      Uri.parse('$_docsBase/group_members/$memberDocId'),
      headers: await _headers(),
    );
    _assertOk(resp, 'removeMember');
  }

  @override
  Future<List<ChatMessage>> fetchMessages(String conversationId) async {
    final docs = await _runQuery(<String, Object?>{
      'from': <Map<String, Object?>>[
        <String, Object?>{'collectionId': 'messages'},
      ],
      'where': _filter('conversation_id', 'EQUAL', conversationId),
      'limit': 100,
    });
    final messages =
        docs.map(ChatMessage.fromJson).where((m) => !m.isDeleted).toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return messages;
  }

  @override
  Stream<ChatMessage> liveMessagesStream(String conversationId) {
    return _liveStream.stream.where(
      (msg) => msg.conversationId == conversationId,
    );
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    required String content,
    String? senderName,
    ChatMessageType messageType = ChatMessageType.text,
    String? attachmentPath,
    String? replyToId,
  }) async {
    final msgId = _uuid.v4();
    final now = DateTime.now().toUtc();
    final msg = ChatMessage(
      id: msgId,
      conversationId: conversationId,
      senderId: senderId,
      senderName: senderName,
      content: content.trim(),
      messageType: messageType,
      attachmentPath: attachmentPath,
      replyToId: replyToId,
      createdAt: now,
      updatedAt: now,
    );
    final resp = await _client.patch(
      Uri.parse('$_docsBase/messages/$msgId'),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(msg.toJson()),
      }),
    );
    _assertOk(resp, 'sendMessage');
    _liveStream.add(msg);
    return msg;
  }

  @override
  Future<List<Announcement>> fetchAnnouncements({
    required String universityId,
  }) async {
    final docs = await _runQuery(<String, Object?>{
      'from': <Map<String, Object?>>[
        <String, Object?>{'collectionId': 'announcements'},
      ],
      'where': <String, Object?>{
        'compositeFilter': <String, Object?>{
          'op': 'AND',
          'filters': <Map<String, Object?>>[
            _filter('university_id', 'EQUAL', universityId),
            _filter('is_deleted', 'EQUAL', false),
          ],
        },
      },
      'limit': 50,
    });
    return docs
        .map(Announcement.fromJson)
        .where((a) => !a.isExpired)
        .toList(growable: false);
  }

  @override
  Future<List<CampusEvent>> fetchEvents({required String universityId}) async {
    final docs = await _runQuery(<String, Object?>{
      'from': <Map<String, Object?>>[
        <String, Object?>{'collectionId': 'events'},
      ],
      'where': <String, Object?>{
        'compositeFilter': <String, Object?>{
          'op': 'AND',
          'filters': <Map<String, Object?>>[
            _filter('university_id', 'EQUAL', universityId),
            _filter('is_deleted', 'EQUAL', false),
          ],
        },
      },
      'limit': 50,
    });
    final events = docs.map(CampusEvent.fromJson).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return events;
  }

  @override
  Future<List<CommunityPost>> fetchPosts({
    required String universityId,
    String? tag,
  }) async {
    final docs = await _runQuery(<String, Object?>{
      'from': <Map<String, Object?>>[
        <String, Object?>{'collectionId': 'posts'},
      ],
      'where': <String, Object?>{
        'compositeFilter': <String, Object?>{
          'op': 'AND',
          'filters': <Map<String, Object?>>[
            _filter('university_id', 'EQUAL', universityId),
            _filter('is_deleted', 'EQUAL', false),
            _filter('moderation_status', 'EQUAL', 'approved'),
          ],
        },
      },
      'limit': 100,
    });
    return docs
        .map(CommunityPost.fromJson)
        .where((p) => tag == null || p.tags.contains(tag))
        .toList(growable: false);
  }

  @override
  Future<CommunityPost?> fetchPostById({
    required String universityId,
    required String postId,
  }) async {
    final resp = await _client.get(
      Uri.parse('$_docsBase/posts/$postId'),
      headers: await _headers(),
    );
    if (resp.statusCode == 404) {
      return null;
    }
    _assertOk(resp, 'fetchPostById');
    final post = CommunityPost.fromJson(
      _decodeDoc(jsonDecode(resp.body) as Map<String, Object?>),
    );
    if (post.universityId != universityId || post.isDeleted) {
      return null;
    }
    return post;
  }

  @override
  Future<CommunityPost> createPost({
    required String universityId,
    required String authorId,
    required String title,
    required String content,
    String? authorName,
    List<String> tags = const <String>[],
  }) async {
    final postId = _uuid.v4();
    final now = DateTime.now().toUtc();
    final post = CommunityPost(
      id: postId,
      authorId: authorId,
      authorName: authorName,
      universityId: universityId,
      title: title.trim(),
      content: content.trim(),
      tags: tags,
      createdAt: now,
      updatedAt: now,
    );
    final resp = await _client.patch(
      Uri.parse('$_docsBase/posts/$postId'),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(<String, Object?>{
          ...post.toJson(),
          'server_updated_at': now.toIso8601String(),
        }),
      }),
    );
    _assertOk(resp, 'createPost');
    return post;
  }

  @override
  Future<List<PostComment>> fetchComments(String postId) async {
    final docs = await _runQuery(<String, Object?>{
      'from': <Map<String, Object?>>[
        <String, Object?>{'collectionId': 'comments'},
      ],
      'where': <String, Object?>{
        'compositeFilter': <String, Object?>{
          'op': 'AND',
          'filters': <Map<String, Object?>>[
            _filter('post_id', 'EQUAL', postId),
            _filter('is_deleted', 'EQUAL', false),
          ],
        },
      },
      'limit': 200,
    });
    final list = docs.map(PostComment.fromJson).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  @override
  Future<PostComment> addComment({
    required String postId,
    required String authorId,
    required String content,
    String? authorName,
    String? parentCommentId,
  }) async {
    final commentId = _uuid.v4();
    final now = DateTime.now().toUtc();
    final comment = PostComment(
      id: commentId,
      postId: postId,
      authorId: authorId,
      authorName: authorName,
      parentCommentId: parentCommentId,
      content: content.trim(),
      createdAt: now,
      updatedAt: now,
    );
    final resp = await _client.patch(
      Uri.parse('$_docsBase/comments/$commentId'),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(comment.toJson()),
      }),
    );
    _assertOk(resp, 'addComment');
    return comment;
  }

  @override
  Future<CommunityPost> toggleReaction({
    required String universityId,
    required String postId,
    required String userId,
    required ReactionKind kind,
  }) async {
    // Deterministic Firestore composite ID: {user_id}_post_{post_id}
    final reactionId = '${userId}_post_$postId';
    final existing = await _client.get(
      Uri.parse('$_docsBase/reactions/$reactionId'),
      headers: await _headers(),
    );
    if (existing.statusCode == 200) {
      await _client.delete(
        Uri.parse('$_docsBase/reactions/$reactionId'),
        headers: await _headers(),
      );
    } else {
      await _client.patch(
        Uri.parse('$_docsBase/reactions/$reactionId'),
        headers: await _headers(),
        body: jsonEncode(<String, Object?>{
          'fields': _encodeFields(<String, Object?>{
            'id': reactionId,
            'user_id': userId,
            'target_type': 'post',
            'target_id': postId,
            'reaction_kind': kind.name,
            'created_at': DateTime.now().toUtc().toIso8601String(),
          }),
        }),
      );
    }
    final post = await fetchPostById(
      universityId: universityId,
      postId: postId,
    );
    if (post == null) {
      throw const ValidationFailure('Post not found.', code: 'not_found');
    }
    return post;
  }

  @override
  Future<ContentReport> submitReport({
    required String reporterId,
    required String universityId,
    required ReportTargetType targetType,
    required String targetId,
    required String reason,
    String? details,
  }) async {
    final reportId = _uuid.v4();
    final now = DateTime.now().toUtc();
    final report = ContentReport(
      id: reportId,
      reporterId: reporterId,
      universityId: universityId,
      targetType: targetType,
      targetId: targetId,
      reason: reason.trim(),
      details: details?.trim(),
      createdAt: now,
    );
    final resp = await _client.patch(
      Uri.parse('$_docsBase/reports/$reportId'),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(<String, Object?>{
          'id': reportId,
          'reporter_id': reporterId,
          'university_id': universityId,
          'target_type': targetType.name,
          'target_id': targetId,
          'reason': report.reason,
          'details': report.details,
          'status': 'open',
          'resolved_by': null,
          'resolved_at': null,
          'created_at': now.toIso8601String(),
        }),
      }),
    );
    _assertOk(resp, 'submitReport');
    return report;
  }

  @override
  Future<List<ContentReport>> fetchReports({
    required String universityId,
    ReportStatus? statusFilter,
  }) async {
    final docs = await _runQuery(<String, Object?>{
      'from': <Map<String, Object?>>[
        <String, Object?>{'collectionId': 'reports'},
      ],
      'where': _filter('university_id', 'EQUAL', universityId),
      'limit': 100,
    });
    return docs
        .map(ContentReport.fromJson)
        .where((r) => statusFilter == null || r.status == statusFilter)
        .toList(growable: false);
  }

  @override
  Future<ContentReport> updateReportStatus({
    required String universityId,
    required String reportId,
    required String moderatorId,
    required ReportStatus newStatus,
  }) async {
    final now = DateTime.now().toUtc();
    final resp = await _client.patch(
      Uri.parse(
        '$_docsBase/reports/$reportId?updateMask.fieldPaths=status'
        '&updateMask.fieldPaths=resolved_by&updateMask.fieldPaths=resolved_at',
      ),
      headers: await _headers(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFields(<String, Object?>{
          'status': newStatus.name,
          'resolved_by': moderatorId,
          'resolved_at': now.toIso8601String(),
        }),
      }),
    );
    _assertOk(resp, 'updateReportStatus');
    return ContentReport.fromJson(
      _decodeDoc(jsonDecode(resp.body) as Map<String, Object?>),
    );
  }

  void _assertOk(http.Response resp, String op) {
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return;
    }
    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw AuthFailure('Unauthorized for $op.', statusCode: resp.statusCode);
    }
    throw NetworkFailure(
      'Firebase $op failed (HTTP ${resp.statusCode}).',
      statusCode: resp.statusCode,
    );
  }
}

/// Deterministic in-memory data source for offline demos and unit/widget tests.
class InMemoryCommunityRemoteDataSource implements CommunityRemoteDataSource {
  InMemoryCommunityRemoteDataSource({
    List<StudyGroup>? groups,
    Map<String, List<GroupMember>>? membersByGroup,
    Map<String, List<ChatMessage>>? messagesByConversation,
    List<Announcement>? announcements,
    List<CampusEvent>? events,
    List<CommunityPost>? posts,
    List<ContentReport>? reports,
  }) : _groups = List<StudyGroup>.from(groups ?? const <StudyGroup>[]),
       _membersByGroup = <String, List<GroupMember>>{
         if (membersByGroup != null)
           for (final e in membersByGroup.entries)
             e.key: List<GroupMember>.from(e.value),
       },
       _messagesByConversation = <String, List<ChatMessage>>{
         if (messagesByConversation != null)
           for (final e in messagesByConversation.entries)
             e.key: List<ChatMessage>.from(e.value),
       },
       _announcements = List<Announcement>.from(
         announcements ?? const <Announcement>[],
       ),
       _events = List<CampusEvent>.from(events ?? const <CampusEvent>[]),
       _posts = List<CommunityPost>.from(posts ?? const <CommunityPost>[]),
       _reports = List<ContentReport>.from(reports ?? const <ContentReport>[]);

  final List<StudyGroup> _groups;
  final Map<String, List<GroupMember>> _membersByGroup;
  final Map<String, List<ChatMessage>> _messagesByConversation;
  final List<Announcement> _announcements;
  final List<CampusEvent> _events;
  final List<CommunityPost> _posts;
  final Map<String, List<PostComment>> _commentsByPost =
      <String, List<PostComment>>{};
  final Map<String, ReactionKind> _userPostReactions = <String, ReactionKind>{};
  final List<ContentReport> _reports;
  final StreamController<ChatMessage> _liveStream =
      StreamController<ChatMessage>.broadcast();
  static const Uuid _uuid = Uuid();

  @override
  Future<List<StudyGroup>> fetchGroups({
    required String universityId,
    required String userId,
    String? courseId,
  }) async {
    return _groups
        .where((g) {
          if (g.universityId != universityId || g.isDeleted) {
            return false;
          }
          if (courseId != null && g.courseId != courseId) {
            return false;
          }
          if (!g.isPrivate || g.createdBy == userId) {
            return true;
          }
          final members = _membersByGroup[g.id] ?? const <GroupMember>[];
          return members.any((m) => m.userId == userId);
        })
        .toList(growable: false);
  }

  @override
  Future<StudyGroup> createGroup({
    required String universityId,
    required String creatorId,
    required String name,
    String? creatorName,
    String? description,
    String? courseId,
    String? courseName,
    bool isPrivate = false,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final group = StudyGroup(
      id: id,
      universityId: universityId,
      courseId: courseId,
      courseName: courseName,
      createdBy: creatorId,
      name: name.trim(),
      description: description?.trim(),
      isPrivate: isPrivate,
      inviteCode: isPrivate ? _generateInviteCode() : null,
      createdAt: now,
      updatedAt: now,
    );
    _groups.insert(0, group);
    _membersByGroup[id] = <GroupMember>[
      GroupMember(
        id: '${id}_$creatorId',
        groupId: id,
        userId: creatorId,
        displayName: creatorName,
        role: GroupMemberRole.admin,
        joinedAt: now,
      ),
    ];
    return group;
  }

  @override
  Future<StudyGroup> joinPublicGroup({
    required String universityId,
    required String groupId,
    required String userId,
    String? displayName,
  }) async {
    final idx = _groups.indexWhere((g) => g.id == groupId);
    if (idx == -1) {
      throw const ValidationFailure(
        'Study group not found.',
        code: 'not_found',
      );
    }
    final group = _groups[idx];
    if (group.universityId != universityId) {
      throw const AuthFailure(
        'Cannot join a study group outside your university.',
        code: 'forbidden',
        statusCode: 403,
      );
    }
    if (group.isPrivate) {
      throw const AuthFailure(
        'This study group is private. Join using its invite code.',
        code: 'forbidden',
        statusCode: 403,
      );
    }
    final members = _membersByGroup.putIfAbsent(groupId, () => <GroupMember>[]);
    if (!members.any((m) => m.userId == userId)) {
      members.add(
        GroupMember(
          id: '${groupId}_$userId',
          groupId: groupId,
          userId: userId,
          displayName: displayName,
          role: GroupMemberRole.member,
          joinedAt: DateTime.now().toUtc(),
        ),
      );
      _groups[idx] = group.copyWith(memberCount: members.length);
    }
    return _groups[idx];
  }

  @override
  Future<StudyGroup> joinGroupByInviteCode({
    required String universityId,
    required String inviteCode,
    required String userId,
    String? displayName,
  }) async {
    final normalized = inviteCode.trim().toUpperCase();
    final idx = _groups.indexWhere(
      (g) => (g.inviteCode ?? '').toUpperCase() == normalized && !g.isDeleted,
    );
    if (idx == -1) {
      throw const ValidationFailure(
        'Invalid or expired invite code.',
        code: 'not_found',
      );
    }
    final group = _groups[idx];
    if (group.universityId != universityId) {
      throw const AuthFailure(
        'Cannot join a study group from another university.',
        code: 'forbidden',
        statusCode: 403,
      );
    }
    final members = _membersByGroup.putIfAbsent(
      group.id,
      () => <GroupMember>[],
    );
    if (members.length >= group.maxMembers) {
      throw const ValidationFailure('Study group is full.');
    }
    if (!members.any((m) => m.userId == userId)) {
      members.add(
        GroupMember(
          id: '${group.id}_$userId',
          groupId: group.id,
          userId: userId,
          displayName: displayName,
          role: GroupMemberRole.member,
          joinedAt: DateTime.now().toUtc(),
        ),
      );
      _groups[idx] = group.copyWith(memberCount: members.length);
    }
    return _groups[idx];
  }

  @override
  Future<List<GroupMember>> fetchGroupMembers(String groupId) async {
    return List<GroupMember>.unmodifiable(
      _membersByGroup[groupId] ?? const <GroupMember>[],
    );
  }

  @override
  Future<GroupMember> updateMemberRole({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required GroupMemberRole newRole,
  }) async {
    final members = _membersByGroup[groupId] ?? const <GroupMember>[];
    final actor = members.where((m) => m.userId == actorId).firstOrNull;
    if (actor == null || actor.role != GroupMemberRole.admin) {
      throw const AuthFailure(
        'Only group admins can change member roles.',
        code: 'forbidden',
        statusCode: 403,
      );
    }
    final targetIdx = members.indexWhere((m) => m.userId == targetUserId);
    if (targetIdx == -1) {
      throw const ValidationFailure('Member not found.', code: 'not_found');
    }
    final updated = members[targetIdx].copyWith(role: newRole);
    members[targetIdx] = updated;
    return updated;
  }

  @override
  Future<GroupMember> muteMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required DateTime? mutedUntil,
  }) async {
    final members = _membersByGroup[groupId] ?? const <GroupMember>[];
    final actor = members.where((m) => m.userId == actorId).firstOrNull;
    if (actor == null || !actor.role.canModerate) {
      throw const AuthFailure(
        'Only admins and moderators can mute members.',
        code: 'forbidden',
        statusCode: 403,
      );
    }
    final targetIdx = members.indexWhere((m) => m.userId == targetUserId);
    if (targetIdx == -1) {
      throw const ValidationFailure('Member not found.', code: 'not_found');
    }
    final updated = mutedUntil == null
        ? members[targetIdx].copyWith(clearMutedUntil: true)
        : members[targetIdx].copyWith(mutedUntil: mutedUntil);
    members[targetIdx] = updated;
    return updated;
  }

  @override
  Future<void> removeMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
  }) async {
    final members = _membersByGroup[groupId];
    if (members == null) {
      return;
    }
    final actor = members.where((m) => m.userId == actorId).firstOrNull;
    final canRemove =
        actorId == targetUserId || (actor?.role.canModerate ?? false);
    if (!canRemove) {
      throw const AuthFailure(
        'You do not have permission to remove this member.',
        code: 'forbidden',
        statusCode: 403,
      );
    }
    members.removeWhere((m) => m.userId == targetUserId);
  }

  @override
  Future<List<ChatMessage>> fetchMessages(String conversationId) async {
    return List<ChatMessage>.unmodifiable(
      _messagesByConversation[conversationId] ?? const <ChatMessage>[],
    );
  }

  @override
  Stream<ChatMessage> liveMessagesStream(String conversationId) {
    return _liveStream.stream.where(
      (msg) => msg.conversationId == conversationId,
    );
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    required String content,
    String? senderName,
    ChatMessageType messageType = ChatMessageType.text,
    String? attachmentPath,
    String? replyToId,
  }) async {
    final now = DateTime.now().toUtc();
    final msg = ChatMessage(
      id: _uuid.v4(),
      conversationId: conversationId,
      senderId: senderId,
      senderName: senderName,
      content: content.trim(),
      messageType: messageType,
      attachmentPath: attachmentPath,
      replyToId: replyToId,
      createdAt: now,
      updatedAt: now,
    );
    _messagesByConversation
        .putIfAbsent(conversationId, () => <ChatMessage>[])
        .add(msg);
    _liveStream.add(msg);
    return msg;
  }

  @override
  Future<List<Announcement>> fetchAnnouncements({
    required String universityId,
  }) async {
    final list =
        _announcements
            .where(
              (a) =>
                  a.universityId == universityId &&
                  !a.isDeleted &&
                  !a.isExpired,
            )
            .toList()
          ..sort((a, b) {
            if (a.isPinned != b.isPinned) {
              return a.isPinned ? -1 : 1;
            }
            return b.createdAt.compareTo(a.createdAt);
          });
    return list;
  }

  @override
  Future<List<CampusEvent>> fetchEvents({required String universityId}) async {
    final list =
        _events
            .where((e) => e.universityId == universityId && !e.isDeleted)
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return list;
  }

  @override
  Future<List<CommunityPost>> fetchPosts({
    required String universityId,
    String? tag,
  }) async {
    final list =
        _posts.where((p) {
          if (p.universityId != universityId || p.isDeleted) {
            return false;
          }
          if (p.moderationStatus != PostModerationStatus.approved) {
            return false;
          }
          if (tag != null && !p.tags.contains(tag)) {
            return false;
          }
          return true;
        }).toList()..sort((a, b) {
          if (a.isPinned != b.isPinned) {
            return a.isPinned ? -1 : 1;
          }
          return b.createdAt.compareTo(a.createdAt);
        });
    return list;
  }

  @override
  Future<CommunityPost?> fetchPostById({
    required String universityId,
    required String postId,
  }) async {
    for (final post in _posts) {
      if (post.id == postId &&
          post.universityId == universityId &&
          !post.isDeleted) {
        return post;
      }
    }
    return null;
  }

  @override
  Future<CommunityPost> createPost({
    required String universityId,
    required String authorId,
    required String title,
    required String content,
    String? authorName,
    List<String> tags = const <String>[],
  }) async {
    final now = DateTime.now().toUtc();
    final post = CommunityPost(
      id: _uuid.v4(),
      authorId: authorId,
      authorName: authorName,
      universityId: universityId,
      title: title.trim(),
      content: content.trim(),
      tags: tags,
      createdAt: now,
      updatedAt: now,
    );
    _posts.insert(0, post);
    return post;
  }

  @override
  Future<List<PostComment>> fetchComments(String postId) async {
    return List<PostComment>.unmodifiable(
      _commentsByPost[postId] ?? const <PostComment>[],
    );
  }

  @override
  Future<PostComment> addComment({
    required String postId,
    required String authorId,
    required String content,
    String? authorName,
    String? parentCommentId,
  }) async {
    final now = DateTime.now().toUtc();
    final comment = PostComment(
      id: _uuid.v4(),
      postId: postId,
      authorId: authorId,
      authorName: authorName,
      parentCommentId: parentCommentId,
      content: content.trim(),
      createdAt: now,
      updatedAt: now,
    );
    final comments = _commentsByPost.putIfAbsent(postId, () => <PostComment>[]);
    comments.add(comment);

    final postIdx = _posts.indexWhere((p) => p.id == postId);
    if (postIdx != -1) {
      _posts[postIdx] = _posts[postIdx].copyWith(
        commentsCount: comments.length,
        updatedAt: now,
      );
    }
    return comment;
  }

  @override
  Future<CommunityPost> toggleReaction({
    required String universityId,
    required String postId,
    required String userId,
    required ReactionKind kind,
  }) async {
    final postIdx = _posts.indexWhere(
      (p) => p.id == postId && p.universityId == universityId,
    );
    if (postIdx == -1) {
      throw const ValidationFailure('Post not found.', code: 'not_found');
    }
    final key = '${userId}_$postId';
    final current = _userPostReactions[key];
    final post = _posts[postIdx];
    late final CommunityPost updated;
    if (current == kind) {
      _userPostReactions.remove(key);
      updated = post.copyWith(
        likesCount: max(0, post.likesCount - 1),
        clearReaction: true,
      );
    } else if (current == null) {
      _userPostReactions[key] = kind;
      updated = post.copyWith(
        likesCount: post.likesCount + 1,
        userReaction: kind,
      );
    } else {
      _userPostReactions[key] = kind;
      updated = post.copyWith(userReaction: kind);
    }
    _posts[postIdx] = updated;
    return updated;
  }

  @override
  Future<ContentReport> submitReport({
    required String reporterId,
    required String universityId,
    required ReportTargetType targetType,
    required String targetId,
    required String reason,
    String? details,
  }) async {
    final report = ContentReport(
      id: _uuid.v4(),
      reporterId: reporterId,
      universityId: universityId,
      targetType: targetType,
      targetId: targetId,
      reason: reason.trim(),
      details: details?.trim(),
      createdAt: DateTime.now().toUtc(),
    );
    _reports.insert(0, report);
    return report;
  }

  @override
  Future<List<ContentReport>> fetchReports({
    required String universityId,
    ReportStatus? statusFilter,
  }) async {
    return _reports
        .where((r) {
          if (r.universityId != universityId) {
            return false;
          }
          if (statusFilter != null && r.status != statusFilter) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  @override
  Future<ContentReport> updateReportStatus({
    required String universityId,
    required String reportId,
    required String moderatorId,
    required ReportStatus newStatus,
  }) async {
    final idx = _reports.indexWhere(
      (r) => r.id == reportId && r.universityId == universityId,
    );
    if (idx == -1) {
      throw const ValidationFailure('Report not found.', code: 'not_found');
    }
    final updated = _reports[idx].copyWith(
      status: newStatus,
      resolvedBy: moderatorId,
      resolvedAt: DateTime.now().toUtc(),
    );
    _reports[idx] = updated;
    return updated;
  }

  void dispose() {
    unawaited(_liveStream.close());
  }
}

String _generateInviteCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rng = Random.secure();
  return List<String>.generate(
    8,
    (_) => chars[rng.nextInt(chars.length)],
  ).join();
}

// ---------------------------------------------------------------------------
// Minimal Firestore REST v1 JSON codecs
// ---------------------------------------------------------------------------

Map<String, Object?> _filter(String field, String op, Object value) {
  return <String, Object?>{
    'fieldFilter': <String, Object?>{
      'field': <String, Object?>{'fieldPath': field},
      'op': op,
      'value': _encodeValue(value),
    },
  };
}

Map<String, Object?> _encodeFields(Map<String, Object?> map) {
  return <String, Object?>{
    for (final entry in map.entries) entry.key: _encodeValue(entry.value),
  };
}

Map<String, Object?> _encodeValue(Object? value) {
  if (value == null) {
    return const <String, Object?>{'nullValue': null};
  }
  if (value is bool) {
    return <String, Object?>{'booleanValue': value};
  }
  if (value is int) {
    return <String, Object?>{'integerValue': value.toString()};
  }
  if (value is double) {
    return <String, Object?>{'doubleValue': value};
  }
  if (value is String) {
    return <String, Object?>{'stringValue': value};
  }
  if (value is List<Object?>) {
    return <String, Object?>{
      'arrayValue': <String, Object?>{
        'values': value.map(_encodeValue).toList(growable: false),
      },
    };
  }
  return <String, Object?>{'stringValue': value.toString()};
}

Map<String, Object?> _decodeDoc(Map<String, Object?> doc) {
  final name = (doc['name'] as String?) ?? '';
  final idFromName = name.contains('/') ? name.split('/').last : '';
  final fields =
      (doc['fields'] as Map<String, Object?>?) ?? const <String, Object?>{};
  final result = <String, Object?>{'id': idFromName};
  for (final entry in fields.entries) {
    if (entry.value is Map<String, Object?>) {
      result[entry.key] = _decodeValue(entry.value! as Map<String, Object?>);
    }
  }
  return result;
}

Object? _decodeValue(Map<String, Object?> raw) {
  if (raw.containsKey('stringValue')) {
    return raw['stringValue'];
  }
  if (raw.containsKey('timestampValue')) {
    return raw['timestampValue'];
  }
  if (raw.containsKey('booleanValue')) {
    return raw['booleanValue'];
  }
  if (raw.containsKey('integerValue')) {
    return int.tryParse(raw['integerValue'].toString()) ?? 0;
  }
  if (raw.containsKey('doubleValue')) {
    return (raw['doubleValue'] as num?)?.toDouble() ?? 0.0;
  }
  if (raw.containsKey('arrayValue')) {
    final array = raw['arrayValue'] as Map<String, Object?>?;
    final values = (array?['values'] as List<Object?>?) ?? const <Object?>[];
    return values
        .whereType<Map<String, Object?>>()
        .map(_decodeValue)
        .toList(growable: false);
  }
  return null;
}
