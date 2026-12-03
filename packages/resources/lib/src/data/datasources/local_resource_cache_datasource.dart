import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:campuslink_resources/src/domain/entities/downloaded_resource.dart';
import 'package:drift/drift.dart';

/// Local Drift persistence for downloaded Resource Hub files (`LocalDownloadedResources`).
class LocalResourceCacheDataSource {
  const LocalResourceCacheDataSource(this._db);

  final AppDatabase _db;

  Stream<List<DownloadedResource>> watchAll({String? universityId}) {
    final query = _db.select(_db.localDownloadedResources)
      ..orderBy(<OrderingTerm Function(LocalDownloadedResources)>[
        (tbl) =>
            OrderingTerm(expression: tbl.downloadedAt, mode: OrderingMode.desc),
      ]);

    if (universityId != null) {
      query.where((tbl) => tbl.universityId.equals(universityId));
    }

    return query.watch().map(
      (rows) => rows.map(_mapRow).toList(growable: false),
    );
  }

  Future<DownloadedResource?> findByResourceId(String resourceId) async {
    final row = await (_db.select(
      _db.localDownloadedResources,
    )..where((tbl) => tbl.resourceId.equals(resourceId))).getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  Future<void> save(DownloadedResource item) async {
    await _db
        .into(_db.localDownloadedResources)
        .insertOnConflictUpdate(
          LocalDownloadedResourcesCompanion.insert(
            id: item.id,
            resourceId: item.resourceId,
            universityId: Value<String?>(item.universityId),
            courseId: Value<String?>(item.courseId),
            title: item.title,
            fileName: item.fileName,
            mimeType: item.mimeType,
            localPath: item.localPath,
            fileSizeBytes: Value<int>(item.fileSizeBytes),
            downloadedAt: item.downloadedAt.toUtc(),
          ),
        );
  }

  Future<void> deleteByResourceId(String resourceId) async {
    await (_db.delete(
      _db.localDownloadedResources,
    )..where((tbl) => tbl.resourceId.equals(resourceId))).go();
  }

  DownloadedResource _mapRow(LocalDownloadedResource row) {
    return DownloadedResource(
      id: row.id,
      resourceId: row.resourceId,
      universityId: row.universityId,
      courseId: row.courseId,
      title: row.title,
      fileName: row.fileName,
      mimeType: row.mimeType,
      localPath: row.localPath,
      fileSizeBytes: row.fileSizeBytes,
      downloadedAt: row.downloadedAt.toUtc(),
    );
  }
}
