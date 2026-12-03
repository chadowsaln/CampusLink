import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/quiz_payload.dart';
import 'ai_tutor_providers.dart';

// ── Generation ────────────────────────────────────────────────────────────

sealed class QuizGenState {
  const QuizGenState();
}

class QuizGenIdle extends QuizGenState {
  const QuizGenIdle();
}

class QuizGenLoading extends QuizGenState {
  const QuizGenLoading();
}

class QuizGenSuccess extends QuizGenState {
  const QuizGenSuccess(this.quiz);
  final QuizPayload quiz;
}

class QuizGenFailure extends QuizGenState {
  const QuizGenFailure(this.message);
  final String message;
}

class QuizGenerateController extends StateNotifier<QuizGenState> {
  QuizGenerateController(this._ref) : super(const QuizGenIdle());

  final Ref _ref;

  Future<void> generate({
    required String documentId,
    int questionCount = 10,
    QuizDifficulty difficulty = QuizDifficulty.medium,
    List<QuestionType> questionTypes = const [
      QuestionType.mcq,
      QuestionType.trueFalse,
    ],
    String language = 'ar',
  }) async {
    state = const QuizGenLoading();
    try {
      final quiz = await _ref.read(aiTutorRepositoryProvider).generateQuiz(
            documentId: documentId,
            questionCount: questionCount,
            difficulty: difficulty,
            questionTypes: questionTypes,
            language: language,
          );
      state = QuizGenSuccess(quiz);
    } catch (e) {
      state = QuizGenFailure(e.toString());
    }
  }

  void reset() => state = const QuizGenIdle();
}

final quizGenerateControllerProvider =
    StateNotifierProvider.autoDispose<QuizGenerateController, QuizGenState>(
  (ref) => QuizGenerateController(ref),
);

final cachedQuizzesProvider =
    FutureProvider.autoDispose.family<List<QuizPayload>, String?>((ref, documentId) {
  return ref.watch(aiTutorRepositoryProvider).getCachedQuizzes(documentId: documentId);
});

// ── Runner ────────────────────────────────────────────────────────────────

/// State for a quiz attempt in progress.
class QuizRunnerState {
  const QuizRunnerState({
    required this.quiz,
    this.currentIndex = 0,
    this.answers = const {},
    this.isFinished = false,
    this.showExplanation = false,
  });

  final QuizPayload quiz;
  final int currentIndex;

  /// question id → selected option index
  final Map<String, int> answers;
  final bool isFinished;
  final bool showExplanation;

  QuizQuestion get currentQuestion => quiz.questions[currentIndex];
  bool get hasAnswer => answers.containsKey(currentQuestion.id);
  int? get currentAnswer => answers[currentQuestion.id];
  bool get isCurrentCorrect =>
      hasAnswer && currentQuestion.isCorrect(currentAnswer!);

  int get score {
    int count = 0;
    for (final q in quiz.questions) {
      final a = answers[q.id];
      if (a != null && q.isCorrect(a)) count++;
    }
    return count;
  }

  double get percentage =>
      quiz.questionCount == 0 ? 0 : score / quiz.questionCount;

  QuizRunnerState copyWith({
    int? currentIndex,
    Map<String, int>? answers,
    bool? isFinished,
    bool? showExplanation,
  }) {
    return QuizRunnerState(
      quiz: quiz,
      currentIndex: currentIndex ?? this.currentIndex,
      answers: answers ?? this.answers,
      isFinished: isFinished ?? this.isFinished,
      showExplanation: showExplanation ?? this.showExplanation,
    );
  }
}

class QuizRunnerController extends StateNotifier<QuizRunnerState> {
  QuizRunnerController(QuizPayload quiz)
      : super(QuizRunnerState(quiz: quiz));

  void selectAnswer(int optionIndex) {
    if (state.hasAnswer || state.isFinished) return;
    state = state.copyWith(
      answers: {...state.answers, state.currentQuestion.id: optionIndex},
      showExplanation: true,
    );
  }

  void nextQuestion() {
    if (!state.hasAnswer) return;
    final nextIndex = state.currentIndex + 1;
    if (nextIndex >= state.quiz.questionCount) {
      state = state.copyWith(isFinished: true, showExplanation: false);
    } else {
      state = state.copyWith(
        currentIndex: nextIndex,
        showExplanation: false,
      );
    }
  }

  void restart() {
    state = QuizRunnerState(quiz: state.quiz);
  }
}

final quizRunnerControllerProvider = StateNotifierProvider.autoDispose
    .family<QuizRunnerController, QuizRunnerState, QuizPayload>(
  (ref, quiz) => QuizRunnerController(quiz),
);
