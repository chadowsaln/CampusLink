import 'package:campuslink_community/campuslink_community.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const uniCairo = '11111111-1111-4111-8111-111111111101';
  const uniKsu = '11111111-1111-4111-8111-111111111102';
  const studentA = 'uid-student-a';
  const studentB = 'uid-student-b';
  const studentKsu = 'uid-student-ksu';
  const modCairo = 'uid-mod-cairo';

  late AppDatabase db;
  late InMemoryCommunityRemoteDataSource remote;
  late StudyGroupsRepositoryImpl groupsRepo;
  late CampusCommunityRepositoryImpl communityRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = InMemoryCommunityRemoteDataSource();
    groupsRepo = StudyGroupsRepositoryImpl(
      remote: remote,
      chatCache: LocalChatCacheDataSource(db),
    );
    communityRepo = CampusCommunityRepositoryImpl(
      remote: remote,
      draftsDataSource: LocalPostDraftsDataSource(db),
    );
  });

  tearDown(() async {
    remote.dispose();
    await db.close();
  });

  test(
    'private study groups enforce invite codes, university isolation, and admin/mod roles',
    () async {
      final created = (await groupsRepo.createGroup(
        universityId: uniCairo,
        creatorId: studentA,
        creatorName: 'Ahmed',
        name: 'CS214 Honors',
        isPrivate: true,
      )).requireValue;

      expect(created.isPrivate, isTrue);
      expect(created.inviteCode, isNotNull);

      // Non-member cannot see private group in list
      final bGroupsBefore = (await groupsRepo.listGroups(
        universityId: uniCairo,
        userId: studentB,
      )).requireValue;
      expect(bGroupsBefore, isEmpty);

      // Cross-university user CANNOT join via invite code
      final crossJoin = await groupsRepo.joinByInviteCode(
        universityId: uniKsu,
        inviteCode: created.inviteCode!,
        userId: studentKsu,
      );
      expect(crossJoin.failureOrNull, isA<AuthFailure>());

      // Same-university peer joins via invite code
      final validJoin = await groupsRepo.joinByInviteCode(
        universityId: uniCairo,
        inviteCode: created.inviteCode!,
        userId: studentB,
        displayName: 'Sara',
      );
      expect(validJoin.isOk, isTrue);

      // Regular member CANNOT promote roles
      final unauthorizedPromote = await groupsRepo.updateMemberRole(
        groupId: created.id,
        actorId: studentB,
        targetUserId: studentA,
        newRole: GroupMemberRole.member,
      );
      expect(unauthorizedPromote.failureOrNull, isA<AuthFailure>());

      // Group admin promotes studentB to moderator
      final promoted = await groupsRepo.updateMemberRole(
        groupId: created.id,
        actorId: studentA,
        targetUserId: studentB,
        newRole: GroupMemberRole.moderator,
      );
      expect(promoted.requireValue.role, GroupMemberRole.moderator);
    },
  );

  test(
    'chat messages archive in Drift LocalCachedMessages for offline reading and block offline send',
    () async {
      const convId = 'group_cs214';
      final sent = await groupsRepo.sendMessage(
        conversationId: convId,
        senderId: studentA,
        senderName: 'Ahmed',
        content: 'Who is ready for the lab quiz?',
        isOnline: true,
      );
      expect(sent.isOk, isTrue);

      // Offline read from Drift cache still returns archived messages
      final cached = await groupsRepo.watchMessages(convId).first;
      expect(cached.length, 1);
      expect(cached.single.content, 'Who is ready for the lab quiz?');

      // Offline send fails cleanly with NetworkFailure(isOffline: true)
      final offlineSend = await groupsRepo.sendMessage(
        conversationId: convId,
        senderId: studentA,
        content: 'Should not send offline',
        isOnline: false,
      );
      expect(offlineSend.failureOrNull, isA<NetworkFailure>());
      expect((offlineSend.failureOrNull! as NetworkFailure).isOffline, isTrue);
    },
  );

  test(
    'offline post drafts save in Drift LocalPostDrafts and publish cleanly once online',
    () async {
      final draftResult = await communityRepo.saveDraft(
        universityId: uniCairo,
        authorId: studentA,
        title: 'Midterm Study Guide',
        content: 'Focus on chapters 3 through 6.',
        tags: const <String>['midterm', 'cs214'],
      );
      expect(draftResult.isOk, isTrue);

      final watchedDrafts = await communityRepo
          .watchDrafts(universityId: uniCairo, authorId: studentA)
          .first;
      expect(watchedDrafts.length, 1);
      expect(watchedDrafts.single.title, 'Midterm Study Guide');

      // Publish draft once back online -> creates post and deletes local draft
      final published = await communityRepo.publishDraft(
        draft: watchedDrafts.single,
        authorName: 'Ahmed',
      );
      expect(published.isOk, isTrue);

      final draftsAfter = await communityRepo
          .watchDrafts(universityId: uniCairo, authorId: studentA)
          .first;
      expect(draftsAfter, isEmpty);

      // University isolation: Uni 2 does NOT see Uni 1's published post
      final ksuPosts = (await communityRepo.listPosts(
        universityId: uniKsu,
      )).requireValue;
      expect(ksuPosts, isEmpty);
    },
  );

  test(
    'moderation queue restricts students and allows university moderators to resolve reports',
    () async {
      final report = (await communityRepo.submitReport(
        reporterId: studentA,
        universityId: uniCairo,
        targetType: ReportTargetType.post,
        targetId: 'post-99',
        reason: 'Spam link',
      )).requireValue;

      // Regular student denied access to moderation queue
      final studentQueue = await communityRepo.listModerationReports(
        universityId: uniCairo,
        actorRole: 'student',
      );
      expect(studentQueue.failureOrNull, isA<AuthFailure>());

      // University moderator views and resolves report
      final modQueue = await communityRepo.listModerationReports(
        universityId: uniCairo,
        actorRole: 'moderator',
        statusFilter: ReportStatus.open,
      );
      expect(modQueue.requireValue.length, 1);

      final resolved = await communityRepo.updateReportStatus(
        universityId: uniCairo,
        reportId: report.id,
        moderatorId: modCairo,
        moderatorRole: 'moderator',
        newStatus: ReportStatus.resolved,
      );
      expect(resolved.requireValue.status, ReportStatus.resolved);
      expect(resolved.requireValue.resolvedBy, modCairo);
    },
  );
}
