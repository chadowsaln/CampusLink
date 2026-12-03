import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import '../providers/session_controller.dart';
import '../providers/upload_controller.dart';
import '../widgets/citation_chip.dart';
import '../widgets/quota_meter_widget.dart';
import '../../domain/entities/ai_document.dart';
import '../../domain/entities/ai_session.dart';

enum _SummaryMode { summarize, explain }

/// Screen for summarizing a document or explaining a concept,
/// with Markdown rendering and page-number citation chips.
class SummaryAndExplainScreen extends ConsumerStatefulWidget {
  const SummaryAndExplainScreen({super.key});

  @override
  ConsumerState<SummaryAndExplainScreen> createState() =>
      _SummaryAndExplainScreenState();
}

class _SummaryAndExplainScreenState
    extends ConsumerState<SummaryAndExplainScreen> {
  _SummaryMode _mode = _SummaryMode.summarize;
  String? _selectedDocumentId;
  String _detailLevel = 'standard';
  String _language = 'ar';

  final _topicController = TextEditingController();

  @override
  void dispose() {
    _topicController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isOnline =
        ref.watch(connectivityStatusProvider).valueOrNull == ConnectivityStatus.online;
    final summarizeState = ref.watch(summarizeControllerProvider);
    final explainState = ref.watch(explainControllerProvider);

    final currentState =
        _mode == _SummaryMode.summarize ? summarizeState : explainState;

    return Scaffold(
      appBar: AppBar(
        title: const Text('الملخصات والشرح'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: _ModeToggle(
            mode: _mode,
            onChanged: (m) => setState(() => _mode = m),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const QuotaMeterWidget(),
                const SizedBox(height: 16),

                // Document selector
                _DocumentSelector(
                  selectedId: _selectedDocumentId,
                  onSelected: (id) =>
                      setState(() => _selectedDocumentId = id),
                ),
                const SizedBox(height: 12),

                // Mode-specific options
                if (_mode == _SummaryMode.summarize)
                  _DetailLevelPicker(
                    value: _detailLevel,
                    onChanged: (v) => setState(() => _detailLevel = v),
                  )
                else
                  TextField(
                    controller: _topicController,
                    decoration: const InputDecoration(
                      labelText: 'الموضوع أو المفهوم',
                      hintText: 'مثال: قانون أوم، مشتقات الدوال المثلثية…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                const SizedBox(height: 12),

                // Language picker
                _LanguagePicker(
                  value: _language,
                  onChanged: (v) => setState(() => _language = v),
                ),
                const SizedBox(height: 20),

                // Result area
                if (currentState is AiRequestLoading)
                  const Center(child: CircularProgressIndicator()),

                if (currentState is AiRequestFailure)
                  _ErrorCard(message: (currentState).message),

                if (currentState is AiRequestSuccess)
                  _ResultCard(session: (currentState).session),
              ],
            ),
          ),
          _ActionBar(
            isOnline: isOnline,
            isLoading: currentState is AiRequestLoading,
            onPressed: () => _submit(context),
          ),
        ],
      ),
    );
  }

  Future<void> _submit(BuildContext context) async {
    if (_mode == _SummaryMode.summarize) {
      if (_selectedDocumentId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اختر ملفاً أولاً')),
        );
        return;
      }
      await ref.read(summarizeControllerProvider.notifier).summarize(
            documentId: _selectedDocumentId!,
            language: _language,
            detailLevel: _detailLevel,
          );
    } else {
      final topic = _topicController.text.trim();
      if (topic.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أدخل الموضوع أولاً')),
        );
        return;
      }
      await ref.read(explainControllerProvider.notifier).explain(
            topic: topic,
            documentIds: _selectedDocumentId != null
                ? [_selectedDocumentId!]
                : [],
            language: _language,
          );
    }
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onChanged});

  final _SummaryMode mode;
  final void Function(_SummaryMode) onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: SegmentedButton<_SummaryMode>(
        segments: const [
          ButtonSegment(
            value: _SummaryMode.summarize,
            label: Text('تلخيص'),
            icon: Icon(Icons.summarize_rounded, size: 16),
          ),
          ButtonSegment(
            value: _SummaryMode.explain,
            label: Text('شرح مفهوم'),
            icon: Icon(Icons.lightbulb_outline_rounded, size: 16),
          ),
        ],
        selected: {mode},
        onSelectionChanged: (s) => onChanged(s.first),
      ),
    );
  }
}

class _DocumentSelector extends ConsumerWidget {
  const _DocumentSelector({required this.selectedId, required this.onSelected});

  final String? selectedId;
  final void Function(String?) onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docsAsync = ref.watch(documentsListProvider);

    return docsAsync.when(
      loading: () => const CampusLoadingSkeleton(itemCount: 1, itemHeight: 56),
      error: (_, __) => const SizedBox.shrink(),
      data: (docs) {
        final readyDocs =
            docs.where((d) => d.status == DocumentStatus.ready).toList();
        return DropdownButtonFormField<String>(
          value: selectedId,
          decoration: const InputDecoration(
            labelText: 'الملف الدراسي',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.picture_as_pdf_rounded),
          ),
          hint: const Text('اختر ملفاً…'),
          items: readyDocs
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

class _DetailLevelPicker extends StatelessWidget {
  const _DetailLevelPicker({required this.value, required this.onChanged});

  final String value;
  final void Function(String) onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: const InputDecoration(
        labelText: 'مستوى التفصيل',
        border: OutlineInputBorder(),
      ),
      items: const [
        DropdownMenuItem(value: 'brief', child: Text('موجز سريع')),
        DropdownMenuItem(value: 'standard', child: Text('قياسي')),
        DropdownMenuItem(value: 'deep', child: Text('تفصيلي شامل')),
      ],
      onChanged: (v) => onChanged(v ?? 'standard'),
    );
  }
}

class _LanguagePicker extends StatelessWidget {
  const _LanguagePicker({required this.value, required this.onChanged});

  final String value;
  final void Function(String) onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: const InputDecoration(
        labelText: 'لغة الإجابة',
        border: OutlineInputBorder(),
      ),
      items: const [
        DropdownMenuItem(value: 'ar', child: Text('العربية')),
        DropdownMenuItem(value: 'en', child: Text('English')),
      ],
      onChanged: (v) => onChanged(v ?? 'ar'),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.session});

  final AiSession session;

  @override
  Widget build(BuildContext context) {
    final messages =
        session.messages.where((m) => m.isAssistant).toList();
    if (messages.isEmpty) return const SizedBox.shrink();

    final msg = messages.last;
    return CampusCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MarkdownBody(
              data: msg.content,
              styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)),
              selectable: true,
            ),
            if (msg.citations.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 8),
              const Text('المصادر:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              CitationRow(citations: msg.citations),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CampusColors.error.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CampusColors.error.withOpacity(0.35)),
      ),
      child: Text(message,
          style: TextStyle(color: CampusColors.error, fontSize: 13)),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.isOnline,
    required this.isLoading,
    required this.onPressed,
  });

  final bool isOnline;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: (!isOnline || isLoading) ? null : onPressed,
          icon: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.auto_awesome_rounded),
          label: Text(isLoading ? 'جاري التوليد…' : 'توليد'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48)),
        ),
      ),
    );
  }
}
