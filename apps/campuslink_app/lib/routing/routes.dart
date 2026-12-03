import 'package:campuslink_academic/campuslink_academic.dart';
import 'package:go_router/go_router.dart';

import '../auth/login_screen.dart';
import '../auth/signup_screen.dart';
import '../auth/forgot_password_screen.dart';

final List<RouteBase> authRoutes = <RouteBase>[
  GoRoute(
    path: '/auth/login',
    builder: (context, state) => const LoginScreen(),
  ),
  GoRoute(
    path: '/auth/signup',
    builder: (context, state) => const SignupScreen(),
  ),
  GoRoute(
    path: '/auth/forgot',
    builder: (context, state) => const ForgotPasswordScreen(),
  ),
];

final List<RouteBase> academicRoutes = <RouteBase>[
  GoRoute(
    path: '/schedule',
    builder: (context, state) => const AcademicScheduleScreen(),
  ),
  GoRoute(
    path: '/assignments',
    builder: (context, state) => const AcademicAssignmentsScreen(),
  ),
  GoRoute(
    path: '/exams',
    builder: (context, state) => const AcademicExamsScreen(),
  ),
  GoRoute(
    path: '/courses',
    builder: (context, state) => const AcademicCoursesScreen(),
  ),
];
