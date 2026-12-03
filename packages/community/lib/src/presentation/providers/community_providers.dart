import 'package:campuslink_community/src/data/datasources/community_remote_datasource.dart';
import 'package:campuslink_community/src/data/datasources/local_chat_cache_datasource.dart';
import 'package:campuslink_community/src/data/datasources/local_post_drafts_datasource.dart';
import 'package:campuslink_community/src/data/repositories/campus_community_repository_impl.dart';
import 'package:campuslink_community/src/data/repositories/study_groups_repository_impl.dart';
import 'package:campuslink_community/src/domain/entities/announcement.dart';
import 'package:campuslink_community/src/domain/entities/campus_event.dart';
import 'package:campuslink_community/src/domain/entities/chat_message.dart';
import 'package:campuslink_community/src/domain/entities/community_post.dart';
import 'package:campuslink_community/src/domain/entities/content_report.dart';
import 'package:campuslink_community/src/domain/entities/study_group.dart';
import 'package:campuslink_community/src/domain/repositories/campus_community_repository.dart';
import 'package:campuslink_community/src/domain/repositories/study_groups_repository.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

/// Authenticated student tenant & role context injected by `apps/campuslink_app`.
@immutable
class CommunitySessionContext {
  const CommunitySessionContext({
    required this.userId,
    required this.universityId,
    this.displayName,
    this.facultyId,
    this.role = 'student',
  });

  final String userId;
  final String universityId;
  final String? displayName;
  final String? facultyId;
  final String role;

  bool get isModerator =>
      role == 'moderator' ||
      role == 'university_admin' ||
      role == 'super_admin';
}

final Provider<CommunitySessionContext> communitySessionProvider =
    Provider<CommunitySessionContext>(
      (ref) => const CommunitySessionContext(
        userId: 'demo-student',
        universityId: '11111111-1111-4111-8111-111111111101',
        displayName: 'CampusLink Student',
      ),
      name: 'communitySessionProvider',
    );

final Provider<AppDatabase> communityDatabaseProvider = Provider<AppDatabase>((
  ref,
) {
  final db = AppDatabase.defaults();
  ref.onDispose(db.close);
  return db;
}, name: 'communityDatabaseProvider');

final Provider<CommunityRemoteDataSource> communityRemoteDataSourceProvider =
    Provider<CommunityRemoteDataSource>(
      (ref) => InMemoryCommunityRemoteDataSource(),
      name: 'communityRemoteDataSourceProvider',
    );

final Provider<StudyGroupsRepository> studyGroupsRepositoryProvider =
    Provider<StudyGroupsRepository>((ref) {
      return StudyGroupsRepositoryImpl(
        remote: ref.watch(communityRemoteDataSourceProvider),
        chatCache: LocalChatCacheDataSource(
          ref.watch(communityDatabaseProvider),
        ),
      );
    }, name: 'studyGroupsRepositoryProvider');

final Provider<CampusCommunityRepository> campusCommunityRepositoryProvider =
    Provider<CampusCommunityRepository>((ref) {
      return CampusCommunityRepositoryImpl(
        remote: ref.watch(communityRemoteDataSourceProvider),
        draftsDataSource: LocalPostDraftsDataSource(
          ref.watch(communityDatabaseProvider),
        ),
      );
    }, name: 'campusCommunityRepositoryProvider');

final Provider<bool> communityIsOnlineProvider = Provider<bool>((ref) {
  final status =
      ref.watch(connectivityStatusProvider).valueOrNull ??
      ConnectivityStatus.online;
  return status.isOnline;
}, name: 'communityIsOnlineProvider');

// Study Groups & Chat providers
final FutureProvider<List<StudyGroup>> studyGroupsProvider =
    FutureProvider<List<StudyGroup>>((ref) async {
      final session = ref.watch(communitySessionProvider);
      final result = await ref
          .watch(studyGroupsRepositoryProvider)
          .listGroups(
            universityId: session.universityId,
            userId: session.userId,
          );
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'studyGroupsProvider');

final FutureProviderFamily<List<GroupMember>, String> groupMembersProvider =
    FutureProvider.family<List<GroupMember>, String>((ref, groupId) async {
      final result = await ref
          .watch(studyGroupsRepositoryProvider)
          .listMembers(groupId);
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'groupMembersProvider');

final StreamProviderFamily<List<ChatMessage>, String> chatMessagesProvider =
    StreamProvider.family<List<ChatMessage>, String>((ref, conversationId) {
      final repo = ref.watch(studyGroupsRepositoryProvider);
      return repo.watchMessages(conversationId);
    }, name: 'chatMessagesProvider');

// Campus Community providers (Announcements, Events, Feed, Drafts, Comments, Reports)
final FutureProvider<List<Announcement>> campusAnnouncementsProvider =
    FutureProvider<List<Announcement>>((ref) async {
      final session = ref.watch(communitySessionProvider);
      final result = await ref
          .watch(campusCommunityRepositoryProvider)
          .listAnnouncements(universityId: session.universityId);
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'campusAnnouncementsProvider');

final FutureProvider<List<CampusEvent>> campusEventsProvider =
    FutureProvider<List<CampusEvent>>((ref) async {
      final session = ref.watch(communitySessionProvider);
      final result = await ref
          .watch(campusCommunityRepositoryProvider)
          .listEvents(universityId: session.universityId);
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'campusEventsProvider');

final FutureProvider<List<CommunityPost>> campusPostsProvider =
    FutureProvider<List<CommunityPost>>((ref) async {
      final session = ref.watch(communitySessionProvider);
      final result = await ref
          .watch(campusCommunityRepositoryProvider)
          .listPosts(universityId: session.universityId);
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'campusPostsProvider');

final FutureProviderFamily<CommunityPost, String> postDetailProvider =
    FutureProvider.family<CommunityPost, String>((ref, postId) async {
      final session = ref.watch(communitySessionProvider);
      final result = await ref
          .watch(campusCommunityRepositoryProvider)
          .getPostById(universityId: session.universityId, postId: postId);
      return result.fold((post) => post, (failure) => throw failure);
    }, name: 'postDetailProvider');

final FutureProviderFamily<List<PostComment>, String> postCommentsProvider =
    FutureProvider.family<List<PostComment>, String>((ref, postId) async {
      final result = await ref
          .watch(campusCommunityRepositoryProvider)
          .listComments(postId);
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'postCommentsProvider');

final StreamProvider<List<PostDraft>> postDraftsProvider =
    StreamProvider<List<PostDraft>>((ref) {
      final session = ref.watch(communitySessionProvider);
      return ref
          .watch(campusCommunityRepositoryProvider)
          .watchDrafts(
            universityId: session.universityId,
            authorId: session.userId,
          );
    }, name: 'postDraftsProvider');

final StateProvider<ReportStatus?> moderationStatusFilterProvider =
    StateProvider<ReportStatus?>(
      (ref) => ReportStatus.open,
      name: 'moderationStatusFilterProvider',
    );

final FutureProvider<List<ContentReport>> moderationQueueProvider =
    FutureProvider<List<ContentReport>>((ref) async {
      final session = ref.watch(communitySessionProvider);
      final filter = ref.watch(moderationStatusFilterProvider);
      final result = await ref
          .watch(campusCommunityRepositoryProvider)
          .listModerationReports(
            universityId: session.universityId,
            actorRole: session.role,
            statusFilter: filter,
          );
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'moderationQueueProvider');
