import 'dart:convert';
import 'dart:typed_data';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:campuslink_resources/campuslink_resources.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const uniCairo = '11111111-1111-4111-8111-111111111101';
  const uniKsu = '11111111-1111-4111-8111-111111111102';
  const studentA = 'uid-student-a';
  const studentB = 'uid-student-b';

  late AppDatabase db;
  late InMemoryResourceRemoteDataSource remote;
  late MemoryOfflineFileStore fileStore;
  late ResourceRepositoryImpl repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now().toUtc();
    remote = InMemoryResourceRemoteDataSource(
      resources: <ResourceItem>[
        ResourceItem(
          id: 'res-cu-1',
          uploaderId: studentA,
          universityId: uniCairo,
          courseId: 'cs214',
          courseName: 'Data Structures',
          categoryId: 'cat-summaries',
          title: 'Trees & Graphs Summary',
          description: 'Complete AVL and Dijkstra revision notes.',
          storagePath: 'resources/$uniCairo/$studentA/res-cu-1/trees.pdf',
          fileName: 'trees.pdf',
          mimeType: 'application/pdf',
          fileSizeBytes: 204800,
          downloadCount: 40,
          avgRating: 4.5,
          ratingsCount: 2,
          createdAt: now.subtract(const Duration(hours: 2)),
          updatedAt: now,
        ),
        ResourceItem(
          id: 'res-ksu-1',
          uploaderId: 'uid-ksu-peer',
          universityId: uniKsu,
          courseId: 'csc212',
          courseName: 'Operating Systems',
          categoryId: 'cat-exams',
          title: 'KSU Midterm 2025',
          storagePath: 'resources/$uniKsu/uid-ksu-peer/res-ksu-1/midterm.pdf',
          fileName: 'midterm.pdf',
          mimeType: 'application/pdf',
          fileSizeBytes: 102400,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      filePayloads: <String, Uint8List>{
        'resources/$uniCairo/$studentA/res-cu-1/trees.pdf': Uint8List.fromList(
          utf8.encode('%PDF-1.4\nAVL Trees & Dijkstra Notes'),
        ),
      },
    );
    fileStore = MemoryOfflineFileStore();
    repo = ResourceRepositoryImpl(
      remote: remote,
      localCache: LocalResourceCacheDataSource(db),
      fileStore: fileStore,
    );
  });

  tearDown(() => db.close());

  test(
    'enforces strict university_id isolation on listing and signed URLs',
    () async {
      final cuList = await repo.listResources(universityId: uniCairo);
      expect(cuList.isOk, isTrue);
      expect(cuList.requireValue.map((e) => e.id), <String>['res-cu-1']);

      final crossDetail = await repo.getResourceById(
        universityId: uniCairo,
        resourceId: 'res-ksu-1',
      );
      expect(crossDetail.isErr, isTrue);

      final ksuItem = (await repo.listResources(
        universityId: uniKsu,
      )).requireValue.single;
      final crossSigned = await repo.getSignedDownloadUrl(
        universityId: uniCairo,
        resource: ksuItem,
      );
      expect(crossSigned.failureOrNull, isA<AuthFailure>());
    },
  );

  test(
    'uploads resource under canonical Firebase Storage path and filters cleanly',
    () async {
      final uploaded = await repo.uploadResource(
        UploadResourceInput(
          uploaderId: studentA,
          uploaderName: 'Ahmed',
          universityId: uniCairo,
          courseId: 'cs316',
          courseName: 'Databases',
          categoryId: 'cat-exams',
          title: 'DBMS Past Final 2026',
          fileName: 'dbms_final.pdf',
          mimeType: 'application/pdf',
          bytes: Uint8List.fromList(utf8.encode('%PDF-1.4\nSQL Normalization')),
        ),
      );
      expect(uploaded.isOk, isTrue);
      final item = uploaded.requireValue;
      expect(
        item.storagePath,
        startsWith('resources/$uniCairo/$studentA/${item.id}/'),
      );

      final filtered = await repo.listResources(
        universityId: uniCairo,
        filter: const ResourceFilter(query: 'DBMS', categoryId: 'cat-exams'),
      );
      expect(filtered.requireValue.length, 1);
      expect(filtered.requireValue.single.title, 'DBMS Past Final 2026');
    },
  );

  test(
    'downloads resource via signed URL into Drift LocalDownloadedResources for offline reading',
    () async {
      final item = (await repo.getResourceById(
        universityId: uniCairo,
        resourceId: 'res-cu-1',
      )).requireValue;

      final downloaded = await repo.downloadForOffline(
        universityId: uniCairo,
        resource: item,
      );
      expect(downloaded.isOk, isTrue);

      // Watch Drift stream offline
      final offlineItems = await repo
          .watchDownloadedResources(universityId: uniCairo)
          .first;
      expect(offlineItems.length, 1);
      expect(offlineItems.single.resourceId, 'res-cu-1');

      // Read cached bytes offline
      final cachedBytes = await repo.readOfflineFileBytes('res-cu-1');
      expect(
        utf8.decode(cachedBytes.requireValue!),
        contains('AVL Trees & Dijkstra Notes'),
      );

      // Remove offline copy cleans Drift and file store
      final removed = await repo.removeDownloadedResource('res-cu-1');
      expect(removed.isOk, isTrue);
      final afterRemove = await repo
          .watchDownloadedResources(universityId: uniCairo)
          .first;
      expect(afterRemove, isEmpty);
    },
  );

  test(
    'rates resource (1-5 stars), aggregates average, and submits report',
    () async {
      final invalid = await repo.rateResource(
        resourceId: 'res-cu-1',
        userId: studentA,
        rating: 7,
      );
      expect(invalid.failureOrNull, isA<ValidationFailure>());

      await repo.rateResource(
        resourceId: 'res-cu-1',
        userId: studentA,
        rating: 5,
        review: 'Clear diagrams!',
      );
      await repo.rateResource(
        resourceId: 'res-cu-1',
        userId: studentB,
        rating: 3,
        review: 'Good overview',
      );

      final updated = (await repo.getResourceById(
        universityId: uniCairo,
        resourceId: 'res-cu-1',
      )).requireValue;
      expect(updated.avgRating, 4.0);
      expect(updated.ratingsCount, 2);

      final reportResult = await repo.reportResource(
        reporterId: studentB,
        universityId: uniCairo,
        resourceId: 'res-cu-1',
        reason: 'Missing page 4',
      );
      expect(reportResult.isOk, isTrue);
      expect(remote.submittedReports.length, 1);
    },
  );
}
