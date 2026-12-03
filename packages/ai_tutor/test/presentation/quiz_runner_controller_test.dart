import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campuslink_ai_tutor/campuslink_ai_tutor.dart';

QuizPayload _makeQuiz(int count) => QuizPayload(
      sessionId: 'sess-1',
      documentId: 'doc-1',
      quizTitle: 'Test Quiz',
      difficulty: QuizDifficulty.easy,
      questions: List.generate(
        count,
        (i) => QuizQuestion(
          id: 'q$i',
          type: QuestionType.mcq,
          question: 'سؤال $i',
          options: ['أ', 'ب', 'ج'],
          correctIndex: 0,
          explanation: 'الإجابة هي أ',
        ),
      ),
      generatedAt: DateTime(2024, 1, 1),
    );

void main() {
  late ProviderContainer container;
  late QuizPayload quiz;

  setUp(() {
    quiz = _makeQuiz(3);
    container = ProviderContainer();
  });

  tearDown(() => container.dispose());

  QuizRunnerController controller() =>
      container.read(quizRunnerControllerProvider(quiz).notifier);
  QuizRunnerState state() =>
      container.read(quizRunnerControllerProvider(quiz));

  group('QuizRunnerController', () {
    test('initial state has index 0 and no answers', () {
      expect(state().currentIndex, 0);
      expect(state().answers, isEmpty);
      expect(state().isFinished, isFalse);
    });

    test('selectAnswer records the answer and shows explanation', () {
      controller().selectAnswer(0);
      expect(state().answers['q0'], 0);
      expect(state().showExplanation, isTrue);
    });

    test('selecting twice is ignored (idempotent)', () {
      controller().selectAnswer(0);
      controller().selectAnswer(2);
      expect(state().answers['q0'], 0); // first answer kept
    });

    test('nextQuestion advances index', () {
      controller().selectAnswer(0);
      controller().nextQuestion();
      expect(state().currentIndex, 1);
      expect(state().showExplanation, isFalse);
    });

    test('answering all questions sets isFinished', () {
      for (int i = 0; i < 3; i++) {
        controller().selectAnswer(0);
        controller().nextQuestion();
      }
      expect(state().isFinished, isTrue);
    });

    test('score is calculated correctly', () {
      // All correct
      for (int i = 0; i < 3; i++) {
        controller().selectAnswer(0); // correct
        controller().nextQuestion();
      }
      expect(state().score, 3);
      expect(state().percentage, 1.0);
    });

    test('restart resets all state', () {
      controller().selectAnswer(0);
      controller().nextQuestion();
      controller().restart();
      expect(state().currentIndex, 0);
      expect(state().answers, isEmpty);
      expect(state().isFinished, isFalse);
    });

    test('nextQuestion without answer is a no-op', () {
      controller().nextQuestion();
      expect(state().currentIndex, 0); // unchanged
    });

    test('isCurrentCorrect is true for right answer', () {
      controller().selectAnswer(0); // correctIndex is 0
      expect(state().isCurrentCorrect, isTrue);
    });

    test('isCurrentCorrect is false for wrong answer', () {
      controller().selectAnswer(1); // wrong
      expect(state().isCurrentCorrect, isFalse);
    });
  });
}
