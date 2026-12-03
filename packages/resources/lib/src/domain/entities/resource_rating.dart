import 'package:meta/meta.dart';

/// 1-5 star student rating and optional review for a Resource Hub item.
@immutable
class ResourceRating {
  const ResourceRating({
    required this.id,
    required this.resourceId,
    required this.userId,
    required this.rating,
    required this.createdAt,
    required this.updatedAt,
    this.reviewerName,
    this.review,
  }) : assert(rating >= 1 && rating <= 5, 'Rating must be between 1 and 5.');

  final String id;
  final String resourceId;
  final String userId;
  final String? reviewerName;
  final int rating;
  final String? review;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory ResourceRating.fromJson(Map<String, Object?> json) {
    return ResourceRating(
      id: (json['id'] as String?) ?? '',
      resourceId: (json['resource_id'] as String?) ?? '',
      userId: (json['user_id'] as String?) ?? '',
      reviewerName: json['reviewer_name'] as String?,
      rating: ((json['rating'] as num?)?.toInt() ?? 5).clamp(1, 5),
      review: json['review'] as String?,
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse((json['updated_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'resource_id': resourceId,
    'user_id': userId,
    'reviewer_name': reviewerName,
    'rating': rating,
    'review': review,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
}
