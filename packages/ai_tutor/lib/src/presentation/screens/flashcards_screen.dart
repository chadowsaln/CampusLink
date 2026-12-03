import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import '../providers/flashcard_deck_controller.dart';
import '../providers/upload_controller.dart';
import '../../domain/entities/ai_document.dart';
import '../../domain/entities/flashcard.dart';

/// Shows a list of saved decks and launches the interactive card viewer.
class FlashcardsScreen extends ConsumerStatefulWidget {
  const FlashcardsScreen({super.key});

  @override
  ConsumerState<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends ConsumerState<FlashcardsScreen> {
  String? _docId;
  int _cardCount = 20;
  String _language = 'ar';

  @override
  Widget build(BuildContext context) {
    final isOnline =
        ref.watch(connectivityStatusProvider).valueOrNull == ConnectivityStatus.online;
    final genState = ref.watch(flashcardGenerateControllerProvider);
    final decksAsync = ref.watch(cachedFlashcardDecksProvider(null));

    return Scaffold(
      appBar: AppBar(title: const Text('بطاقات الاستذكار')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Setup form
          _buildSetupCard(context, isOnline, genState),
          const SizedBox(height: 24),

          // Saved decks
          Text('البطاقات المحفوظة',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          decksAsync.when(
            loading: () =>
                const CampusLoadingSkeleton(itemCount: 2, itemHeight: 72),
            error: (_, __) => const SizedBox.shrink(),
            data: (decks) => decks.isEmpty
                ? const CampusEmptyState(
                    icon: Icons.style_rounded,
                    message: 'لا توجد بطاقات محفوظة بعد',
                  )
                : Column(
                    children: decks
                        .map((d) => _DeckTile(
                              deck: d,
                              onTap: () => _openDeck(context, d),
                            ))
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSetupCard(
      BuildContext context, bool isOnline, FlashcardGenState genState) {
    return CampusCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('توليد بطاقات جديدة',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            // Document selector
            _DocSelector(
              selectedId: _docId,
              onSelected: (v) => setState(() => _docId = v),
            ),
            const SizedBox(height: 10),
            Text('عدد البطاقات: $_cardCount'),
            Slider(
              value: _cardCount.toDouble(),
              min: 5,
              max: 50,
              divisions: 9,
              label: '$_cardCount',
              onChanged: (v) => setState(() => _cardCount = v.round()),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _language,
              decoration: const InputDecoration(
                labelText: 'اللغة',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'ar', child: Text('العربية')),
                DropdownMenuItem(value: 'en', child: Text('English')),
              ],
              onChanged: (v) => setState(() => _language = v ?? 'ar'),
            ),
            const SizedBox(height: 16),
            if (genState is FlashcardGenLoading)
              const Center(child: CircularProgressIndicator())
            else if (genState is FlashcardGenFailure)
              Text((genState).message,
                  style: TextStyle(color: CampusColors.error))
            else if (genState is FlashcardGenSuccess)
              FilledButton.icon(
                onPressed: () => _openDeck(context, (genState).deck),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('ابدأ المراجعة'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44)),
              )
            else
              FilledButton.icon(
                onPressed: (!isOnline || _docId == null)
                    ? null
                    : () => ref
                        .read(flashcardGenerateControllerProvider.notifier)
                        .generate(
                          documentId: _docId!,
                          cardCount: _cardCount,
                          language: _language,
                        ),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('توليد بطاقات'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44)),
              ),
          ],
        ),
      ),
    );
  }

  void _openDeck(BuildContext context, FlashcardDeck deck) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _FlashcardDeckViewer(deck: deck),
    ));
  }
}

class _DocSelector extends ConsumerWidget {
  const _DocSelector({required this.selectedId, required this.onSelected});

  final String? selectedId;
  final void Function(String?) onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docsAsync = ref.watch(documentsListProvider);
    return docsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (docs) {
        final ready =
            docs.where((d) => d.status == DocumentStatus.ready).toList();
        return DropdownButtonFormField<String>(
          value: selectedId,
          decoration: const InputDecoration(
            labelText: 'الملف',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.picture_as_pdf_rounded),
          ),
          hint: const Text('اختر ملفاً…'),
          items: ready
              .map((d) => DropdownMenuItem(
                    value: d.id,
                    child: Text(d.fileName,
                        overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: onSelected,
        );
      },
    );
  }
}

class _DeckTile extends StatelessWidget {
  const _DeckTile({required this.deck, required this.onTap});

  final FlashcardDeck deck;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pct = (deck.masteryProgress * 100).round();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CampusCard(
        child: ListTile(
          leading: const Icon(Icons.style_rounded, size: 28),
          title:
              Text(deck.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${deck.totalCards} بطاقة · $pct% مُتقن'),
          trailing: FilledButton.tonal(
            onPressed: onTap,
            child: const Text('مراجعة'),
          ),
        ),
      ),
    );
  }
}

// ── Deck Viewer ────────────────────────────────────────────────────────────

class _FlashcardDeckViewer extends ConsumerWidget {
  const _FlashcardDeckViewer({required this.deck});

  final FlashcardDeck deck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(flashcardDeckControllerProvider(deck));
    final controller =
        ref.read(flashcardDeckControllerProvider(deck).notifier);
    final card = state.current;
    final total = deck.cards.length;
    final current = state.currentIndex + 1;

    return Scaffold(
      appBar: AppBar(
        title: Text(deck.title),
        actions: [
          Text('$current/$total',
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          // Progress
          LinearProgressIndicator(value: current / total),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: GestureDetector(
                onTap: controller.flip,
                child: _FlipCard(card: card, isFlipped: state.isFlipped),
              ),
            ),
          ),

          // Mastery buttons
          if (state.isFlipped)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          controller.markMastery(FlashcardMastery.learning),
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('مجدداً'),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: CampusColors.warning),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () =>
                          controller.markMastery(FlashcardMastery.mastered),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('أتقنتها'),
                      style: FilledButton.styleFrom(
                          backgroundColor: CampusColors.success),
                    ),
                  ),
                ],
              ),
            ),

          // Navigation
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  IconButton.outlined(
                    onPressed: state.currentIndex > 0
                        ? controller.previous
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                    tooltip: 'السابق',
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        state.isFlipped ? 'اضغط للعرض الأمامي' : 'اضغط للكشف',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    onPressed:
                        !state.isLast ? controller.next : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    tooltip: 'التالي',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlipCard extends StatefulWidget {
  const _FlipCard({required this.card, required this.isFlipped});

  final Flashcard card;
  final bool isFlipped;

  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _anim = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void didUpdateWidget(_FlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFlipped != oldWidget.isFlipped) {
      if (widget.isFlipped) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final angle = _anim.value * math.pi;
        final isFront = _anim.value < 0.5;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(angle),
          child: isFront
              ? _CardFace(
                  text: widget.card.front,
                  hint: widget.card.hint,
                  label: 'السؤال / المصطلح',
                  color: CampusColors.electricPurple,
                )
              : Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()..rotateY(math.pi),
                  child: _CardFace(
                    text: widget.card.back,
                    label: 'الإجابة / التعريف',
                    color: const Color(0xFF059669),
                    sourcePage: widget.card.sourcePage,
                  ),
                ),
        );
      },
    );
  }
}

class _CardFace extends StatelessWidget {
  const _CardFace({
    required this.text,
    required this.label,
    required this.color,
    this.hint,
    this.sourcePage,
  });

  final String text;
  final String label;
  final Color color;
  final String? hint;
  final int? sourcePage;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withOpacity(0.15), color.withOpacity(0.05)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4), width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: color, letterSpacing: 1)),
          const SizedBox(height: 20),
          Text(
            text,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w600, height: 1.5),
            textAlign: TextAlign.center,
          ),
          if (hint != null) ...[
            const SizedBox(height: 16),
            Text(
              '💡 $hint',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          if (sourcePage != null) ...[
            const SizedBox(height: 10),
            Text('📄 ص $sourcePage',
                style: Theme.of(context).textTheme.labelSmall),
          ],
        ],
      ),
    );
  }
}
