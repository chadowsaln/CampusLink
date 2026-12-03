import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:campuslink_resources/src/data/datasources/local_resource_cache_datasource.dart';
import 'package:campuslink_resources/src/data/datasources/offline_file_cache.dart';
import 'package:campuslink_resources/src/data/datasources/resource_remote_datasource.dart';
import 'package:campuslink_resources/src/data/repositories/resource_repository_impl.dart';
import 'package:campuslink_resources/src/domain/entities/downloaded_resource.dart';
import 'package:campuslink_resources/src/domain/entities/resource_category.dart';
import 'package:campuslink_resources/src/domain/entities/resource_filter.dart';
import 'package:campuslink_resources/src/domain/entities/resource_item.dart';
import 'package:campuslink_resources/src/domain/entities/resource_rating.dart';
import 'package:campuslink_resources/src/domain/repositories/resource_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

/// Authenticated student tenant context injected by `apps/campuslink_app`.
@immutable
class ResourceSessionContext {
  const ResourceSessionContext({
    required this.userId,
    required this.universityId,
    this.displayName,
    this.facultyId,
    this.role = 'student',
  });

  final String userId;
  final String universityId;
  final String? displayName;
  final String? facultyId;
  final String role;
}

/// Overridden in `apps/campuslink_app` from the signed-in Firebase profile.
final Provider<ResourceSessionContext> resourceSessionProvider =
    Provider<ResourceSessionContext>(
      (ref) => const ResourceSessionContext(
        userId: 'demo-student',
        universityId: '11111111-1111-4111-8111-111111111101',
        displayName: 'CampusLink Student',
      ),
      name: 'resourceSessionProvider',
    );

/// Drift `AppDatabase` provider overridden by `apps/campuslink_app` or tests.
final Provider<AppDatabase> resourceDatabaseProvider = Provider<AppDatabase>((
  ref,
) {
  final db = AppDatabase.defaults();
  ref.onDispose(db.close);
  return db;
}, name: 'resourceDatabaseProvider');

/// Remote datasource provider (override with [FirebaseResourceRemoteDataSource] in app shell).
final Provider<ResourceRemoteDataSource> resourceRemoteDataSourceProvider =
    Provider<ResourceRemoteDataSource>(
      (ref) => InMemoryResourceRemoteDataSource(),
      name: 'resourceRemoteDataSourceProvider',
    );

final Provider<OfflineFileStore> offlineFileStoreProvider =
    Provider<OfflineFileStore>(
      (ref) => MemoryOfflineFileStore(),
      name: 'offlineFileStoreProvider',
    );

final Provider<ResourceRepository> resourceRepositoryProvider =
    Provider<ResourceRepository>((ref) {
      return ResourceRepositoryImpl(
        remote: ref.watch(resourceRemoteDataSourceProvider),
        localCache: LocalResourceCacheDataSource(
          ref.watch(resourceDatabaseProvider),
        ),
        fileStore: ref.watch(offlineFileStoreProvider),
      );
    }, name: 'resourceRepositoryProvider');

final StateProvider<ResourceFilter> resourceFilterProvider =
    StateProvider<ResourceFilter>(
      (ref) => const ResourceFilter(),
      name: 'resourceFilterProvider',
    );

final FutureProvider<List<ResourceCategory>> resourceCategoriesProvider =
    FutureProvider<List<ResourceCategory>>((ref) async {
      final result = await ref
          .watch(resourceRepositoryProvider)
          .listCategories();
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'resourceCategoriesProvider');

final FutureProvider<List<ResourceItem>> resourceItemsProvider =
    FutureProvider<List<ResourceItem>>((ref) async {
      final session = ref.watch(resourceSessionProvider);
      final filter = ref.watch(resourceFilterProvider);
      final result = await ref
          .watch(resourceRepositoryProvider)
          .listResources(universityId: session.universityId, filter: filter);
      return result.fold((items) => items, (failure) => throw failure);
    }, name: 'resourceItemsProvider');

final FutureProviderFamily<ResourceItem, String> resourceDetailProvider =
    FutureProvider.family<ResourceItem, String>((ref, resourceId) async {
      final session = ref.watch(resourceSessionProvider);
      final result = await ref
          .watch(resourceRepositoryProvider)
          .getResourceById(
            universityId: session.universityId,
            resourceId: resourceId,
          );
      return result.fold((item) => item, (failure) => throw failure);
    }, name: 'resourceDetailProvider');

final FutureProviderFamily<List<ResourceRating>, String>
resourceRatingsProvider = FutureProvider.family<List<ResourceRating>, String>((
  ref,
  resourceId,
) async {
  final result = await ref
      .watch(resourceRepositoryProvider)
      .listRatings(resourceId);
  return result.fold((items) => items, (failure) => throw failure);
}, name: 'resourceRatingsProvider');

/// Live Drift stream of locally downloaded resources for offline reading.
final StreamProvider<List<DownloadedResource>> downloadedResourcesProvider =
    StreamProvider<List<DownloadedResource>>((ref) {
      final session = ref.watch(resourceSessionProvider);
      return ref
          .watch(resourceRepositoryProvider)
          .watchDownloadedResources(universityId: session.universityId);
    }, name: 'downloadedResourcesProvider');

/// Quick lookup set of resource IDs already cached offline.
final Provider<Set<String>> downloadedResourceIdsProvider =
    Provider<Set<String>>((ref) {
      final items =
          ref.watch(downloadedResourcesProvider).valueOrNull ??
          const <DownloadedResource>[];
      return items.map((e) => e.resourceId).toSet();
    }, name: 'downloadedResourceIdsProvider');

/// Convenience online flag derived from `campuslink_core`'s `connectivityStatusProvider`.
final Provider<bool> resourcesIsOnlineProvider = Provider<bool>((ref) {
  final status =
      ref.watch(connectivityStatusProvider).valueOrNull ??
      ConnectivityStatus.online;
  return status.isOnline;
}, name: 'resourcesIsOnlineProvider');
