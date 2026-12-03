import 'package:meta/meta.dart';

@immutable
class CampusEvent {
  const CampusEvent({
    required this.id,
    required this.universityId,
    required this.createdBy,
    required this.title,
    required this.startsAt,
    required this.createdAt,
    required this.updatedAt,
    this.facultyId,
    this.description,
    this.location,
    this.endsAt,
    this.coverImagePath,
    this.registrationUrl,
    this.isOfficial = false,
    this.isDeleted = false,
  });

  final String id;
  final String universityId;
  final String? facultyId;
  final String createdBy;
  final String title;
  final String? description;
  final String? location;
  final DateTime startsAt;
  final DateTime? endsAt;
  final String? coverImagePath;
  final String? registrationUrl;
  final bool isOfficial;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  factory CampusEvent.fromJson(Map<String, Object?> json) {
    final now = DateTime.now().toUtc();
    return CampusEvent(
      id: (json['id'] as String?) ?? '',
      universityId: (json['university_id'] as String?) ?? '',
      facultyId: json['faculty_id'] as String?,
      createdBy: (json['created_by'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      description: json['description'] as String?,
      location: json['location'] as String?,
      startsAt:
          DateTime.tryParse((json['starts_at'] as String?) ?? '')?.toUtc() ??
          now,
      endsAt: DateTime.tryParse((json['ends_at'] as String?) ?? '')?.toUtc(),
      coverImagePath: json['cover_image_path'] as String?,
      registrationUrl: json['registration_url'] as String?,
      isOfficial: (json['is_official'] as bool?) ?? false,
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '')?.toUtc() ??
          now,
      updatedAt:
          DateTime.tryParse((json['updated_at'] as String?) ?? '')?.toUtc() ??
          now,
      isDeleted: (json['is_deleted'] as bool?) ?? false,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'university_id': universityId,
    'faculty_id': facultyId,
    'created_by': createdBy,
    'title': title,
    'description': description,
    'location': location,
    'starts_at': startsAt.toUtc().toIso8601String(),
    'ends_at': endsAt?.toUtc().toIso8601String(),
    'cover_image_path': coverImagePath,
    'registration_url': registrationUrl,
    'is_official': isOfficial,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_deleted': isDeleted,
  };
}
