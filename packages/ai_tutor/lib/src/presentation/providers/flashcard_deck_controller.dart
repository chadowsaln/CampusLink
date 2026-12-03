import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/flashcard.dart';
import 'ai_tutor_providers.dart';

// ── Generation ────────────────────────────────────────────────────────────

sealed class FlashcardGenState {
  const FlashcardGenState();
}

class FlashcardGenIdle extends FlashcardGenState {
  const FlashcardGenIdle();
}

class FlashcardGenLoading extends FlashcardGenState {
  const FlashcardGenLoading();
}

class FlashcardGenSuccess extends FlashcardGenState {
  const FlashcardGenSuccess(this.deck);
  final FlashcardDeck deck;
}

class FlashcardGenFailure extends FlashcardGenState {
  const FlashcardGenFailure(this.message);
  final String message;
}

class FlashcardGenerateController extends StateNotifier<FlashcardGenState> {
  FlashcardGenerateController(this._ref) : super(const FlashcardGenIdle());

  final Ref _ref;

  Future<void> generate({
    required String documentId,
    int cardCount = 20,
    String language = 'ar',
  }) async {
    state = const FlashcardGenLoading();
    try {
      final deck = await _ref.read(aiTutorRepositoryProvider).generateFlashcards(
            documentId: documentId,
            cardCount: cardCount,
            language: language,
          );
      state = FlashcardGenSuccess(deck);
    } catch (e) {
      state = FlashcardGenFailure(e.toString());
    }
  }
}

final flashcardGenerateControllerProvider =
    StateNotifierProvider.autoDispose<FlashcardGenerateController, FlashcardGenState>(
  (ref) => FlashcardGenerateController(ref),
);

final cachedFlashcardDecksProvider =
    FutureProvider.autoDispose.family<List<FlashcardDeck>, String?>((ref, documentId) {
  return ref.watch(aiTutorRepositoryProvider).getCachedFlashcardDecks(documentId: documentId);
});

// ── Deck viewer state ─────────────────────────────────────────────────────

class FlashcardDeckState {
  const FlashcardDeckState({
    required this.deck,
    this.currentIndex = 0,
    this.isFlipped = false,
  });

  final FlashcardDeck deck;
  final int currentIndex;
  final bool isFlipped;

  Flashcard get current => deck.cards[currentIndex];
  bool get isLast => currentIndex >= deck.cards.length - 1;

  FlashcardDeckState copyWith({
    int? currentIndex,
    bool? isFlipped,
    FlashcardDeck? deck,
  }) {
    return FlashcardDeckState(
      deck: deck ?? this.deck,
      currentIndex: currentIndex ?? this.currentIndex,
      isFlipped: isFlipped ?? this.isFlipped,
    );
  }
}

class FlashcardDeckController extends StateNotifier<FlashcardDeckState> {
  FlashcardDeckController({required FlashcardDeck deck, required Ref ref})
      : _ref = ref,
        super(FlashcardDeckState(deck: deck));

  final Ref _ref;

  void flip() => state = state.copyWith(isFlipped: !state.isFlipped);

  void next() {
    if (state.isLast) return;
    state = state.copyWith(
      currentIndex: state.currentIndex + 1,
      isFlipped: false,
    );
  }

  void previous() {
    if (state.currentIndex == 0) return;
    state = state.copyWith(
      currentIndex: state.currentIndex - 1,
      isFlipped: false,
    );
  }

  Future<void> markMastery(FlashcardMastery mastery) async {
    await _ref
        .read(aiTutorRepositoryProvider)
        .updateFlashcardMastery(flashcardId: state.current.id, mastery: mastery);

    // Update local deck state.
    final updatedCards = [...state.deck.cards];
    final idx = state.currentIndex;
    updatedCards[idx] = updatedCards[idx].copyWith(mastery: mastery);
    final updatedDeck = FlashcardDeck(
      sessionId: state.deck.sessionId,
      documentId: state.deck.documentId,
      title: state.deck.title,
      cards: updatedCards,
      generatedAt: state.deck.generatedAt,
    );
    state = state.copyWith(deck: updatedDeck);
    if (!state.isLast) next();
  }
}

final flashcardDeckControllerProvider = StateNotifierProvider.autoDispose
    .family<FlashcardDeckController, FlashcardDeckState, FlashcardDeck>(
  (ref, deck) => FlashcardDeckController(deck: deck, ref: ref),
);
