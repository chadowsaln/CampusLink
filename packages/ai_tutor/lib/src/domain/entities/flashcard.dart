import 'package:flutter/foundation.dart';

/// Mastery level of a flashcard — used for spaced-repetition scheduling.
enum FlashcardMastery { unseen, learning, reviewing, mastered }

/// A single flashcard with a front (question/term) and back (answer/definition).
@immutable
class Flashcard {
  const Flashcard({
    required this.id,
    required this.sessionId,
    required this.front,
    required this.back,
    this.hint,
    this.sourcePage,
    this.mastery = FlashcardMastery.unseen,
    this.reviewCount = 0,
    this.lastReviewedAt,
  });

  final String id;
  final String sessionId;
  final String front;
  final String back;
  final String? hint;
  final int? sourcePage;
  final FlashcardMastery mastery;
  final int reviewCount;
  final DateTime? lastReviewedAt;

  bool get isMastered => mastery == FlashcardMastery.mastered;

  Flashcard copyWith({
    String? id,
    String? sessionId,
    String? front,
    String? back,
    String? hint,
    int? sourcePage,
    FlashcardMastery? mastery,
    int? reviewCount,
    DateTime? lastReviewedAt,
  }) {
    return Flashcard(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      front: front ?? this.front,
      back: back ?? this.back,
      hint: hint ?? this.hint,
      sourcePage: sourcePage ?? this.sourcePage,
      mastery: mastery ?? this.mastery,
      reviewCount: reviewCount ?? this.reviewCount,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Flashcard && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// A deck of flashcards generated from a document.
@immutable
class FlashcardDeck {
  const FlashcardDeck({
    required this.sessionId,
    required this.documentId,
    required this.title,
    required this.cards,
    required this.generatedAt,
  });

  final String sessionId;
  final String documentId;
  final String title;
  final List<Flashcard> cards;
  final DateTime generatedAt;

  int get totalCards => cards.length;
  int get masteredCount => cards.where((c) => c.isMastered).length;
  double get masteryProgress => totalCards == 0 ? 0 : masteredCount / totalCards;

  List<Flashcard> get unseenCards =>
      cards.where((c) => c.mastery == FlashcardMastery.unseen).toList();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FlashcardDeck &&
          runtimeType == other.runtimeType &&
          sessionId == other.sessionId;

  @override
  int get hashCode => sessionId.hashCode;
}
