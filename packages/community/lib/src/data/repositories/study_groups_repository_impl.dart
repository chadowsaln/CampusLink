import 'dart:async';

import 'package:campuslink_community/src/data/datasources/community_remote_datasource.dart';
import 'package:campuslink_community/src/data/datasources/local_chat_cache_datasource.dart';
import 'package:campuslink_community/src/domain/entities/chat_message.dart';
import 'package:campuslink_community/src/domain/entities/study_group.dart';
import 'package:campuslink_community/src/domain/repositories/study_groups_repository.dart';
import 'package:campuslink_core/campuslink_core.dart';

/// Concrete Study Groups & Realtime Chat repository with local Drift archival
/// (`LocalCachedMessages`) for offline chat history browsing.
class StudyGroupsRepositoryImpl implements StudyGroupsRepository {
  StudyGroupsRepositoryImpl({
    required CommunityRemoteDataSource remote,
    required LocalChatCacheDataSource chatCache,
  }) : _remote = remote,
       _chatCache = chatCache;

  final CommunityRemoteDataSource _remote;
  final LocalChatCacheDataSource _chatCache;

  @override
  Future<Result<List<StudyGroup>>> listGroups({
    required String universityId,
    required String userId,
    String? courseId,
  }) {
    return Result.guard<List<StudyGroup>>(
      () => _remote.fetchGroups(
        universityId: universityId,
        userId: userId,
        courseId: courseId,
      ),
    );
  }

  @override
  Future<Result<StudyGroup>> createGroup({
    required String universityId,
    required String creatorId,
    required String name,
    String? creatorName,
    String? description,
    String? courseId,
    String? courseName,
    bool isPrivate = false,
  }) {
    if (name.trim().length < 2) {
      return Future<Result<StudyGroup>>.value(
        const Result<StudyGroup>.err(
          ValidationFailure('Study group name must be at least 2 characters.'),
        ),
      );
    }
    return Result.guard<StudyGroup>(
      () => _remote.createGroup(
        universityId: universityId,
        creatorId: creatorId,
        creatorName: creatorName,
        name: name,
        description: description,
        courseId: courseId,
        courseName: courseName,
        isPrivate: isPrivate,
      ),
    );
  }

  @override
  Future<Result<StudyGroup>> joinPublicGroup({
    required String universityId,
    required String groupId,
    required String userId,
    String? displayName,
  }) {
    return Result.guard<StudyGroup>(
      () => _remote.joinPublicGroup(
        universityId: universityId,
        groupId: groupId,
        userId: userId,
        displayName: displayName,
      ),
    );
  }

  @override
  Future<Result<StudyGroup>> joinByInviteCode({
    required String universityId,
    required String inviteCode,
    required String userId,
    String? displayName,
  }) {
    if (inviteCode.trim().isEmpty) {
      return Future<Result<StudyGroup>>.value(
        const Result<StudyGroup>.err(
          ValidationFailure('Enter a valid group invite code.'),
        ),
      );
    }
    return Result.guard<StudyGroup>(
      () => _remote.joinGroupByInviteCode(
        universityId: universityId,
        inviteCode: inviteCode,
        userId: userId,
        displayName: displayName,
      ),
    );
  }

  @override
  Future<Result<List<GroupMember>>> listMembers(String groupId) {
    return Result.guard<List<GroupMember>>(
      () => _remote.fetchGroupMembers(groupId),
    );
  }

  @override
  Future<Result<GroupMember>> updateMemberRole({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required GroupMemberRole newRole,
  }) {
    return Result.guard<GroupMember>(
      () => _remote.updateMemberRole(
        groupId: groupId,
        actorId: actorId,
        targetUserId: targetUserId,
        newRole: newRole,
      ),
    );
  }

  @override
  Future<Result<GroupMember>> muteMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
    required DateTime? mutedUntil,
  }) {
    return Result.guard<GroupMember>(
      () => _remote.muteMember(
        groupId: groupId,
        actorId: actorId,
        targetUserId: targetUserId,
        mutedUntil: mutedUntil,
      ),
    );
  }

  @override
  Future<Result<void>> removeMember({
    required String groupId,
    required String actorId,
    required String targetUserId,
  }) {
    return Result.guard<void>(
      () => _remote.removeMember(
        groupId: groupId,
        actorId: actorId,
        targetUserId: targetUserId,
      ),
    );
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    // Subscribe to realtime stream and archive incoming messages into Drift.
    late StreamSubscription<ChatMessage> liveSub;
    late StreamSubscription<List<ChatMessage>> dbSub;
    late StreamController<List<ChatMessage>> controller;

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        dbSub = _chatCache
            .watchConversation(conversationId)
            .listen(controller.add, onError: controller.addError);
        liveSub = _remote.liveMessagesStream(conversationId).listen((msg) {
          unawaited(_chatCache.upsertMessages(<ChatMessage>[msg]));
        });
      },
      onCancel: () async {
        await liveSub.cancel();
        await dbSub.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<Result<List<ChatMessage>>> syncMessages(String conversationId) {
    return Result.guard<List<ChatMessage>>(() async {
      final remoteMessages = await _remote.fetchMessages(conversationId);
      await _chatCache.upsertMessages(remoteMessages);
      return remoteMessages;
    });
  }

  @override
  Future<Result<ChatMessage>> sendMessage({
    required String conversationId,
    required String senderId,
    required String content,
    required bool isOnline,
    String? senderName,
    ChatMessageType messageType = ChatMessageType.text,
    String? attachmentPath,
    String? replyToId,
  }) {
    if (!isOnline) {
      return Future<Result<ChatMessage>>.value(
        const Result<ChatMessage>.err(
          NetworkFailure(
            'Sending chat messages requires an active internet connection.',
            isOffline: true,
          ),
        ),
      );
    }
    if (content.trim().isEmpty && attachmentPath == null) {
      return Future<Result<ChatMessage>>.value(
        const Result<ChatMessage>.err(
          ValidationFailure('Message cannot be empty.'),
        ),
      );
    }
    return Result.guard<ChatMessage>(() async {
      final sent = await _remote.sendMessage(
        conversationId: conversationId,
        senderId: senderId,
        senderName: senderName,
        content: content,
        messageType: messageType,
        attachmentPath: attachmentPath,
        replyToId: replyToId,
      );
      await _chatCache.upsertMessages(<ChatMessage>[sent]);
      return sent;
    });
  }
}
