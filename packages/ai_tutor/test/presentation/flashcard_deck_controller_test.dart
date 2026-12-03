import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:campuslink_ai_tutor/campuslink_ai_tutor.dart';

class MockAiTutorRepository extends Mock implements AiTutorRepository {}

FlashcardDeck _makeDeck(int count) => FlashcardDeck(
      sessionId: 'sess-1',
      documentId: 'doc-1',
      title: 'Test Deck',
      cards: List.generate(
        count,
        (i) => Flashcard(
          id: 'c$i',
          sessionId: 'sess-1',
          front: 'front $i',
          back: 'back $i',
        ),
      ),
      generatedAt: DateTime(2024, 1, 1),
    );

void main() {
  late ProviderContainer container;
  late MockAiTutorRepository mockRepo;
  late FlashcardDeck deck;

  setUp(() {
    deck = _makeDeck(3);
    mockRepo = MockAiTutorRepository();
    container = ProviderContainer(
      overrides: [
        aiTutorRepositoryProvider.overrideWithValue(mockRepo),
      ],
    );
  });

  tearDown(() => container.dispose());

  FlashcardDeckController controller() =>
      container.read(flashcardDeckControllerProvider(deck).notifier);
  FlashcardDeckState state() =>
      container.read(flashcardDeckControllerProvider(deck));

  group('FlashcardDeckController', () {
    test('initial state starts at index 0, not flipped', () {
      expect(state().currentIndex, 0);
      expect(state().isFlipped, isFalse);
    });

    test('flip toggles isFlipped', () {
      controller().flip();
      expect(state().isFlipped, isTrue);
      controller().flip();
      expect(state().isFlipped, isFalse);
    });

    test('next advances index and resets flip', () {
      controller().flip();
      controller().next();
      expect(state().currentIndex, 1);
      expect(state().isFlipped, isFalse);
    });

    test('previous goes back', () {
      controller().next();
      controller().previous();
      expect(state().currentIndex, 0);
    });

    test('previous on first card is no-op', () {
      controller().previous();
      expect(state().currentIndex, 0);
    });

    test('next on last card is no-op', () {
      controller().next();
      controller().next();
      controller().next(); // already at last
      expect(state().currentIndex, 2); // unchanged
    });

    test('isLast is true on the last card', () {
      controller().next();
      controller().next();
      expect(state().isLast, isTrue);
    });

    test('markMastery calls repo and updates local deck state', () async {
      when(() => mockRepo.updateFlashcardMastery(
            flashcardId: any(named: 'flashcardId'),
            mastery: any(named: 'mastery'),
          )).thenAnswer((_) async {});

      await controller().markMastery(FlashcardMastery.mastered);

      verify(() => mockRepo.updateFlashcardMastery(
            flashcardId: 'c0',
            mastery: FlashcardMastery.mastered,
          )).called(1);

      // Should advance to next card automatically
      expect(state().currentIndex, 1);
    });
  });
}
