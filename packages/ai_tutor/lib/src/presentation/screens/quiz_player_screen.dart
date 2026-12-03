import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import '../providers/quiz_runner_controller.dart';
import '../providers/upload_controller.dart';
import '../../domain/entities/ai_document.dart';
import '../../domain/entities/quiz_payload.dart';

/// Full quiz experience: generation form → interactive player → result screen.
class QuizPlayerScreen extends ConsumerWidget {
  const QuizPlayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final genState = ref.watch(quizGenerateControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('الاختبار التفاعلي')),
      body: switch (genState) {
        QuizGenIdle() => const _QuizSetupView(),
        QuizGenLoading() => const Center(child: CircularProgressIndicator()),
        QuizGenFailure(:final message) => _QuizErrorView(message: message),
        QuizGenSuccess(:final quiz) => _QuizPlayerView(quiz: quiz),
      },
    );
  }
}

// ── Setup ─────────────────────────────────────────────────────────────────

class _QuizSetupView extends ConsumerStatefulWidget {
  const _QuizSetupView();

  @override
  ConsumerState<_QuizSetupView> createState() => _QuizSetupViewState();
}

class _QuizSetupViewState extends ConsumerState<_QuizSetupView> {
  String? _docId;
  int _questionCount = 10;
  QuizDifficulty _difficulty = QuizDifficulty.medium;
  String _language = 'ar';

  @override
  Widget build(BuildContext context) {
    final isOnline =
        ref.watch(connectivityStatusProvider).valueOrNull == ConnectivityStatus.online;
    final docsAsync = ref.watch(documentsListProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Document picker
        docsAsync.when(
          loading: () => const CampusLoadingSkeleton(itemCount: 1, itemHeight: 56),
          error: (_, __) => const SizedBox.shrink(),
          data: (docs) {
            final ready = docs
                .where((d) => d.status == DocumentStatus.ready)
                .toList();
            return DropdownButtonFormField<String>(
              value: _docId,
              decoration: const InputDecoration(
                labelText: 'الملف الدراسي',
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
              onChanged: (v) => setState(() => _docId = v),
            );
          },
        ),
        const SizedBox(height: 14),

        // Question count slider
        Text('عدد الأسئلة: $_questionCount'),
        Slider(
          value: _questionCount.toDouble(),
          min: 5,
          max: 30,
          divisions: 5,
          label: '$_questionCount',
          onChanged: (v) => setState(() => _questionCount = v.round()),
        ),
        const SizedBox(height: 8),

        // Difficulty
        DropdownButtonFormField<QuizDifficulty>(
          value: _difficulty,
          decoration: const InputDecoration(
            labelText: 'مستوى الصعوبة',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: QuizDifficulty.easy, child: Text('سهل')),
            DropdownMenuItem(value: QuizDifficulty.medium, child: Text('متوسط')),
            DropdownMenuItem(value: QuizDifficulty.hard, child: Text('صعب')),
          ],
          onChanged: (v) => setState(() => _difficulty = v ?? QuizDifficulty.medium),
        ),
        const SizedBox(height: 14),

        // Language
        DropdownButtonFormField<String>(
          value: _language,
          decoration: const InputDecoration(
            labelText: 'لغة الاختبار',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'ar', child: Text('العربية')),
            DropdownMenuItem(value: 'en', child: Text('English')),
          ],
          onChanged: (v) => setState(() => _language = v ?? 'ar'),
        ),
        const SizedBox(height: 24),

        FilledButton.icon(
          onPressed: (!isOnline || _docId == null)
              ? null
              : () => ref.read(quizGenerateControllerProvider.notifier).generate(
                    documentId: _docId!,
                    questionCount: _questionCount,
                    difficulty: _difficulty,
                    language: _language,
                  ),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('ابدأ الاختبار'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48)),
        ),

        // Offline cached quizzes
        const SizedBox(height: 24),
        const _CachedQuizzesList(),
      ],
    );
  }
}

// ── Cached quizzes ────────────────────────────────────────────────────────

class _CachedQuizzesList extends ConsumerWidget {
  const _CachedQuizzesList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quizzesAsync = ref.watch(cachedQuizzesProvider(null));

    return quizzesAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (quizzes) {
        if (quizzes.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('اختبارات سابقة',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ...quizzes.map((q) => _CachedQuizTile(quiz: q)),
          ],
        );
      },
    );
  }
}

class _CachedQuizTile extends ConsumerWidget {
  const _CachedQuizTile({required this.quiz});

  final QuizPayload quiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CampusCard(
        child: ListTile(
          leading: const Icon(Icons.quiz_outlined),
          title: Text(quiz.quizTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${quiz.questionCount} سؤال · ${quiz.difficulty.name}'),
          trailing: TextButton(
            onPressed: () {
              // Replace gen state with this cached quiz
              ref.read(quizGenerateControllerProvider.notifier);
              // Navigate by pushing the player widget directly
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => _StandaloneQuizPlayer(quiz: quiz),
            ));
          },
          child: const Text('إعادة'),
        ),
      ),
    ),
    );
  }
}

class _StandaloneQuizPlayer extends ConsumerWidget {
  const _StandaloneQuizPlayer({required this.quiz});

  final QuizPayload quiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(quiz.quizTitle)),
      body: _QuizPlayerView(quiz: quiz),
    );
  }
}

// ── Player ─────────────────────────────────────────────────────────────────

class _QuizPlayerView extends ConsumerWidget {
  const _QuizPlayerView({required this.quiz});

  final QuizPayload quiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(quizRunnerControllerProvider(quiz));

    if (state.isFinished) {
      return _QuizResultView(state: state, quiz: quiz, ref: ref);
    }

    final question = state.currentQuestion;
    final total = quiz.questionCount;
    final current = state.currentIndex + 1;

    return Column(
      children: [
        // Progress bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('السؤال $current من $total'),
                  Text('${((current / total) * 100).round()}%'),
                ],
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: current / total),
            ],
          ),
        ),

        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Question card
              CampusCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (question.sourcePage != null)
                        Text('صفحة ${question.sourcePage}',
                            style: Theme.of(context).textTheme.labelSmall),
                      const SizedBox(height: 8),
                      Text(
                        question.question,
                        style: Theme.of(context)
                            .textTheme
                            .bodyLarge
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Options
              ...question.options.asMap().entries.map(
                    (e) => _OptionTile(
                      index: e.key,
                      text: e.value,
                      state: state,
                      onTap: () => ref
                          .read(quizRunnerControllerProvider(quiz).notifier)
                          .selectAnswer(e.key),
                    ),
                  ),

              // Explanation
              if (state.showExplanation && state.hasAnswer)
                _ExplanationCard(
                  explanation: question.explanation,
                  isCorrect: state.isCurrentCorrect,
                ),
            ],
          ),
        ),

        // Next button
        if (state.hasAnswer)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton(
                onPressed: () => ref
                    .read(quizRunnerControllerProvider(quiz).notifier)
                    .nextQuestion(),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
                child: Text(state.currentIndex + 1 < total
                    ? 'السؤال التالي'
                    : 'عرض النتيجة'),
              ),
            ),
          ),
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.index,
    required this.text,
    required this.state,
    required this.onTap,
  });

  final int index;
  final String text;
  final QuizRunnerState state;
  final VoidCallback onTap;

  Color? _bgColor(BuildContext context) {
    if (!state.hasAnswer) return null;
    if (index == state.currentQuestion.correctIndex) {
      return CampusColors.success.withOpacity(0.15);
    }
    if (index == state.currentAnswer) {
      return CampusColors.error.withOpacity(0.12);
    }
    return null;
  }

  Color? _borderColor() {
    if (!state.hasAnswer) return null;
    if (index == state.currentQuestion.correctIndex) return CampusColors.success;
    if (index == state.currentAnswer) return CampusColors.error;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final letters = ['أ', 'ب', 'ج', 'د', 'هـ'];
    final letter = index < letters.length ? letters[index] : '${index + 1}';

    return GestureDetector(
      onTap: state.hasAnswer ? null : onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _bgColor(context) ??
              Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _borderColor() ??
                Theme.of(context).colorScheme.outline.withOpacity(0.3),
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: Theme.of(context)
                  .colorScheme
                  .primaryContainer,
              child: Text(letter,
                  style: const TextStyle(fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
            if (state.hasAnswer)
              Icon(
                index == state.currentQuestion.correctIndex
                    ? Icons.check_circle_rounded
                    : (index == state.currentAnswer
                        ? Icons.cancel_rounded
                        : null),
                color: index == state.currentQuestion.correctIndex
                    ? CampusColors.success
                    : CampusColors.error,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

class _ExplanationCard extends StatelessWidget {
  const _ExplanationCard({
    required this.explanation,
    required this.isCorrect,
  });

  final String explanation;
  final bool isCorrect;

  @override
  Widget build(BuildContext context) {
    final color = isCorrect ? CampusColors.success : CampusColors.warning;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isCorrect
                ? Icons.check_circle_outline_rounded
                : Icons.info_outline_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              explanation,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Result ─────────────────────────────────────────────────────────────────

class _QuizResultView extends StatelessWidget {
  const _QuizResultView({
    required this.state,
    required this.quiz,
    required this.ref,
  });

  final QuizRunnerState state;
  final QuizPayload quiz;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final score = state.score;
    final total = quiz.questionCount;
    final pct = (state.percentage * 100).round();

    final (emoji, label) = switch (pct) {
      >= 90 => ('🏆', 'ممتاز!'),
      >= 70 => ('👏', 'جيد جداً'),
      >= 50 => ('💪', 'جيد، واصل'),
      _ => ('📚', 'تحتاج مزيداً من المراجعة'),
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 72)),
            const SizedBox(height: 12),
            Text(label,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('$score / $total ($pct%)',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: () => ref
                  .read(quizRunnerControllerProvider(quiz).notifier)
                  .restart(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة الاختبار'),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('العودة'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuizErrorView extends ConsumerWidget {
  const _QuizErrorView({required this.message});

  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded,
                size: 48, color: CampusColors.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () =>
                  ref.read(quizGenerateControllerProvider.notifier).reset(),
              child: const Text('حاول مجدداً'),
            ),
          ],
        ),
      ),
    );
  }
}
