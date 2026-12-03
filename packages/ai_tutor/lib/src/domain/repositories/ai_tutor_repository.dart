import 'dart:io';
import '../entities/ai_document.dart';
import '../entities/ai_session.dart';
import '../entities/flashcard.dart';
import '../entities/quiz_payload.dart';
import '../entities/quota_status.dart';

/// Contract for all AI-tutor operations.
///
/// Implementations decide whether to fetch from FastAPI/Supabase or fall back
/// to the local Drift cache when offline.
abstract interface class AiTutorRepository {
  // ── Documents ────────────────────────────────────────────────────────────

  /// Upload a PDF and register it in Supabase, then trigger background ingestion.
  Future<AiDocument> uploadDocument({
    required File file,
    required String userId,
    String? courseId,
  });

  /// Start ingestion job for a document that is already uploaded.
  Future<void> ingestDocument(String documentId);

  /// Stream live status updates for a document via Supabase Realtime.
  Stream<AiDocument> watchDocumentStatus(String documentId);

  /// List all documents belonging to the current user.
  Future<List<AiDocument>> listDocuments({String? courseId});

  /// Delete a document and its storage object.
  Future<void> deleteDocument(String documentId);

  // ── Quota ─────────────────────────────────────────────────────────────────

  /// Fetch current daily quota usage for the signed-in student.
  Future<QuotaStatus> getQuotaStatus();

  // ── Summarize ─────────────────────────────────────────────────────────────

  /// Summarize a document.  Returns the session with the assistant message.
  Future<AiSession> summarize({
    required String documentId,
    String language = 'ar',
    String detailLevel = 'standard', // 'brief' | 'standard' | 'deep'
    String? courseId,
  });

  // ── Explain ───────────────────────────────────────────────────────────────

  /// Explain a topic, optionally grounded in specific document(s).
  Future<AiSession> explain({
    required String topic,
    List<String> documentIds = const [],
    String language = 'ar',
    String level = 'university', // 'beginner' | 'university' | 'advanced'
  });

  // ── Quizzes ───────────────────────────────────────────────────────────────

  /// Generate a quiz from a document.
  Future<QuizPayload> generateQuiz({
    required String documentId,
    int questionCount = 10,
    QuizDifficulty difficulty = QuizDifficulty.medium,
    List<QuestionType> questionTypes = const [QuestionType.mcq, QuestionType.trueFalse],
    String language = 'ar',
  });

  /// Load previously generated quizzes (from local cache).
  Future<List<QuizPayload>> getCachedQuizzes({String? documentId});

  // ── Flashcards ────────────────────────────────────────────────────────────

  /// Generate a flashcard deck from a document.
  Future<FlashcardDeck> generateFlashcards({
    required String documentId,
    int cardCount = 20,
    String language = 'ar',
  });

  /// Update mastery level of a flashcard (persisted locally).
  Future<void> updateFlashcardMastery({
    required String flashcardId,
    required FlashcardMastery mastery,
  });

  /// Load previously generated flashcard decks (from local cache).
  Future<List<FlashcardDeck>> getCachedFlashcardDecks({String? documentId});

  // ── RAG Chat ──────────────────────────────────────────────────────────────

  /// Send a message within an existing or new chat session.
  Future<AiMessage> sendChatMessage({
    required String message,
    required List<String> documentIds,
    String? sessionId,
    String language = 'ar',
  });

  /// Load an existing chat session with its messages (local or remote).
  Future<AiSession> getChatSession(String sessionId);

  /// List all past sessions of a given type (from local cache).
  Future<List<AiSession>> listCachedSessions({SessionType? type});
}
