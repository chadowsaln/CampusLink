import 'package:meta/meta.dart';

/// Moderation lifecycle shared with `resources.moderation_status` in Firestore.
enum ResourceModerationStatus {
  pending,
  approved,
  rejected,
  flagged;

  static ResourceModerationStatus fromString(String? raw) {
    return switch (raw) {
      'pending' => ResourceModerationStatus.pending,
      'rejected' => ResourceModerationStatus.rejected,
      'flagged' => ResourceModerationStatus.flagged,
      _ => ResourceModerationStatus.approved,
    };
  }
}

/// Shared academic resource (summary, past exam, slides, reference book).
@immutable
class ResourceItem {
  const ResourceItem({
    required this.id,
    required this.uploaderId,
    required this.universityId,
    required this.title,
    required this.storagePath,
    required this.fileName,
    required this.mimeType,
    required this.fileSizeBytes,
    required this.createdAt,
    required this.updatedAt,
    this.uploaderName,
    this.facultyId,
    this.courseId,
    this.courseName,
    this.categoryId,
    this.description,
    this.downloadCount = 0,
    this.avgRating = 0.0,
    this.ratingsCount = 0,
    this.moderationStatus = ResourceModerationStatus.approved,
    this.isDeleted = false,
  });

  final String id;
  final String uploaderId;
  final String? uploaderName;
  final String universityId;
  final String? facultyId;
  final String? courseId;
  final String? courseName;
  final String? categoryId;
  final String title;
  final String? description;
  final String storagePath;
  final String fileName;
  final String mimeType;
  final int fileSizeBytes;
  final int downloadCount;
  final double avgRating;
  final int ratingsCount;
  final ResourceModerationStatus moderationStatus;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  String get formattedSize {
    if (fileSizeBytes < 1024) {
      return '$fileSizeBytes B';
    }
    if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  ResourceItem copyWith({
    String? title,
    String? description,
    int? downloadCount,
    double? avgRating,
    int? ratingsCount,
    ResourceModerationStatus? moderationStatus,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return ResourceItem(
      id: id,
      uploaderId: uploaderId,
      uploaderName: uploaderName,
      universityId: universityId,
      facultyId: facultyId,
      courseId: courseId,
      courseName: courseName,
      categoryId: categoryId,
      title: title ?? this.title,
      description: description ?? this.description,
      storagePath: storagePath,
      fileName: fileName,
      mimeType: mimeType,
      fileSizeBytes: fileSizeBytes,
      downloadCount: downloadCount ?? this.downloadCount,
      avgRating: avgRating ?? this.avgRating,
      ratingsCount: ratingsCount ?? this.ratingsCount,
      moderationStatus: moderationStatus ?? this.moderationStatus,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  factory ResourceItem.fromJson(Map<String, Object?> json) {
    return ResourceItem(
      id: (json['id'] as String?) ?? '',
      uploaderId: (json['uploader_id'] as String?) ?? '',
      uploaderName: json['uploader_name'] as String?,
      universityId: (json['university_id'] as String?) ?? '',
      facultyId: json['faculty_id'] as String?,
      courseId: json['course_id'] as String?,
      courseName: json['course_name'] as String?,
      categoryId: json['category_id'] as String?,
      title: (json['title'] as String?) ?? '',
      description: json['description'] as String?,
      storagePath: (json['storage_path'] as String?) ?? '',
      fileName: (json['file_name'] as String?) ?? '',
      mimeType: (json['mime_type'] as String?) ?? 'application/pdf',
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      downloadCount: (json['download_count'] as num?)?.toInt() ?? 0,
      avgRating: (json['avg_rating'] as num?)?.toDouble() ?? 0.0,
      ratingsCount: (json['ratings_count'] as num?)?.toInt() ?? 0,
      moderationStatus: ResourceModerationStatus.fromString(
        json['moderation_status'] as String?,
      ),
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
    'uploader_id': uploaderId,
    'uploader_name': uploaderName,
    'university_id': universityId,
    'faculty_id': facultyId,
    'course_id': courseId,
    'course_name': courseName,
    'category_id': categoryId,
    'title': title,
    'description': description,
    'storage_path': storagePath,
    'file_name': fileName,
    'mime_type': mimeType,
    'file_size_bytes': fileSizeBytes,
    'download_count': downloadCount,
    'avg_rating': avgRating,
    'ratings_count': ratingsCount,
    'moderation_status': moderationStatus.name,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_deleted': isDeleted,
  };
}
