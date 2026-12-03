import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/ai_session.dart';
import 'ai_tutor_providers.dart';

/// Lists cached sessions of a given type.
final cachedSessionsProvider =
    FutureProvider.autoDispose.family<List<AiSession>, SessionType?>((ref, type) {
  return ref.watch(aiTutorRepositoryProvider).listCachedSessions(type: type);
});

/// Fetches a single session by ID (from local cache).
final sessionProvider =
    FutureProvider.autoDispose.family<AiSession, String>((ref, sessionId) {
  return ref.watch(aiTutorRepositoryProvider).getChatSession(sessionId);
});

// ── Summarize / Explain ───────────────────────────────────────────────────

sealed class AiRequestState {
  const AiRequestState();
}

class AiRequestIdle extends AiRequestState {
  const AiRequestIdle();
}

class AiRequestLoading extends AiRequestState {
  const AiRequestLoading();
}

class AiRequestSuccess extends AiRequestState {
  const AiRequestSuccess(this.session);
  final AiSession session;
}

class AiRequestFailure extends AiRequestState {
  const AiRequestFailure(this.message);
  final String message;
}

class SummarizeController extends StateNotifier<AiRequestState> {
  SummarizeController(this._ref) : super(const AiRequestIdle());

  final Ref _ref;

  Future<void> summarize({
    required String documentId,
    String language = 'ar',
    String detailLevel = 'standard',
  }) async {
    state = const AiRequestLoading();
    try {
      final session = await _ref.read(aiTutorRepositoryProvider).summarize(
            documentId: documentId,
            language: language,
            detailLevel: detailLevel,
          );
      state = AiRequestSuccess(session);
    } catch (e) {
      state = AiRequestFailure(e.toString());
    }
  }

  void reset() => state = const AiRequestIdle();
}

final summarizeControllerProvider =
    StateNotifierProvider.autoDispose<SummarizeController, AiRequestState>(
  (ref) => SummarizeController(ref),
);

class ExplainController extends StateNotifier<AiRequestState> {
  ExplainController(this._ref) : super(const AiRequestIdle());

  final Ref _ref;

  Future<void> explain({
    required String topic,
    List<String> documentIds = const [],
    String language = 'ar',
    String level = 'university',
  }) async {
    state = const AiRequestLoading();
    try {
      final session = await _ref.read(aiTutorRepositoryProvider).explain(
            topic: topic,
            documentIds: documentIds,
            language: language,
            level: level,
          );
      state = AiRequestSuccess(session);
    } catch (e) {
      state = AiRequestFailure(e.toString());
    }
  }

  void reset() => state = const AiRequestIdle();
}

final explainControllerProvider =
    StateNotifierProvider.autoDispose<ExplainController, AiRequestState>(
  (ref) => ExplainController(ref),
);
