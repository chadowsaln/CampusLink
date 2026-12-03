import 'package:meta/meta.dart';

enum AnnouncementPriority {
  normal,
  important,
  urgent;

  static AnnouncementPriority fromString(String? raw) {
    return switch (raw) {
      'important' => AnnouncementPriority.important,
      'urgent' => AnnouncementPriority.urgent,
      _ => AnnouncementPriority.normal,
    };
  }
}

@immutable
class Announcement {
  const Announcement({
    required this.id,
    required this.universityId,
    required this.authorId,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.facultyId,
    this.priority = AnnouncementPriority.normal,
    this.expiresAt,
    this.isPinned = false,
    this.isDeleted = false,
  });

  final String id;
  final String universityId;
  final String? facultyId;
  final String authorId;
  final String title;
  final String body;
  final AnnouncementPriority priority;
  final DateTime? expiresAt;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now().toUtc());

  factory Announcement.fromJson(Map<String, Object?> json) {
    final now = DateTime.now().toUtc();
    return Announcement(
      id: (json['id'] as String?) ?? '',
      universityId: (json['university_id'] as String?) ?? '',
      facultyId: json['faculty_id'] as String?,
      authorId: (json['author_id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      priority: AnnouncementPriority.fromString(json['priority'] as String?),
      expiresAt: DateTime.tryParse(
        (json['expires_at'] as String?) ?? '',
      )?.toUtc(),
      isPinned: (json['is_pinned'] as bool?) ?? false,
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '')?.toUtc() ??
          now,
      updatedAt:
          DateTime.tryParse((json['updated_at'] as String?) ?? '')?.toUtc() ??
          now,
      isDeleted: (json['is_deleted'] as bool?) ?? false,
    );
  }
}
