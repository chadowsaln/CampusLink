import 'package:go_router/go_router.dart';
import 'presentation/screens/ai_hub_screen.dart';
import 'presentation/screens/document_manager_screen.dart';
import 'presentation/screens/summary_and_explain_screen.dart';
import 'presentation/screens/quiz_player_screen.dart';
import 'presentation/screens/flashcards_screen.dart';
import 'presentation/screens/rag_chat_screen.dart';

/// GoRouter sub-routes for the AI Tutor package.
/// Mount these inside the top-level router in `apps/campuslink_app`.
///
/// Usage:
/// ```dart
/// GoRoute(
///   path: '/ai',
///   builder: (_, __) => const AiHubScreen(),
///   routes: aiTutorRoutes,
/// )
/// ```
final List<RouteBase> aiTutorRoutes = [
  GoRoute(
    path: 'documents',
    builder: (_, __) => const DocumentManagerScreen(),
  ),
  GoRoute(
    path: 'summary',
    builder: (_, __) => const SummaryAndExplainScreen(),
  ),
  GoRoute(
    path: 'quiz',
    builder: (_, __) => const QuizPlayerScreen(),
  ),
  GoRoute(
    path: 'flashcards',
    builder: (_, __) => const FlashcardsScreen(),
  ),
  GoRoute(
    path: 'chat',
    builder: (context, state) {
      final sessionId = state.uri.queryParameters['session'];
      return RagChatScreen(sessionId: sessionId);
    },
  ),
];
