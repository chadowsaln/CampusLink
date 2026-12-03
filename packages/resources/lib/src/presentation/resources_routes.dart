import 'package:campuslink_resources/src/presentation/screens/offline_library_screen.dart';
import 'package:campuslink_resources/src/presentation/screens/resource_detail_screen.dart';
import 'package:campuslink_resources/src/presentation/screens/resource_hub_screen.dart';
import 'package:go_router/go_router.dart';

/// Modular GoRouter routes for `campuslink_resources`, mounted by `apps/campuslink_app`.
final List<RouteBase> resourcesRoutes = <RouteBase>[
  GoRoute(
    path: '/resources',
    name: 'resources_hub',
    builder: (context, state) => ResourceHubScreen(
      onOpenResource: (item) => context.push('/resources/${item.id}'),
      onOpenOfflineLibrary: () => context.push('/resources/offline'),
    ),
    routes: <RouteBase>[
      GoRoute(
        path: 'offline',
        name: 'resources_offline_library',
        builder: (context, state) => const OfflineLibraryScreen(),
      ),
      GoRoute(
        path: ':resourceId',
        name: 'resources_detail',
        builder: (context, state) => ResourceDetailScreen(
          resourceId: state.pathParameters['resourceId'] ?? '',
        ),
      ),
    ],
  ),
];
