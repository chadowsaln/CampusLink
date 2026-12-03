import 'package:flutter_test/flutter_test.dart';
import 'package:campuslink_ai_tutor/campuslink_ai_tutor.dart';

void main() {
  group('QuizQuestion', () {
    late QuizQuestion question;

    setUp(() {
      question = const QuizQuestion(
        id: 'q1',
        type: QuestionType.mcq,
        question: 'ما هو قانون أوم؟',
        options: ['V = IR', 'V = I/R', 'V = I+R', 'V = I*R²'],
        correctIndex: 0,
        explanation: 'قانون أوم ينص على أن الجهد = التيار × المقاومة',
        sourcePage: 42,
      );
    });

    test('isCorrect returns true for correct index', () {
      expect(question.isCorrect(0), isTrue);
    });

    test('isCorrect returns false for wrong index', () {
      expect(question.isCorrect(1), isFalse);
      expect(question.isCorrect(2), isFalse);
    });

    test('correctAnswer returns the right option text', () {
      expect(question.correctAnswer, 'V = IR');
    });

    test('sourcePage is preserved', () {
      expect(question.sourcePage, 42);
    });
  });

  group('QuizPayload', () {
    late QuizPayload quiz;

    setUp(() {
      quiz = QuizPayload(
        sessionId: 'sess-1',
        documentId: 'doc-1',
        quizTitle: 'اختبار الفيزياء',
        difficulty: QuizDifficulty.medium,
        questions: [
          const QuizQuestion(
            id: 'q1',
            type: QuestionType.mcq,
            question: 'سؤال 1',
            options: ['أ', 'ب', 'ج'],
            correctIndex: 0,
            explanation: 'شرح 1',
          ),
          const QuizQuestion(
            id: 'q2',
            type: QuestionType.trueFalse,
            question: 'سؤال 2',
            options: ['صح', 'خطأ'],
            correctIndex: 1,
            explanation: 'شرح 2',
          ),
        ],
        generatedAt: DateTime(2024, 12, 1),
      );
    });

    test('questionCount is correct', () {
      expect(quiz.questionCount, 2);
    });

    test('equality is by sessionId', () {
      final other = QuizPayload(
        sessionId: 'sess-1',
        documentId: 'doc-2',
        quizTitle: 'مختلف',
        difficulty: QuizDifficulty.hard,
        questions: const [],
        generatedAt: DateTime(2024, 1, 1),
      );
      expect(quiz, equals(other));
    });
  });

  group('QuizResult scoring', () {
    late QuizPayload quiz;

    setUp(() {
      quiz = QuizPayload(
        sessionId: 'sess-1',
        documentId: 'doc-1',
        quizTitle: 'test',
        difficulty: QuizDifficulty.easy,
        questions: List.generate(
          4,
          (i) => QuizQuestion(
            id: 'q$i',
            type: QuestionType.mcq,
            question: 'سؤال $i',
            options: const ['أ', 'ب', 'ج'],
            correctIndex: 0,
            explanation: '',
          ),
        ),
        generatedAt: DateTime(2024, 1, 1),
      );
    });

    test('all correct gives 100%', () {
      final result = QuizResult(
        quizSessionId: 'sess-1',
        answers: {'q0': 0, 'q1': 0, 'q2': 0, 'q3': 0},
        completedAt: DateTime.now(),
      );
      expect(result.scoreFor(quiz), 4);
      expect(result.percentageFor(quiz), 1.0);
    });

    test('all wrong gives 0%', () {
      final result = QuizResult(
        quizSessionId: 'sess-1',
        answers: {'q0': 1, 'q1': 2, 'q2': 1, 'q3': 2},
        completedAt: DateTime.now(),
      );
      expect(result.scoreFor(quiz), 0);
      expect(result.percentageFor(quiz), 0.0);
    });

    test('partial score is correct', () {
      final result = QuizResult(
        quizSessionId: 'sess-1',
        answers: {'q0': 0, 'q1': 0, 'q2': 1, 'q3': 2},
        completedAt: DateTime.now(),
      );
      expect(result.scoreFor(quiz), 2);
      expect(result.percentageFor(quiz), 0.5);
    });
  });
}
