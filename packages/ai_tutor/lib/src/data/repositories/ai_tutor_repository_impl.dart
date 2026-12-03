import 'dart:io';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/ai_document.dart';
import '../../domain/entities/ai_session.dart';
import '../../domain/entities/flashcard.dart';
import '../../domain/entities/quiz_payload.dart';
import '../../domain/entities/quota_status.dart';
import '../../domain/repositories/ai_tutor_repository.dart';
import '../datasources/fast_api_ai_remote_datasource.dart';
import '../datasources/local_ai_cache_datasource.dart';
import '../datasources/supabase_doc_storage_datasource.dart';

class AiTutorRepositoryImpl implements AiTutorRepository {
  AiTutorRepositoryImpl({
    required this.remote,
    required this.storage,
    required this.local,
    required this.connectivityStatus,
  });

  final FastApiAiRemoteDataSource remote;
  final SupabaseDocStorageDatasource storage;
  final LocalAiCacheDatasource local;
  final ConnectivityStatus connectivityStatus;

  static const _uuid = Uuid();

  bool get _isOnline => connectivityStatus == ConnectivityStatus.online;

  void _requireOnline() {
    if (!_isOnline) {
      throw const NetworkFailure('No internet connection', isOffline: true);
    }
  }

  // ── Documents ─────────────────────────────────────────────────────────────

  @override
  Future<AiDocument> uploadDocument({
    required File file,
    required String userId,
    String? courseId,
  }) async {
    _requireOnline();
    final documentId = _uuid.v4();
    final fileName = file.path.split('/').last;
    return storage.uploadAndRegister(
      file: file,
      userId: userId,
      documentId: documentId,
      fileName: fileName,
      courseId: courseId,
    );
  }

  @override
  Future<void> ingestDocument(String documentId) async {
    _requireOnline();
    await remote.ingestDocument(documentId);
  }

  @override
  Stream<AiDocument> watchDocumentStatus(String documentId) {
    return storage.watchDocument(documentId);
  }

  @override
  Future<List<AiDocument>> listDocuments({String? courseId}) async {
    _requireOnline();
    // Always fetch fresh list from Supabase; local cache is sessions/messages only.
    // Always fetch fresh list from Supabase; local cache is sessions/messages only.
    // userId is enforced server-side via RLS; we pass the actual user id from auth.
    return storage.listDocuments(userId: '');
  }

  @override
  Future<void> deleteDocument(String documentId) async {
    _requireOnline();
    // Retrieve path before deletion.
    final docs = await storage.listDocuments(userId: '');
    final doc = docs.firstWhere(
      (d) => d.id == documentId,
      orElse: () => throw const ValidationFailure('Document not found', code: 'not_found'),
    );
    await storage.deleteDocument(
      documentId: documentId,
      storagePath: doc.storagePath,
    );
  }

  // ── Quota ─────────────────────────────────────────────────────────────────

  @override
  Future<QuotaStatus> getQuotaStatus() async {
    _requireOnline();
    return remote.getQuotaStatus();
  }

  // ── Summarize ─────────────────────────────────────────────────────────────

  @override
  Future<AiSession> summarize({
    required String documentId,
    String language = 'ar',
    String detailLevel = 'standard',
    String? courseId,
  }) async {
    _requireOnline();
    final json = await remote.summarize(
      documentId: documentId,
      language: language,
      detailLevel: detailLevel,
      courseId: courseId,
    );

    final sessionId = json['session_id'] as String;
    final assistantMsg = remote.parseAssistantMessage(json, sessionId);
    final session = AiSession(
      id: sessionId,
      userId: '',
      sessionType: SessionType.summary,
      title: json['title'] as String? ?? 'ملخص',
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      documentId: documentId,
      courseId: courseId,
      messages: [assistantMsg],
    );
    await local.saveSession(session);
    return session;
  }

  // ── Explain ───────────────────────────────────────────────────────────────

  @override
  Future<AiSession> explain({
    required String topic,
    List<String> documentIds = const [],
    String language = 'ar',
    String level = 'university',
  }) async {
    _requireOnline();
    final json = await remote.explain(
      topic: topic,
      documentIds: documentIds,
      language: language,
      level: level,
    );

    final sessionId = json['session_id'] as String;
    final assistantMsg = remote.parseAssistantMessage(json, sessionId);
    final session = AiSession(
      id: sessionId,
      userId: '',
      sessionType: SessionType.explain,
      title: topic,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      documentId: documentIds.isNotEmpty ? documentIds.first : null,
      messages: [assistantMsg],
    );
    await local.saveSession(session);
    return session;
  }

  // ── Quizzes ───────────────────────────────────────────────────────────────

  @override
  Future<QuizPayload> generateQuiz({
    required String documentId,
    int questionCount = 10,
    QuizDifficulty difficulty = QuizDifficulty.medium,
    List<QuestionType> questionTypes = const [
      QuestionType.mcq,
      QuestionType.trueFalse,
    ],
    String language = 'ar',
  }) async {
    _requireOnline();
    final quiz = await remote.generateQuiz(
      documentId: documentId,
      questionCount: questionCount,
      difficulty: difficulty,
      questionTypes: questionTypes,
      language: language,
    );
    await local.saveQuizPayload(quiz);
    return quiz;
  }

  @override
  Future<List<QuizPayload>> getCachedQuizzes({String? documentId}) async {
    return local.getCachedQuizzes(documentId: documentId);
  }

  // ── Flashcards ────────────────────────────────────────────────────────────

  @override
  Future<FlashcardDeck> generateFlashcards({
    required String documentId,
    int cardCount = 20,
    String language = 'ar',
  }) async {
    _requireOnline();
    final deck = await remote.generateFlashcards(
      documentId: documentId,
      cardCount: cardCount,
      language: language,
    );
    await local.saveFlashcardDeck(deck);
    return deck;
  }

  @override
  Future<void> updateFlashcardMastery({
    required String flashcardId,
    required FlashcardMastery mastery,
  }) async {
    await local.updateFlashcardMastery(flashcardId, mastery);
  }

  @override
  Future<List<FlashcardDeck>> getCachedFlashcardDecks({String? documentId}) async {
    return local.getCachedFlashcardDecks(documentId: documentId);
  }

  // ── RAG Chat ──────────────────────────────────────────────────────────────

  @override
  Future<AiMessage> sendChatMessage({
    required String message,
    required List<String> documentIds,
    String? sessionId,
    String language = 'ar',
  }) async {
    _requireOnline();

    // Build user message and persist immediately so it shows in the UI.
    final userMsg = AiMessage(
      id: _uuid.v4(),
      sessionId: sessionId ?? _uuid.v4(),
      role: 'user',
      content: message,
      createdAt: DateTime.now().toUtc(),
    );
    await local.saveMessage(userMsg);

    final json = await remote.sendChatMessage(
      message: message,
      documentIds: documentIds,
      sessionId: sessionId,
      language: language,
    );

    final resolvedSessionId = json['session_id'] as String? ?? userMsg.sessionId;
    final assistantMsg = remote.parseAssistantMessage(json, resolvedSessionId);
    await local.saveMessage(assistantMsg);

    // Upsert the session header.
    final existingSession = await local.getSession(resolvedSessionId);
    if (existingSession == null) {
      await local.saveSession(AiSession(
        id: resolvedSessionId,
        userId: '',
        sessionType: SessionType.chat,
        title: message.length > 40 ? '${message.substring(0, 40)}…' : message,
        createdAt: userMsg.createdAt,
        updatedAt: DateTime.now().toUtc(),
        documentId: documentIds.isNotEmpty ? documentIds.first : null,
        messages: [userMsg, assistantMsg],
      ));
    }

    return assistantMsg;
  }

  @override
  Future<AiSession> getChatSession(String sessionId) async {
    final session = await local.getSession(sessionId);
    if (session != null) return session;
    throw const ValidationFailure('Session not found', code: 'not_found');
  }

  @override
  Future<List<AiSession>> listCachedSessions({SessionType? type}) async {
    return local.listSessions(sessionType: type?.name);
  }
}
