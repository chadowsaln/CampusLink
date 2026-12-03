import 'package:campuslink_academic/campuslink_academic.dart';
import 'package:campuslink_ai_tutor/campuslink_ai_tutor.dart';
import 'package:campuslink_community/campuslink_community.dart';
import 'package:campuslink_resources/campuslink_resources.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_controller.dart';
import '../onboarding/onboarding_screen.dart';
import '../home/home_shell.dart';
import '../profile/profile_screen.dart';
import 'routes.dart';

final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((ref) {
  return buildAppRouter(ref);
});

GoRouter buildAppRouter(Ref ref) {
  return GoRouter(
    initialLocation: '/home',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        redirect: (context, state) => '/home',
      ),
      ...authRoutes,
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            HomeShell(navigationShell: navigationShell),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/home',
                builder: (context, state) =>
                    const AcademicDashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/ai',
                builder: (context, state) => const AiHubScreen(),
                routes: aiTutorRoutes,
              ),
            ],
          ),
          StatefulShellBranch(
            routes: resourcesRoutes,
          ),
          StatefulShellBranch(
            routes: communityRoutes,
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      ...academicRoutes,
    ],
    redirect: (context, state) {
      final container = ProviderScope.containerOf(context);
      final authState = container.read(authControllerProvider);
      final location = state.matchedLocation;
      final isAuthRoute = location.startsWith('/auth');
      final isOnboarding = location == '/onboarding';

      if (!authState.isAuthenticated) {
        if (isAuthRoute) {
          return null;
        }
        return '/auth/login';
      }

      if (authState.profile?['university_id'] == null && !isOnboarding) {
        return '/onboarding';
      }

      if (isAuthRoute) {
        return '/home';
      }
      return null;
    },
  );
}
