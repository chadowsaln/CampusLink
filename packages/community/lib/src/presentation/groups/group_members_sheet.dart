import 'dart:async';

import 'package:campuslink_community/src/domain/entities/study_group.dart';
import 'package:campuslink_community/src/presentation/l10n/community_strings.dart';
import 'package:campuslink_community/src/presentation/providers/community_providers.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bottom sheet displaying study group members with role badges (`admin`,
/// `moderator`, `member`) and admin/mod management controls.
class GroupMembersSheet extends ConsumerWidget {
  const GroupMembersSheet({required this.group, super.key});

  final StudyGroup group;

  static Future<void> show(BuildContext context, {required StudyGroup group}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => GroupMembersSheet(group: group),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = CommunityStrings.of(context);
    final session = ref.watch(communitySessionProvider);
    final membersAsync = ref.watch(groupMembersProvider(group.id));

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                s.groupMembersTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (group.inviteCode != null) ...<Widget>[
                const SizedBox(height: 6),
                Chip(
                  avatar: const Icon(Icons.key_outlined, size: 16),
                  label: Text('${s.inviteCodeLabel}: ${group.inviteCode}'),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: membersAsync.when(
                  loading: () => const CampusLoadingSkeleton(height: 120),
                  error: (err, _) => Text(err.toString()),
                  data: (members) {
                    final me = members
                        .where((m) => m.userId == session.userId)
                        .firstOrNull;
                    final canManageRoles = me?.role == GroupMemberRole.admin;
                    final canModerate = me?.role.canModerate ?? false;

                    return ListView.separated(
                      controller: scrollController,
                      itemCount: members.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final member = members[index];
                        final isSelf = member.userId == session.userId;
                        return CampusCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              CircleAvatar(
                                child: Text(
                                  (member.displayName ?? member.userId)
                                      .substring(0, 1)
                                      .toUpperCase(),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      member.displayName ?? member.userId,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Wrap(
                                      spacing: 6,
                                      children: <Widget>[
                                        Text(
                                          member.role.name.toUpperCase(),
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color:
                                                    CampusColors.electricPurple,
                                              ),
                                        ),
                                        if (member.isMuted)
                                          Text(
                                            s.mutedBadge,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: CampusColors.warning,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (!isSelf && canModerate)
                                PopupMenuButton<String>(
                                  onSelected: (action) => _handleAction(
                                    ref,
                                    session.userId,
                                    member,
                                    action,
                                  ),
                                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                                    if (canManageRoles &&
                                        member.role !=
                                            GroupMemberRole.moderator)
                                      PopupMenuItem<String>(
                                        value: 'promote_mod',
                                        child: Text(s.promoteModerator),
                                      ),
                                    if (canManageRoles &&
                                        member.role != GroupMemberRole.member)
                                      PopupMenuItem<String>(
                                        value: 'demote_member',
                                        child: Text(s.demoteMember),
                                      ),
                                    PopupMenuItem<String>(
                                      value: member.isMuted
                                          ? 'unmute'
                                          : 'mute_hour',
                                      child: Text(
                                        member.isMuted ? s.unmute : s.muteHour,
                                      ),
                                    ),
                                    PopupMenuItem<String>(
                                      value: 'remove',
                                      child: Text(s.remove),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _handleAction(
    WidgetRef ref,
    String actorId,
    GroupMember target,
    String action,
  ) {
    final repo = ref.read(studyGroupsRepositoryProvider);
    Future<void> task;
    switch (action) {
      case 'promote_mod':
        task = repo.updateMemberRole(
          groupId: group.id,
          actorId: actorId,
          targetUserId: target.userId,
          newRole: GroupMemberRole.moderator,
        );
      case 'demote_member':
        task = repo.updateMemberRole(
          groupId: group.id,
          actorId: actorId,
          targetUserId: target.userId,
          newRole: GroupMemberRole.member,
        );
      case 'mute_hour':
        task = repo.muteMember(
          groupId: group.id,
          actorId: actorId,
          targetUserId: target.userId,
          mutedUntil: DateTime.now().toUtc().add(const Duration(hours: 1)),
        );
      case 'unmute':
        task = repo.muteMember(
          groupId: group.id,
          actorId: actorId,
          targetUserId: target.userId,
          mutedUntil: null,
        );
      case 'remove':
        task = repo.removeMember(
          groupId: group.id,
          actorId: actorId,
          targetUserId: target.userId,
        );
      default:
        return;
    }
    unawaited(task.then((_) => ref.invalidate(groupMembersProvider(group.id))));
  }
}
