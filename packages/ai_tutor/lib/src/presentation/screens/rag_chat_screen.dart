import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/session_controller.dart';
import '../providers/ai_tutor_providers.dart';
import '../providers/upload_controller.dart';
import '../widgets/citation_chip.dart';
import '../widgets/quota_meter_widget.dart';
import '../../domain/entities/ai_document.dart';
import '../../domain/entities/ai_session.dart';

/// RAG chat interface for asking questions about uploaded documents.
class RagChatScreen extends ConsumerStatefulWidget {
  const RagChatScreen({super.key, this.sessionId});

  /// If provided, resumes an existing session.
  final String? sessionId;

  @override
  ConsumerState<RagChatScreen> createState() => _RagChatScreenState();
}

class _RagChatScreenState extends ConsumerState<RagChatScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final List<String> _selectedDocIds = [];
  String? _activeSessionId;
  bool _isSending = false;
  final List<_ChatBubbleData> _bubbles = [];

  @override
  void initState() {
    super.initState();
    _activeSessionId = widget.sessionId;
    if (_activeSessionId != null) {
      _loadExistingSession();
    }
  }

  Future<void> _loadExistingSession() async {
    final session =
        await ref.read(aiTutorRepositoryProvider).getChatSession(_activeSessionId!);
    setState(() {
      _bubbles.addAll(session.messages.map((m) => _ChatBubbleData(
            role: m.role,
            content: m.content,
            citations: m.citations,
          )));
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isOnline =
        ref.watch(connectivityStatusProvider).valueOrNull == ConnectivityStatus.online;

    return Scaffold(
      appBar: AppBar(
        title: const Text('محادثة مع الملفات'),
        actions: [
          IconButton(
            icon: const Icon(Icons.attach_file_rounded),
            tooltip: 'إرفاق ملفات',
            onPressed: () => _showDocPicker(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // Quota meter
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: const QuotaMeterWidget(),
          ),

          // Selected docs chips
          if (_selectedDocIds.isNotEmpty)
            _SelectedDocsBar(docIds: _selectedDocIds,
                onRemove: (id) => setState(() => _selectedDocIds.remove(id))),

          // Offline notice
          if (!isOnline)
            Container(
              margin: const EdgeInsets.all(8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: CampusColors.warning.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: CampusColors.warning.withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.wifi_off_rounded,
                      size: 16, color: CampusColors.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'أنت غير متصل. لا يمكن إرسال رسائل جديدة.',
                      style: TextStyle(color: CampusColors.warning, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),

          // Messages
          Expanded(
            child: _bubbles.isEmpty
                ? _EmptyChatHint(
                    hasDocuments: _selectedDocIds.isNotEmpty,
                    onAttach: () => _showDocPicker(context),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: _bubbles.length,
                    itemBuilder: (_, i) => _ChatBubble(data: _bubbles[i]),
                  ),
          ),

          // Input bar
          _InputBar(
            controller: _inputController,
            isSending: _isSending,
            isOnline: isOnline,
            onSend: _send,
          ),
        ],
      ),
    );
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
      _bubbles.add(_ChatBubbleData(role: 'user', content: text));
      _inputController.clear();
    });
    _scrollToBottom();

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id ?? '';
      final assistantMsg =
          await ref.read(aiTutorRepositoryProvider).sendChatMessage(
                message: text,
                documentIds: _selectedDocIds,
                sessionId: _activeSessionId,
                language: 'ar',
              );

      setState(() {
        _activeSessionId = assistantMsg.sessionId;
        _bubbles.add(_ChatBubbleData(
          role: 'assistant',
          content: assistantMsg.content,
          citations: assistantMsg.citations,
        ));
      });
    } catch (e) {
      setState(() {
        _bubbles.add(_ChatBubbleData(
          role: 'assistant',
          content: '⚠️ حدث خطأ: ${e.toString()}',
        ));
      });
    } finally {
      setState(() => _isSending = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _showDocPicker(BuildContext context) async {
    final docsAsync = ref.read(documentsListProvider);
    final docs = docsAsync.valueOrNull
            ?.where((d) => d.status == DocumentStatus.ready)
            .toList() ??
        [];
    if (!context.mounted) return;

    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _DocPickerSheet(
        docs: docs,
        selectedIds: _selectedDocIds,
        onToggle: (id) => setState(() {
          if (_selectedDocIds.contains(id)) {
            _selectedDocIds.remove(id);
          } else {
            _selectedDocIds.add(id);
          }
        }),
      ),
    );
  }
}

// ── Chat bubble ────────────────────────────────────────────────────────────

class _ChatBubbleData {
  _ChatBubbleData({
    required this.role,
    required this.content,
    this.citations = const [],
  });

  final String role;
  final String content;
  final List<Citation> citations;
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.data});

  final _ChatBubbleData data;

  @override
  Widget build(BuildContext context) {
    final isUser = data.role == 'user';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: CampusColors.electricPurple.withOpacity(0.15),
              child: Icon(Icons.auto_awesome_rounded,
                  size: 16, color: CampusColors.electricPurple),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isUser
                    ? CampusColors.electricPurple
                    : Theme.of(context).colorScheme.surfaceVariant,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  isUser
                      ? Text(data.content,
                          style: const TextStyle(
                              color: Colors.white, height: 1.5))
                      : MarkdownBody(
                          data: data.content,
                          styleSheet:
                              MarkdownStyleSheet.fromTheme(Theme.of(context)),
                          selectable: true,
                        ),
                  if (data.citations.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    CitationRow(citations: data.citations),
                  ],
                ],
              ),
            ),
          ),
          if (isUser) const SizedBox(width: 8),
        ],
      ),
    );
  }
}

// ── Helpers ────────────────────────────────────────────────────────────────

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.isSending,
    required this.isOnline,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final bool isOnline;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: isOnline && !isSending,
                maxLines: null,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: isOnline
                      ? 'اسأل عن محتوى ملفاتك…'
                      : 'المحادثة تتطلب اتصالاً',
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(24)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                ),
                onSubmitted: (_) => onSend(),
              ),
            ),
            const SizedBox(width: 8),
            isSending
                ? const SizedBox(
                    width: 44,
                    height: 44,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : IconButton.filled(
                    onPressed: (isOnline && !isSending) ? onSend : null,
                    icon: const Icon(Icons.send_rounded),
                  ),
          ],
        ),
      ),
    );
  }
}

class _SelectedDocsBar extends ConsumerWidget {
  const _SelectedDocsBar(
      {required this.docIds, required this.onRemove});

  final List<String> docIds;
  final void Function(String) onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docsAsync = ref.watch(documentsListProvider);
    final docs = docsAsync.valueOrNull ?? [];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: docIds.map((id) {
          final doc = docs.firstWhere((d) => d.id == id,
              orElse: () => throw StateError(''));
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Chip(
              label: Text(doc.fileName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11)),
              avatar: const Icon(Icons.picture_as_pdf_rounded, size: 14),
              onDeleted: () => onRemove(id),
              deleteIconColor: CampusColors.error,
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _EmptyChatHint extends StatelessWidget {
  const _EmptyChatHint(
      {required this.hasDocuments, required this.onAttach});

  final bool hasDocuments;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('💬', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 16),
            Text(
              hasDocuments
                  ? 'ابدأ بطرح سؤال عن ملفاتك'
                  : 'أرفق ملفاً دراسياً أولاً لبدء المحادثة',
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            if (!hasDocuments) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onAttach,
                icon: const Icon(Icons.attach_file_rounded),
                label: const Text('إرفاق ملف'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DocPickerSheet extends StatefulWidget {
  const _DocPickerSheet({
    required this.docs,
    required this.selectedIds,
    required this.onToggle,
  });

  final List<AiDocument> docs;
  final List<String> selectedIds;
  final void Function(String) onToggle;

  @override
  State<_DocPickerSheet> createState() => _DocPickerSheetState();
}

class _DocPickerSheetState extends State<_DocPickerSheet> {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('اختر الملفات للمحادثة',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ...widget.docs.map((d) => CheckboxListTile(
                value: widget.selectedIds.contains(d.id),
                title: Text(d.fileName,
                    overflow: TextOverflow.ellipsis),
                secondary: const Icon(Icons.picture_as_pdf_rounded),
                onChanged: (_) {
                  widget.onToggle(d.id);
                  setState(() {});
                },
              )),
          if (widget.docs.isEmpty)
            const Text('لا توجد ملفات جاهزة. ارفع ملفاً أولاً.'),
        ],
      ),
    );
  }
}
