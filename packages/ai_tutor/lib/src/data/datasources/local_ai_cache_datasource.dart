import 'dart:convert';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:drift/drift.dart';
import '../../domain/entities/ai_session.dart';
import '../../domain/entities/flashcard.dart';
import '../../domain/entities/quiz_payload.dart';

/// Reads and writes AI sessions, messages, quizzes, and flashcard decks
/// to/from the local Drift database for offline availability.
class LocalAiCacheDatasource {
  const LocalAiCacheDatasource(this._db);

  final AppDatabase _db;

  // ── Sessions ──────────────────────────────────────────────────────────────

  Future<void> saveSession(AiSession session) async {
    await _db.into(_db.localAiSessions).insertOnConflictUpdate(
          LocalAiSessionsCompanion.insert(
            id: session.id,
            userId: session.userId,
            sessionType: session.sessionType.name,
            title: session.title,
            documentId: Value(session.documentId),
            courseId: Value(session.courseId),
            createdAt: session.createdAt,
            updatedAt: session.updatedAt,
          ),
        );

    for (final msg in session.messages) {
      await saveMessage(msg);
    }
  }

  Future<List<AiSession>> listSessions({String? sessionType}) async {
    final query = _db.select(_db.localAiSessions);
    if (sessionType != null) {
      query.where((s) => s.sessionType.equals(sessionType));
    }
    query.orderBy([(s) => OrderingTerm.desc(s.createdAt)]);
    final rows = await query.get();
    return Future.wait(rows.map(_sessionRowToEntity));
  }

  Future<AiSession?> getSession(String sessionId) async {
    final row = await (_db.select(_db.localAiSessions)
          ..where((s) => s.id.equals(sessionId)))
        .getSingleOrNull();
    if (row == null) return null;
    return _sessionRowToEntity(row);
  }

  Future<void> saveMessage(AiMessage message) async {
    final tokens = message.tokensUsed ?? 0;
    await _db.into(_db.localAiMessages).insertOnConflictUpdate(
          LocalAiMessagesCompanion.insert(
            id: message.id,
            sessionId: message.sessionId,
            // userId is required by the table schema; fall back to empty string
            // when not available at the UI layer (RLS ensures server-side safety).
            userId: '',
            role: message.role,
            content: message.content,
            citationsJson: jsonEncode(
              message.citations
                  .map((c) => {
                        'chunk_id': c.chunkId,
                        'page_number': c.pageNumber,
                        'excerpt': c.excerpt,
                      })
                  .toList(),
            ),
            promptTokens: Value(tokens),
            completionTokens: const Value(0),
            createdAt: message.createdAt,
          ),
        );
  }

  Future<List<AiMessage>> getMessagesForSession(String sessionId) async {
    final rows = await (_db.select(_db.localAiMessages)
          ..where((m) => m.sessionId.equals(sessionId))
          ..orderBy([(m) => OrderingTerm.asc(m.createdAt)]))
        .get();
    return rows.map(_messageRowToEntity).toList();
  }

  // ── Quizzes (stored as special messages with role='quiz_payload') ─────────

  Future<void> saveQuizPayload(QuizPayload quiz) async {
    await _db.into(_db.localAiMessages).insertOnConflictUpdate(
          LocalAiMessagesCompanion.insert(
            id: quiz.sessionId,
            sessionId: quiz.sessionId,
            userId: '',
            role: 'quiz_payload',
            content: jsonEncode(_quizToJson(quiz)),
            citationsJson: '[]',
            createdAt: quiz.generatedAt,
          ),
        );
  }

  Future<List<QuizPayload>> getCachedQuizzes({String? documentId}) async {
    final rows = await (_db.select(_db.localAiMessages)
          ..where((m) => m.role.equals('quiz_payload')))
        .get();
    final quizzes = rows.map((r) {
      final json = jsonDecode(r.content) as Map<String, dynamic>;
      return _quizFromJson(json);
    }).toList();

    if (documentId != null) {
      return quizzes.where((q) => q.documentId == documentId).toList();
    }
    return quizzes;
  }

  // ── Flashcards (stored as special messages with role='flashcard_deck') ────

  Future<void> saveFlashcardDeck(FlashcardDeck deck) async {
    await _db.into(_db.localAiMessages).insertOnConflictUpdate(
          LocalAiMessagesCompanion.insert(
            id: deck.sessionId,
            sessionId: deck.sessionId,
            userId: '',
            role: 'flashcard_deck',
            content: jsonEncode(_deckToJson(deck)),
            citationsJson: '[]',
            createdAt: deck.generatedAt,
          ),
        );
  }

  Future<List<FlashcardDeck>> getCachedFlashcardDecks(
      {String? documentId}) async {
    final rows = await (_db.select(_db.localAiMessages)
          ..where((m) => m.role.equals('flashcard_deck')))
        .get();
    final decks = rows.map((r) {
      final json = jsonDecode(r.content) as Map<String, dynamic>;
      return _deckFromJson(json);
    }).toList();

    if (documentId != null) {
      return decks.where((d) => d.documentId == documentId).toList();
    }
    return decks;
  }

  Future<void> updateFlashcardMastery(
      String flashcardId, FlashcardMastery mastery) async {
    final decks = await getCachedFlashcardDecks();
    for (final deck in decks) {
      final idx = deck.cards.indexWhere((c) => c.id == flashcardId);
      if (idx >= 0) {
        final updatedCards = [...deck.cards];
        updatedCards[idx] = updatedCards[idx].copyWith(
          mastery: mastery,
          reviewCount: updatedCards[idx].reviewCount + 1,
          lastReviewedAt: DateTime.now().toUtc(),
        );
        final updatedDeck = FlashcardDeck(
          sessionId: deck.sessionId,
          documentId: deck.documentId,
          title: deck.title,
          cards: updatedCards,
          generatedAt: deck.generatedAt,
        );
        await saveFlashcardDeck(updatedDeck);
        return;
      }
    }
  }

  // ── Serializers ───────────────────────────────────────────────────────────

  Future<AiSession> _sessionRowToEntity(LocalAiSession row) async {
    final messages = await getMessagesForSession(row.id);
    final typeStr = row.sessionType;
    final sessionType = switch (typeStr) {
      'summary' => SessionType.summary,
      'explain' => SessionType.explain,
      'quiz' => SessionType.quiz,
      'flashcards' => SessionType.flashcards,
      _ => SessionType.chat,
    };
    return AiSession(
      id: row.id,
      userId: row.userId,
      sessionType: sessionType,
      title: row.title,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      documentId: row.documentId,
      courseId: row.courseId,
      messages: messages,
    );
  }

  AiMessage _messageRowToEntity(LocalAiMessage row) {
    final citationsRaw =
        jsonDecode(row.citationsJson) as List<dynamic>? ?? [];
    final citations = citationsRaw.map((c) {
      final cm = c as Map<String, dynamic>;
      return Citation(
        chunkId: cm['chunk_id'] as String,
        pageNumber: (cm['page_number'] as num).toInt(),
        excerpt: cm['excerpt'] as String? ?? '',
      );
    }).toList();

    return AiMessage(
      id: row.id,
      sessionId: row.sessionId,
      role: row.role,
      content: row.content,
      createdAt: row.createdAt,
      citations: citations,
      tokensUsed: row.promptTokens + row.completionTokens,
    );
  }

  Map<String, dynamic> _quizToJson(QuizPayload quiz) => {
        'session_id': quiz.sessionId,
        'document_id': quiz.documentId,
        'quiz_title': quiz.quizTitle,
        'difficulty': quiz.difficulty.name,
        'language': quiz.language,
        'generated_at': quiz.generatedAt.toIso8601String(),
        'questions': quiz.questions
            .map((q) => {
                  'id': q.id,
                  'type': q.type == QuestionType.trueFalse
                      ? 'true_false'
                      : 'mcq',
                  'question': q.question,
                  'options': q.options,
                  'correct_index': q.correctIndex,
                  'explanation': q.explanation,
                  'source_page': q.sourcePage,
                })
            .toList(),
      };

  QuizPayload _quizFromJson(Map<String, dynamic> json) {
    final questions = (json['questions'] as List<dynamic>).map((q) {
      final qm = q as Map<String, dynamic>;
      return QuizQuestion(
        id: qm['id'] as String,
        type: qm['type'] == 'true_false'
            ? QuestionType.trueFalse
            : QuestionType.mcq,
        question: qm['question'] as String,
        options: List<String>.from(qm['options'] as List),
        correctIndex: (qm['correct_index'] as num).toInt(),
        explanation: qm['explanation'] as String? ?? '',
        sourcePage: (qm['source_page'] as num?)?.toInt(),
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
      documentId: json['document_id'] as String,
      quizTitle: json['quiz_title'] as String,
      difficulty: difficulty,
      questions: questions,
      generatedAt: DateTime.parse(json['generated_at'] as String),
      language: json['language'] as String? ?? 'ar',
    );
  }

  Map<String, dynamic> _deckToJson(FlashcardDeck deck) => {
        'session_id': deck.sessionId,
        'document_id': deck.documentId,
        'title': deck.title,
        'generated_at': deck.generatedAt.toIso8601String(),
        'cards': deck.cards
            .map((c) => {
                  'id': c.id,
                  'front': c.front,
                  'back': c.back,
                  'hint': c.hint,
                  'source_page': c.sourcePage,
                  'mastery': c.mastery.name,
                  'review_count': c.reviewCount,
                  'last_reviewed_at':
                      c.lastReviewedAt?.toIso8601String(),
                })
            .toList(),
      };

  FlashcardDeck _deckFromJson(Map<String, dynamic> json) {
    final cards = (json['cards'] as List<dynamic>).map((c) {
      final cm = c as Map<String, dynamic>;
      final masteryStr = cm['mastery'] as String? ?? 'unseen';
      final mastery = switch (masteryStr) {
        'learning' => FlashcardMastery.learning,
        'reviewing' => FlashcardMastery.reviewing,
        'mastered' => FlashcardMastery.mastered,
        _ => FlashcardMastery.unseen,
      };
      return Flashcard(
        id: cm['id'] as String,
        sessionId: json['session_id'] as String,
        front: cm['front'] as String,
        back: cm['back'] as String,
        hint: cm['hint'] as String?,
        sourcePage: (cm['source_page'] as num?)?.toInt(),
        mastery: mastery,
        reviewCount: (cm['review_count'] as num?)?.toInt() ?? 0,
        lastReviewedAt: cm['last_reviewed_at'] != null
            ? DateTime.parse(cm['last_reviewed_at'] as String)
            : null,
      );
    }).toList();
    return FlashcardDeck(
      sessionId: json['session_id'] as String,
      documentId: json['document_id'] as String,
      title: json['title'] as String,
      cards: cards,
      generatedAt: DateTime.parse(json['generated_at'] as String),
    );
  }
}
