import 'dart:async';

import 'package:campuslink_community/src/domain/entities/study_group.dart';
import 'package:campuslink_community/src/presentation/groups/group_chat_screen.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// University-isolated Study Groups directory with public/private group creation
/// and private invite-code joining.
class StudyGroupsListScreen extends ConsumerWidget {
  const StudyGroupsListScreen({this.onOpenGroup, super.key});

  final void Function(StudyGroup group)? onOpenGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = CommunityStrings.of(context);
    final groupsAsync = ref.watch(studyGroupsProvider);
    final isOnline = ref.watch(communityIsOnlineProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.studyGroupsTitle),
        actions: <Widget>[
          TextButton.icon(
            onPressed: isOnline
                ? () => _showJoinByCodeDialog(context, ref, s)
                : null,
            icon: const Icon(Icons.vpn_key_outlined),
            label: Text(s.joinWithCode),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isOnline
            ? () => _showCreateGroupDialog(context, ref, s)
            : null,
        icon: const Icon(Icons.group_add_outlined),
        label: Text(s.createGroup),
      ),
      body: groupsAsync.when(
        loading: () => ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: 4,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) =>
              const CampusLoadingSkeleton(height: 92, borderRadius: 16),
        ),
        error: (err, _) => CampusEmptyState(
          icon: Icons.error_outline,
          title: s.studyGroupsTitle,
          message: err.toString(),
        ),
        data: (groups) {
          if (groups.isEmpty) {
            return CampusEmptyState(
              icon: Icons.groups_outlined,
              title: s.emptyGroupsTitle,
              message: s.emptyGroupsMessage,
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: groups.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final group = groups[index];
              return CampusCard(
                onTap: () => _openGroup(context, group),
                child: Row(
                  children: <Widget>[
                    CircleAvatar(
                      backgroundColor: CampusColors.electricPurple.withValues(
                        alpha: 0.16,
                      ),
                      child: Icon(
                        group.isPrivate ? Icons.lock_outline : Icons.groups,
                        color: CampusColors.electricPurple,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            group.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (group.description != null) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(
                              group.description!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            '${group.memberCount} ${s.members}'
                            '${group.courseName != null ? ' · ${group.courseName}' : ''}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _openGroup(BuildContext context, StudyGroup group) {
    if (onOpenGroup != null) {
      onOpenGroup!(group);
    } else {
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => GroupChatScreen(group: group),
          ),
        ),
      );
    }
  }

  Future<void> _showJoinByCodeDialog(
    BuildContext context,
    WidgetRef ref,
    CommunityStrings s,
  ) async {
    final codeCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.joinWithCode),
        content: CampusTextField(
          controller: codeCtrl,
          label: s.inviteCodeLabel,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.join),
          ),
        ],
      ),
    );

    if (confirmed == true && codeCtrl.text.trim().isNotEmpty) {
      final session = ref.read(communitySessionProvider);
      final result = await ref
          .read(studyGroupsRepositoryProvider)
          .joinByInviteCode(
            universityId: session.universityId,
            inviteCode: codeCtrl.text.trim(),
            userId: session.userId,
            displayName: session.displayName,
          );
      if (context.mounted) {
        result.fold(
          (group) {
            ref.invalidate(studyGroupsProvider);
            _openGroup(context, group);
          },
          (failure) => ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(failure.userMessage))),
        );
      }
    }
    codeCtrl.dispose();
  }

  Future<void> _showCreateGroupDialog(
    BuildContext context,
    WidgetRef ref,
    CommunityStrings s,
  ) async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    var isPrivate = false;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setState) => AlertDialog(
          title: Text(s.createGroup),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                CampusTextField(controller: nameCtrl, label: s.groupNameLabel),
                const SizedBox(height: 10),
                CampusTextField(
                  controller: descCtrl,
                  label: s.descriptionLabel,
                  maxLines: 2,
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isPrivate,
                  title: Text(s.privateGroupLabel),
                  onChanged: (v) => setState(() => isPrivate = v),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(s.createGroup),
            ),
          ],
        ),
      ),
    );

    if (created == true && nameCtrl.text.trim().isNotEmpty) {
      final session = ref.read(communitySessionProvider);
      final result = await ref
          .read(studyGroupsRepositoryProvider)
          .createGroup(
            universityId: session.universityId,
            creatorId: session.userId,
            creatorName: session.displayName,
            name: nameCtrl.text.trim(),
            description: descCtrl.text.trim().isEmpty
                ? null
                : descCtrl.text.trim(),
            isPrivate: isPrivate,
          );
      if (context.mounted) {
        result.fold(
          (group) {
            ref.invalidate(studyGroupsProvider);
            _openGroup(context, group);
          },
          (failure) => ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(failure.userMessage))),
        );
      }
    }
    nameCtrl.dispose();
    descCtrl.dispose();
  }
}
