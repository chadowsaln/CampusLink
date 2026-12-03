import 'package:flutter_test/flutter_test.dart';
import 'package:campuslink_ai_tutor/campuslink_ai_tutor.dart';

Flashcard _card({String id = 'c1', FlashcardMastery mastery = FlashcardMastery.unseen}) =>
    Flashcard(
      id: id,
      sessionId: 'sess-1',
      front: 'ما هو التفاضل؟',
      back: 'معدل التغير الفوري',
      mastery: mastery,
    );

void main() {
  group('Flashcard', () {
    test('isMastered is true only for mastered status', () {
      expect(_card(mastery: FlashcardMastery.mastered).isMastered, isTrue);
      expect(_card(mastery: FlashcardMastery.learning).isMastered, isFalse);
      expect(_card(mastery: FlashcardMastery.unseen).isMastered, isFalse);
    });

    test('copyWith updates only specified fields', () {
      final original = _card();
      final updated = original.copyWith(mastery: FlashcardMastery.reviewing);
      expect(updated.mastery, FlashcardMastery.reviewing);
      expect(updated.front, original.front);
      expect(updated.id, original.id);
    });
  });

  group('FlashcardDeck', () {
    late FlashcardDeck deck;

    setUp(() {
      deck = FlashcardDeck(
        sessionId: 'sess-1',
        documentId: 'doc-1',
        title: 'بطاقات الرياضيات',
        cards: [
          _card(id: 'c1', mastery: FlashcardMastery.mastered),
          _card(id: 'c2', mastery: FlashcardMastery.mastered),
          _card(id: 'c3', mastery: FlashcardMastery.learning),
          _card(id: 'c4', mastery: FlashcardMastery.unseen),
        ],
        generatedAt: DateTime(2024, 12, 1),
      );
    });

    test('totalCards is correct', () {
      expect(deck.totalCards, 4);
    });

    test('masteredCount counts only mastered cards', () {
      expect(deck.masteredCount, 2);
    });

    test('masteryProgress is 0.5', () {
      expect(deck.masteryProgress, 0.5);
    });

    test('unseenCards filters correctly', () {
      expect(deck.unseenCards.length, 1);
      expect(deck.unseenCards.first.id, 'c4');
    });

    test('empty deck has 0 mastery progress', () {
      final empty = FlashcardDeck(
        sessionId: 'x',
        documentId: 'y',
        title: '',
        cards: const [],
        generatedAt: DateTime.now(),
      );
      expect(empty.masteryProgress, 0.0);
    });
  });
}
