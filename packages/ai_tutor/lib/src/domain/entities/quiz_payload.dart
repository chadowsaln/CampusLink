import 'package:flutter/foundation.dart';

/// Type of a quiz question.
enum QuestionType { mcq, trueFalse }

/// Difficulty level of a quiz.
enum QuizDifficulty { easy, medium, hard }

/// A single question in a generated quiz.
@immutable
class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.type,
    required this.question,
    required this.correctIndex,
    required this.explanation,
    this.options = const [],
    this.sourcePage,
  });

  final String id;
  final QuestionType type;
  final String question;

  /// For MCQ: list of answer options (A, B, C, D).
  /// For true/false: ['True', 'False'].
  final List<String> options;

  /// Zero-based index of the correct option in [options].
  final int correctIndex;

  final String explanation;
  final int? sourcePage;

  String get correctAnswer => options.isNotEmpty ? options[correctIndex] : '';

  bool isCorrect(int selectedIndex) => selectedIndex == correctIndex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuizQuestion && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// A complete generated quiz with its questions and metadata.
@immutable
class QuizPayload {
  const QuizPayload({
    required this.sessionId,
    required this.documentId,
    required this.quizTitle,
    required this.difficulty,
    required this.questions,
    required this.generatedAt,
    this.language = 'ar',
  });

  final String sessionId;
  final String documentId;
  final String quizTitle;
  final QuizDifficulty difficulty;
  final List<QuizQuestion> questions;
  final DateTime generatedAt;
  final String language;

  int get questionCount => questions.length;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuizPayload &&
          runtimeType == other.runtimeType &&
          sessionId == other.sessionId;

  @override
  int get hashCode => sessionId.hashCode;
}

/// The student's result after completing a quiz attempt.
@immutable
class QuizResult {
  const QuizResult({
    required this.quizSessionId,
    required this.answers,
    required this.completedAt,
  });

  final String quizSessionId;

  /// Maps question id → selected index.
  final Map<String, int> answers;

  final DateTime completedAt;

  int scoreFor(QuizPayload quiz) {
    int correct = 0;
    for (final q in quiz.questions) {
      final selected = answers[q.id];
      if (selected != null && q.isCorrect(selected)) correct++;
    }
    return correct;
  }

  double percentageFor(QuizPayload quiz) {
    if (quiz.questionCount == 0) return 0;
    return scoreFor(quiz) / quiz.questionCount;
  }
}
