import 'package:campuslink_core/campuslink_core.dart';
import '../../domain/entities/ai_document.dart';
import '../../domain/entities/ai_session.dart';
import '../../domain/entities/flashcard.dart';
import '../../domain/entities/quiz_payload.dart';
import '../../domain/entities/quota_status.dart';

/// Calls FastAPI endpoints under /api/v1.
/// Uses [FastApiClient] from campuslink_core which injects the Supabase JWT.
class FastApiAiRemoteDataSource {
  const FastApiAiRemoteDataSource(this._client);

  final FastApiClient _client;

  /// Unwraps a [Result<ApiResponse>], throws the [AppFailure] on error,
  /// and returns the response body as a [Map<String, dynamic>].
  Map<String, dynamic> _unwrapJson(Result<ApiResponse> result) {
    final response = result.requireValue;
    final body = response.body;
    if (body is Map<String, dynamic>) return body;
    throw const ValidationFailure('Unexpected response format');
  }

  // ── Ingest ────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> ingestDocument(String documentId) async {
    final result = await _client.post(
      '/api/v1/documents/$documentId/ingest',
      body: {},
    );
    return _unwrapJson(result);
  }

  Future<Map<String, dynamic>> getDocumentStatus(String documentId) async {
    final result = await _client.get('/api/v1/documents/$documentId/status');
    return _unwrapJson(result);
  }

  // ── Quota ─────────────────────────────────────────────────────────────────

  Future<QuotaStatus> getQuotaStatus() async {
    final result = await _client.get('/api/v1/quotas/me');
    return _parseQuotaStatus(_unwrapJson(result));
  }

  // ── Summarize ─────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> summarize({
    required String documentId,
    required String language,
    required String detailLevel,
    String? courseId,
  }) async {
    final result = await _client.post(
      '/api/v1/ai/summarize',
      body: {
        'document_id': documentId,
        'language': language,
        'detail_level': detailLevel,
        if (courseId != null) 'course_id': courseId,
      },
    );
    return _unwrapJson(result);
  }

  // ── Explain ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> explain({
    required String topic,
    required List<String> documentIds,
    required String language,
    required String level,
  }) async {
    final result = await _client.post(
      '/api/v1/ai/explain',
      body: {
        'topic': topic,
        'document_ids': documentIds,
        'language': language,
        'level': level,
      },
    );
    return _unwrapJson(result);
  }

  // ── Quizzes ───────────────────────────────────────────────────────────────

  Future<QuizPayload> generateQuiz({
    required String documentId,
    required int questionCount,
    required QuizDifficulty difficulty,
    required List<QuestionType> questionTypes,
    required String language,
  }) async {
    final result = await _client.post(
      '/api/v1/ai/quizzes/generate',
      body: {
        'document_id': documentId,
        'question_count': questionCount,
        'difficulty': difficulty.name,
        'question_types': questionTypes
            .map((t) => t == QuestionType.mcq ? 'mcq' : 'true_false')
            .toList(),
        'language': language,
      },
    );
    return _parseQuizPayload(_unwrapJson(result), documentId);
  }

  // ── Flashcards ────────────────────────────────────────────────────────────

  Future<FlashcardDeck> generateFlashcards({
    required String documentId,
    required int cardCount,
    required String language,
  }) async {
    final result = await _client.post(
      '/api/v1/ai/flashcards/generate',
      body: {
        'document_id': documentId,
        'card_count': cardCount,
        'language': language,
      },
    );
    return _parseFlashcardDeck(_unwrapJson(result), documentId);
  }

  // ── RAG Chat ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> sendChatMessage({
    required String message,
    required List<String> documentIds,
    String? sessionId,
    required String language,
  }) async {
    final result = await _client.post(
      '/api/v1/ai/chat',
      body: {
        'message': message,
        'document_ids': documentIds,
        'language': language,
        if (sessionId != null) 'session_id': sessionId,
      },
    );
    return _unwrapJson(result);
  }

  // ── Parsers ───────────────────────────────────────────────────────────────

  QuotaStatus _parseQuotaStatus(Map<String, dynamic> json) {
    final planStr = (json['plan_tier'] as String? ?? 'free');
    final planTier = switch (planStr) {
      'student_plus' => PlanTier.studentPlus,
      'university_enterprise' => PlanTier.universityEnterprise,
      _ => PlanTier.free,
    };
    return QuotaStatus(
      planTier: planTier,
      aiRequestsUsed: (json['ai_requests_used'] as num? ?? 0).toInt(),
      aiRequestsLimit: (json['ai_requests_limit'] as num? ?? 15).toInt(),
      uploadsUsed: (json['uploads_used'] as num? ?? 0).toInt(),
      uploadsLimit: (json['uploads_limit'] as num? ?? 2).toInt(),
      quizzesGeneratedToday: (json['quizzes_generated_today'] as num? ?? 0).toInt(),
      quizzesLimit: (json['quizzes_limit'] as num? ?? 3).toInt(),
      resetsAt: DateTime.parse(json['resets_at'] as String),
    );
  }

  QuizPayload _parseQuizPayload(Map<String, dynamic> json, String documentId) {
    final questions = (json['questions'] as List<dynamic>).map((q) {
      final qMap = q as Map<String, dynamic>;
      final typeStr = qMap['type'] as String? ?? 'mcq';
      return QuizQuestion(
        id: qMap['id'] as String,
        type: typeStr == 'true_false' ? QuestionType.trueFalse : QuestionType.mcq,
        question: qMap['question'] as String,
        options: List<String>.from(qMap['options'] as List? ?? []),
        correctIndex: (qMap['correct_index'] as num).toInt(),
        explanation: qMap['explanation'] as String? ?? '',
        sourcePage: (qMap['source_page'] as num?)?.toInt(),
      );
    }).toList();

    final diffStr = json['difficulty'] as String? ?? 'medium';
    final difficulty = switch (diffStr) {
      'easy' => QuizDifficulty.easy,
      'hard' => QuizDifficulty.hard,
      _ => QuizDifficulty.medium,
    };

    return QuizPayload(
      sessionId: json['session_id'] as String,
      documentId: documentId,
      quizTitle: json['quiz_title'] as String? ?? 'Quiz',
      difficulty: difficulty,
      questions: questions,
      generatedAt: DateTime.now().toUtc(),
      language: json['language'] as String? ?? 'ar',
    );
  }

  FlashcardDeck _parseFlashcardDeck(Map<String, dynamic> json, String documentId) {
    final cards = (json['cards'] as List<dynamic>).map((c) {
      final cMap = c as Map<String, dynamic>;
      return Flashcard(
        id: cMap['id'] as String,
        sessionId: json['session_id'] as String,
        front: cMap['front'] as String,
        back: cMap['back'] as String,
        hint: cMap['hint'] as String?,
        sourcePage: (cMap['source_page'] as num?)?.toInt(),
      );
    }).toList();

    return FlashcardDeck(
      sessionId: json['session_id'] as String,
      documentId: documentId,
      title: json['deck_title'] as String? ?? 'Flashcards',
      cards: cards,
      generatedAt: DateTime.now().toUtc(),
    );
  }

  AiMessage parseAssistantMessage(Map<String, dynamic> json, String sessionId) {
    final citationsRaw = json['citations'] as List<dynamic>? ?? [];
    final citations = citationsRaw.map((c) {
      final cm = c as Map<String, dynamic>;
      return Citation(
        chunkId: cm['chunk_id'] as String,
        pageNumber: (cm['page_number'] as num).toInt(),
        excerpt: cm['excerpt'] as String? ?? '',
      );
    }).toList();

    return AiMessage(
      id: json['message_id'] as String? ?? 'msg_${DateTime.now().millisecondsSinceEpoch}',
      sessionId: sessionId,
      role: 'assistant',
      content: json['content'] as String,
      createdAt: DateTime.now().toUtc(),
      citations: citations,
      tokensUsed: (json['tokens_used'] as num?)?.toInt(),
    );
  }
}
