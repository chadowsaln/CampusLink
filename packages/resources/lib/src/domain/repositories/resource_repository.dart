import 'dart:typed_data';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_resources/src/domain/entities/downloaded_resource.dart';
import 'package:campuslink_resources/src/domain/entities/resource_category.dart';
import 'package:campuslink_resources/src/domain/entities/resource_filter.dart';
import 'package:campuslink_resources/src/domain/entities/resource_item.dart';
import 'package:campuslink_resources/src/domain/entities/resource_rating.dart';

/// Upload payload for publishing a new study resource into Firebase Storage & Firestore.
class UploadResourceInput {
  const UploadResourceInput({
    required this.uploaderId,
    required this.universityId,
    required this.title,
    required this.fileName,
    required this.mimeType,
    required this.bytes,
    this.uploaderName,
    this.facultyId,
    this.courseId,
    this.courseName,
    this.categoryId,
    this.description,
  });

  final String uploaderId;
  final String? uploaderName;
  final String universityId;
  final String? facultyId;
  final String? courseId;
  final String? courseName;
  final String? categoryId;
  final String title;
  final String? description;
  final String fileName;
  final String mimeType;
  final Uint8List bytes;
}

/// Domain repository contract for the Resource Hub (Firebase + Drift offline cache).
abstract interface class ResourceRepository {
  Future<Result<List<ResourceCategory>>> listCategories();

  Future<Result<List<ResourceItem>>> listResources({
    required String universityId,
    ResourceFilter filter = const ResourceFilter(),
  });

  Future<Result<ResourceItem>> getResourceById({
    required String universityId,
    required String resourceId,
  });

  Future<Result<ResourceItem>> uploadResource(UploadResourceInput input);

  /// Generates a time-scoped Firebase Storage signed/download URL for the file.
  Future<Result<Uri>> getSignedDownloadUrl({
    required String universityId,
    required ResourceItem resource,
  });

  /// Downloads bytes via signed URL, stores in local file cache, and records in Drift.
  Future<Result<DownloadedResource>> downloadForOffline({
    required String universityId,
    required ResourceItem resource,
  });

  /// Live Drift stream of locally downloaded resources (works 100% offline).
  Stream<List<DownloadedResource>> watchDownloadedResources({
    String? universityId,
  });

  Future<Result<Uint8List?>> readOfflineFileBytes(String resourceId);

  Future<Result<void>> removeDownloadedResource(String resourceId);

  Future<Result<List<ResourceRating>>> listRatings(String resourceId);

  Future<Result<ResourceRating>> rateResource({
    required String resourceId,
    required String userId,
    required int rating,
    String? reviewerName,
    String? review,
  });

  Future<Result<void>> reportResource({
    required String reporterId,
    required String universityId,
    required String resourceId,
    required String reason,
    String? details,
  });
}
