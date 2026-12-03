/// CampusLink AI Tutor package.
///
/// Exports:
/// - [aiTutorRoutes] — GoRouter sub-routes to mount under `/ai`
/// - All six screens
/// - Public Riverpod providers
/// - Domain entities
library campuslink_ai_tutor;

// Routes
export 'src/ai_tutor_routes.dart';

// Screens
export 'src/presentation/screens/ai_hub_screen.dart';
export 'src/presentation/screens/document_manager_screen.dart';
export 'src/presentation/screens/summary_and_explain_screen.dart';
export 'src/presentation/screens/quiz_player_screen.dart';
export 'src/presentation/screens/flashcards_screen.dart';
export 'src/presentation/screens/rag_chat_screen.dart';

// Providers (public surface)
export 'src/presentation/providers/ai_tutor_providers.dart'
    show
        aiTutorRepositoryProvider,
        appDatabaseProvider, // Track 04 overrides this
        fastApiClientProvider; // Track 04 may override this
export 'src/presentation/providers/upload_controller.dart';
export 'src/presentation/providers/quota_controller.dart';
export 'src/presentation/providers/session_controller.dart';
export 'src/presentation/providers/quiz_runner_controller.dart';
export 'src/presentation/providers/flashcard_deck_controller.dart';

// Widgets
export 'src/presentation/widgets/quota_meter_widget.dart';
export 'src/presentation/widgets/citation_chip.dart';
export 'src/presentation/widgets/processing_status_banner.dart';

// Domain entities
export 'src/domain/entities/ai_document.dart';
export 'src/domain/entities/ai_session.dart';
export 'src/domain/entities/quiz_payload.dart';
export 'src/domain/entities/flashcard.dart';
export 'src/domain/entities/quota_status.dart';

// Repository interface
export 'src/domain/repositories/ai_tutor_repository.dart';
