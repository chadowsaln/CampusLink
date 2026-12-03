import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_community/src/domain/entities/chat_message.dart';
import 'package:campuslink_community/src/domain/entities/study_group.dart';

/// Repository contract for Study Groups, membership/roles, and Realtime Chat
/// with local Drift `LocalCachedMessages` archive for offline reading.
abstract interface class StudyGroupsRepository {
  Future<Result<List<StudyGroup>>> listGroups({
    required String universityId,
    required String userId,
    String? courseId,
  });

  Future<Result<StudyGroup>> createGroup({
    required String universityId,
    required String creatorId,
    required String name,
    String? creatorName,
    String? description,
    String? courseId,
    String? courseName,
    bool isPrivate = false,
  });

  Future<Result<StudyGroup>> joinPublicGroup({
    required String universityId,
    required String groupId,
    required String userId,
    String? displayName,
  });

  Future<Result<StudyGroup>> joinByInviteCode({
    required String universityId,
    required String inviteCode,
    required String userId,
    String? displayName,
  });

  Future<Result<List<GroupMember>>> listMembers(String groupId);

  Future<Result<GroupMember>> updateMemberRole({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required GroupMemberRole newRole,
  });

  Future<Result<GroupMember>> muteMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required DateTime? mutedUntil,
  });

  Future<Result<void>> removeMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
  });

  /// Watches live + Drift-archived chat messages so previous chat history
  /// remains readable even when offline.
  Stream<List<ChatMessage>> watchMessages(String conversationId);

  /// Pulls remote messages into the local Drift cache (`LocalCachedMessages`).
  Future<Result<List<ChatMessage>>> syncMessages(String conversationId);

  /// Sends a new chat message (requires online connectivity; writes to Firebase
  /// and caches locally).
  Future<Result<ChatMessage>> sendMessage({
    required String conversationId,
    required String senderId,
    required String content,
    required bool isOnline,
    String? senderName,
    ChatMessageType messageType = ChatMessageType.text,
    String? attachmentPath,
    String? replyToId,
  });
}
