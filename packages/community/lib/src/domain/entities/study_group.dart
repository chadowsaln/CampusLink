import 'package:meta/meta.dart';

enum GroupMemberRole {
  admin,
  moderator,
  member;

  static GroupMemberRole fromString(String? raw) {
    return switch (raw) {
      'admin' => GroupMemberRole.admin,
      'moderator' => GroupMemberRole.moderator,
      _ => GroupMemberRole.member,
    };
  }

  bool get canModerate =>
      this == GroupMemberRole.admin || this == GroupMemberRole.moderator;
}

@immutable
class StudyGroup {
  const StudyGroup({
    required this.id,
    required this.universityId,
    required this.createdBy,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.facultyId,
    this.courseId,
    this.courseName,
    this.description,
    this.avatarUrl,
    this.isPrivate = false,
    this.inviteCode,
    this.maxMembers = 100,
    this.memberCount = 1,
    this.conversationId,
    this.isDeleted = false,
  });

  final String id;
  final String universityId;
  final String? facultyId;
  final String? courseId;
  final String? courseName;
  final String createdBy;
  final String name;
  final String? description;
  final String? avatarUrl;
  final bool isPrivate;
  final String? inviteCode;
  final int maxMembers;
  final int memberCount;
  final String? conversationId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  String get effectiveConversationId => conversationId ?? 'group_$id';

  StudyGroup copyWith({
    String? name,
    String? description,
    bool? isPrivate,
    String? inviteCode,
    int? memberCount,
    DateTime? updatedAt,
  }) {
    return StudyGroup(
      id: id,
      universityId: universityId,
      facultyId: facultyId,
      courseId: courseId,
      courseName: courseName,
      createdBy: createdBy,
      name: name ?? this.name,
      description: description ?? this.description,
      avatarUrl: avatarUrl,
      isPrivate: isPrivate ?? this.isPrivate,
      inviteCode: inviteCode ?? this.inviteCode,
      maxMembers: maxMembers,
      memberCount: memberCount ?? this.memberCount,
      conversationId: conversationId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted,
    );
  }

  factory StudyGroup.fromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?) ?? '';
    return StudyGroup(
      id: id,
      universityId: (json['university_id'] as String?) ?? '',
      facultyId: json['faculty_id'] as String?,
      courseId: json['course_id'] as String?,
      courseName: json['course_name'] as String?,
      createdBy: (json['created_by'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: json['description'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      isPrivate: (json['is_private'] as bool?) ?? false,
      inviteCode: json['invite_code'] as String?,
      maxMembers: (json['max_members'] as num?)?.toInt() ?? 100,
      memberCount: (json['member_count'] as num?)?.toInt() ?? 1,
      conversationId: (json['conversation_id'] as String?) ?? 'group_$id',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse((json['updated_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      isDeleted: (json['is_deleted'] as bool?) ?? false,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'university_id': universityId,
    'faculty_id': facultyId,
    'course_id': courseId,
    'course_name': courseName,
    'created_by': createdBy,
    'name': name,
    'description': description,
    'avatar_url': avatarUrl,
    'is_private': isPrivate,
    'invite_code': inviteCode,
    'max_members': maxMembers,
    'member_count': memberCount,
    'conversation_id': effectiveConversationId,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_deleted': isDeleted,
  };
}

@immutable
class GroupMember {
  const GroupMember({
    required this.id,
    required this.groupId,
    required this.userId,
    required this.role,
    required this.joinedAt,
    this.displayName,
    this.mutedUntil,
  });

  final String id;
  final String groupId;
  final String userId;
  final String? displayName;
  final GroupMemberRole role;
  final DateTime joinedAt;
  final DateTime? mutedUntil;

  bool get isMuted =>
      mutedUntil != null && mutedUntil!.isAfter(DateTime.now().toUtc());

  GroupMember copyWith({
    GroupMemberRole? role,
    DateTime? mutedUntil,
    bool clearMutedUntil = false,
  }) {
    return GroupMember(
      id: id,
      groupId: groupId,
      userId: userId,
      displayName: displayName,
      role: role ?? this.role,
      joinedAt: joinedAt,
      mutedUntil: clearMutedUntil ? null : (mutedUntil ?? this.mutedUntil),
    );
  }

  factory GroupMember.fromJson(Map<String, Object?> json) {
    return GroupMember(
      id: (json['id'] as String?) ?? '',
      groupId: (json['group_id'] as String?) ?? '',
      userId: (json['user_id'] as String?) ?? '',
      displayName: json['display_name'] as String?,
      role: GroupMemberRole.fromString(json['role'] as String?),
      joinedAt:
          DateTime.tryParse((json['joined_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      mutedUntil: DateTime.tryParse(
        (json['muted_until'] as String?) ?? '',
      )?.toUtc(),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'group_id': groupId,
    'user_id': userId,
    'display_name': displayName,
    'role': role.name,
    'joined_at': joinedAt.toUtc().toIso8601String(),
    'muted_until': mutedUntil?.toUtc().toIso8601String(),
  };
}
