import 'dart:async';

import 'package:campuslink_community/src/domain/entities/chat_message.dart';
import 'package:campuslink_community/src/domain/entities/content_report.dart';
import 'package:campuslink_community/src/domain/entities/study_group.dart';
import 'package:campuslink_community/src/presentation/groups/group_members_sheet.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/moderation/report_content_dialog.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Live group chat backed by Drift `LocalCachedMessages` for full offline
/// history reading; sending new messages requires connectivity and clearly
/// signals offline status.
class GroupChatScreen extends ConsumerStatefulWidget {
  const GroupChatScreen({required this.group, super.key});

  final StudyGroup group;

  @override
  ConsumerState<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends ConsumerState<GroupChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // Pull latest remote messages into local Drift cache on open
    unawaited(
      ref
          .read(studyGroupsRepositoryProvider)
          .syncMessages(widget.group.effectiveConversationId),
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = CommunityStrings.of(context);
    final session = ref.watch(communitySessionProvider);
    final isOnline = ref.watch(communityIsOnlineProvider);
    final messagesAsync = ref.watch(
      chatMessagesProvider(widget.group.effectiveConversationId),
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.group.name),
            if (widget.group.courseName != null)
              Text(
                widget.group.courseName!,
                style: Theme.of(context).textTheme.labelSmall,
              ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: s.members,
            icon: const Icon(Icons.group_outlined),
            onPressed: () =>
                unawaited(GroupMembersSheet.show(context, group: widget.group)),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (!isOnline)
            Container(
              width: double.infinity,
              color: CampusColors.warning.withValues(alpha: 0.16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.wifi_off_rounded,
                    size: 18,
                    color: CampusColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.chatOfflineBanner,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: messagesAsync.when(
              loading: () => ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: 5,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) =>
                    const CampusLoadingSkeleton(height: 54, borderRadius: 14),
              ),
              error: (err, _) => CampusEmptyState(
                icon: Icons.error_outline,
                title: widget.group.name,
                message: err.toString(),
              ),
              data: (messages) {
                if (messages.isEmpty) {
                  return CampusEmptyState(
                    icon: Icons.chat_bubble_outline,
                    title: widget.group.name,
                    message: s.messageHint,
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final isMine = msg.senderId == session.userId;
                    return _MessageBubble(
                      message: msg,
                      isMine: isMine,
                      onReport: isOnline
                          ? () => unawaited(
                              ReportContentDialog.show(
                                context,
                                targetType: ReportTargetType.message,
                                targetId: msg.id,
                              ),
                            )
                          : null,
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: CampusTextField(
                      controller: _messageController,
                      hint: isOnline ? s.messageHint : s.offlineSendDisabled,
                      enabled: isOnline && !_sending,
                      onSubmitted: (_) => _send(isOnline),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const ValueKey<String>('group-chat-send-button'),
                    onPressed: (isOnline && !_sending)
                        ? () => _send(isOnline)
                        : null,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _send(bool isOnline) async {
    final text = _messageController.text.trim();
    if (text.isEmpty) {
      return;
    }
    setState(() => _sending = true);
    final session = ref.read(communitySessionProvider);
    final result = await ref
        .read(studyGroupsRepositoryProvider)
        .sendMessage(
          conversationId: widget.group.effectiveConversationId,
          senderId: session.userId,
          senderName: session.displayName,
          content: text,
          isOnline: isOnline,
        );
    if (!mounted) {
      return;
    }
    setState(() => _sending = false);
    result.fold(
      (_) => _messageController.clear(),
      (failure) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.userMessage))),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isMine,
    this.onReport,
  });

  final ChatMessage message;
  final bool isMine;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timeStr = DateFormat.jm().format(message.createdAt.toLocal());

    return Align(
      alignment: isMine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: CampusCard(
          color: isMine
              ? theme.colorScheme.primary.withValues(alpha: 0.16)
              : theme.colorScheme.surface,
          borderColor: isMine
              ? theme.colorScheme.primary.withValues(alpha: 0.45)
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      message.senderName ?? message.senderId,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  Text(timeStr, style: theme.textTheme.labelSmall),
                  if (!isMine && onReport != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 16,
                      onPressed: onReport,
                      icon: const Icon(Icons.flag_outlined),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(message.content, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}
