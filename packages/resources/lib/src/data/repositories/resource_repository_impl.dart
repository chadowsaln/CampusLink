import 'dart:typed_data';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_resources/src/data/datasources/local_resource_cache_datasource.dart';
import 'package:campuslink_resources/src/data/datasources/offline_file_cache.dart';
import 'package:campuslink_resources/src/data/datasources/resource_remote_datasource.dart';
import 'package:campuslink_resources/src/domain/entities/downloaded_resource.dart';
import 'package:campuslink_resources/src/domain/entities/resource_category.dart';
import 'package:campuslink_resources/src/domain/entities/resource_filter.dart';
import 'package:campuslink_resources/src/domain/entities/resource_item.dart';
import 'package:campuslink_resources/src/domain/entities/resource_rating.dart';
import 'package:campuslink_resources/src/domain/repositories/resource_repository.dart';

/// Concrete Resource Hub repository coordinating Firebase Storage/Firestore
/// with local Drift `LocalDownloadedResources` offline caching.
class ResourceRepositoryImpl implements ResourceRepository {
  ResourceRepositoryImpl({
    required ResourceRemoteDataSource remote,
    required LocalResourceCacheDataSource localCache,
    required OfflineFileStore fileStore,
  }) : _remote = remote,
       _localCache = localCache,
       _fileStore = fileStore;

  final ResourceRemoteDataSource _remote;
  final LocalResourceCacheDataSource _localCache;
  final OfflineFileStore _fileStore;

  @override
  Future<Result<List<ResourceCategory>>> listCategories() {
    return Result.guard<List<ResourceCategory>>(_remote.fetchCategories);
  }

  @override
  Future<Result<List<ResourceItem>>> listResources({
    required String universityId,
    ResourceFilter filter = const ResourceFilter(),
  }) {
    if (universityId.trim().isEmpty) {
      return Future<Result<List<ResourceItem>>>.value(
        const Result<List<ResourceItem>>.err(
          ValidationFailure('Select a university before browsing resources.'),
        ),
      );
    }
    return Result.guard<List<ResourceItem>>(
      () => _remote.fetchResources(universityId: universityId, filter: filter),
    );
  }

  @override
  Future<Result<ResourceItem>> getResourceById({
    required String universityId,
    required String resourceId,
  }) {
    return Result.guard<ResourceItem>(() async {
      final item = await _remote.fetchResourceById(
        universityId: universityId,
        resourceId: resourceId,
      );
      if (item == null) {
        throw const ValidationFailure(
          'Resource was not found in your university library.',
          code: 'not_found',
          statusCode: 404,
        );
      }
      return item;
    });
  }

  @override
  Future<Result<ResourceItem>> uploadResource(UploadResourceInput input) {
    if (input.title.trim().length < 3) {
      return Future<Result<ResourceItem>>.value(
        const Result<ResourceItem>.err(
          ValidationFailure('Resource title must be at least 3 characters.'),
        ),
      );
    }
    if (input.bytes.isEmpty) {
      return Future<Result<ResourceItem>>.value(
        const Result<ResourceItem>.err(
          ValidationFailure('Please attach a non-empty file to upload.'),
        ),
      );
    }
    if (input.bytes.length > 50 * 1024 * 1024) {
      return Future<Result<ResourceItem>>.value(
        const Result<ResourceItem>.err(
          ValidationFailure('Resource files cannot exceed 50 MB.'),
        ),
      );
    }
    return Result.guard<ResourceItem>(() => _remote.uploadResource(input));
  }

  @override
  Future<Result<Uri>> getSignedDownloadUrl({
    required String universityId,
    required ResourceItem resource,
  }) {
    return Result.guard<Uri>(
      () => _remote.createSignedDownloadUrl(
        universityId: universityId,
        resource: resource,
      ),
    );
  }

  @override
  Future<Result<DownloadedResource>> downloadForOffline({
    required String universityId,
    required ResourceItem resource,
  }) {
    return Result.guard<DownloadedResource>(() async {
      if (resource.universityId != universityId) {
        throw const AuthFailure(
          'Cannot download a resource belonging to another university.',
          code: 'forbidden',
          statusCode: 403,
        );
      }
      final signedUrl = await _remote.createSignedDownloadUrl(
        universityId: universityId,
        resource: resource,
      );
      final bytes = await _remote.downloadBytes(signedUrl);
      final localPath = await _fileStore.saveFile(
        resourceId: resource.id,
        fileName: resource.fileName,
        bytes: bytes,
      );

      final downloaded = DownloadedResource(
        id: resource.id,
        resourceId: resource.id,
        universityId: resource.universityId,
        courseId: resource.courseId,
        title: resource.title,
        fileName: resource.fileName,
        mimeType: resource.mimeType,
        localPath: localPath,
        fileSizeBytes: bytes.length,
        downloadedAt: DateTime.now().toUtc(),
      );
      await _localCache.save(downloaded);

      try {
        await _remote.incrementDownloadCount(resource.id);
      } catch (_) {
        // Download already cached locally; non-critical analytics increment can fail silently.
      }
      return downloaded;
    });
  }

  @override
  Stream<List<DownloadedResource>> watchDownloadedResources({
    String? universityId,
  }) {
    return _localCache.watchAll(universityId: universityId);
  }

  @override
  Future<Result<Uint8List?>> readOfflineFileBytes(String resourceId) {
    return Result.guard<Uint8List?>(() async {
      final entry = await _localCache.findByResourceId(resourceId);
      if (entry == null) {
        return null;
      }
      return _fileStore.readFile(entry.localPath);
    });
  }

  @override
  Future<Result<void>> removeDownloadedResource(String resourceId) {
    return Result.guard<void>(() async {
      final entry = await _localCache.findByResourceId(resourceId);
      if (entry != null) {
        await _fileStore.deleteFile(entry.localPath);
      }
      await _localCache.deleteByResourceId(resourceId);
    });
  }

  @override
  Future<Result<List<ResourceRating>>> listRatings(String resourceId) {
    return Result.guard<List<ResourceRating>>(
      () => _remote.fetchRatings(resourceId),
    );
  }

  @override
  Future<Result<ResourceRating>> rateResource({
    required String resourceId,
    required String userId,
    required int rating,
    String? reviewerName,
    String? review,
  }) {
    if (rating < 1 || rating > 5) {
      return Future<Result<ResourceRating>>.value(
        const Result<ResourceRating>.err(
          ValidationFailure('Rating must be between 1 and 5 stars.'),
        ),
      );
    }
    return Result.guard<ResourceRating>(
      () => _remote.upsertRating(
        resourceId: resourceId,
        userId: userId,
        rating: rating,
        reviewerName: reviewerName,
        review: review,
      ),
    );
  }

  @override
  Future<Result<void>> reportResource({
    required String reporterId,
    required String universityId,
    required String resourceId,
    required String reason,
    String? details,
  }) {
    if (reason.trim().isEmpty) {
      return Future<Result<void>>.value(
        const Result<void>.err(
          ValidationFailure('Please select a reason for reporting.'),
        ),
      );
    }
    return Result.guard<void>(
      () => _remote.submitReport(
        reporterId: reporterId,
        universityId: universityId,
        resourceId: resourceId,
        reason: reason.trim(),
        details: details?.trim(),
      ),
    );
  }
}
