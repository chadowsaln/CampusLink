import 'package:campuslink_community/src/domain/entities/study_group.dart';
import 'package:campuslink_community/src/presentation/events/campus_events_screen.dart';
import 'package:campuslink_community/src/presentation/feed/campus_feed_screen.dart';
import 'package:campuslink_community/src/presentation/feed/create_post_screen.dart';
import 'package:campuslink_community/src/presentation/feed/post_detail_screen.dart';
import 'package:campuslink_community/src/presentation/groups/group_chat_screen.dart';
import 'package:campuslink_community/src/presentation/groups/study_groups_list_screen.dart';
import 'package:campuslink_community/src/presentation/moderation/moderator_queue_screen.dart';
import 'package:go_router/go_router.dart';

/// Modular GoRouter routes for `campuslink_community`, mounted by `apps/campuslink_app`.
final List<RouteBase> communityRoutes = <RouteBase>[
  GoRoute(
    path: '/community',
    name: 'community_feed',
    builder: (context, state) => CampusFeedScreen(
      onOpenGroups: () => context.push('/community/groups'),
      onOpenEvents: () => context.push('/community/events'),
      onOpenModeration: () => context.push('/community/moderation'),
      onOpenPost: (post) => context.push('/community/post/${post.id}'),
      onOpenCreatePost: () => context.push('/community/create-post'),
    ),
    routes: <RouteBase>[
      GoRoute(
        path: 'groups',
        name: 'community_study_groups',
        builder: (context, state) => StudyGroupsListScreen(
          onOpenGroup: (group) =>
              context.push('/community/groups/${group.id}', extra: group),
        ),
        routes: <RouteBase>[
          GoRoute(
            path: ':groupId',
            name: 'community_group_chat',
            builder: (context, state) {
              final extra = state.extra;
              final group = extra is StudyGroup
                  ? extra
                  : StudyGroup(
                      id: state.pathParameters['groupId'] ?? '',
                      universityId: '',
                      createdBy: '',
                      name: 'Study Group',
                      createdAt: DateTime.now().toUtc(),
                      updatedAt: DateTime.now().toUtc(),
                    );
              return GroupChatScreen(group: group);
            },
          ),
        ],
      ),
      GoRoute(
        path: 'events',
        name: 'community_events',
        builder: (context, state) => const CampusEventsScreen(),
      ),
      GoRoute(
        path: 'create-post',
        name: 'community_create_post',
        builder: (context, state) => const CreatePostScreen(),
      ),
      GoRoute(
        path: 'post/:postId',
        name: 'community_post_detail',
        builder: (context, state) =>
            PostDetailScreen(postId: state.pathParameters['postId'] ?? ''),
      ),
      GoRoute(
        path: 'moderation',
        name: 'community_moderation_queue',
        builder: (context, state) => const ModeratorQueueScreen(),
      ),
    ],
  ),
];
