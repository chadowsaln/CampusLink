import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:campuslink_resources/campuslink_resources.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedConnectivity implements ConnectivityService {
  const _FixedConnectivity(this.status);

  final ConnectivityStatus status;

  @override
  Future<ConnectivityStatus> check() async => status;

  @override
  Stream<ConnectivityStatus> get changes =>
      Stream<ConnectivityStatus>.value(status);
}

Widget _wrapApp({
  required Widget child,
  required Locale locale,
  required AppDatabase db,
  required InMemoryResourceRemoteDataSource remote,
  ConnectivityStatus connectivity = ConnectivityStatus.online,
}) {
  return ProviderScope(
    overrides: <Override>[
      resourceDatabaseProvider.overrideWithValue(db),
      resourceRemoteDataSourceProvider.overrideWithValue(remote),
      connectivityServiceProvider.overrideWithValue(
        _FixedConnectivity(connectivity),
      ),
      resourceSessionProvider.overrideWithValue(
        const ResourceSessionContext(
          userId: 'uid-1',
          universityId: 'uni-1',
          displayName: 'Sara',
        ),
      ),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: CampusTheme.dark(),
      home: child,
    ),
  );
}

void main() {
  testWidgets(
    'ResourceHubScreen renders in Arabic RTL and shows offline banner when offline',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final now = DateTime.now().toUtc();
      final remote = InMemoryResourceRemoteDataSource(
        resources: <ResourceItem>[
          ResourceItem(
            id: 'r-1',
            uploaderId: 'uid-1',
            universityId: 'uni-1',
            courseName: 'هياكل البيانات',
            categoryId: 'cat-summaries',
            title: 'ملخص الأشجار الثنائية',
            storagePath: 'resources/uni-1/uid-1/r-1/trees.pdf',
            fileName: 'trees.pdf',
            mimeType: 'application/pdf',
            fileSizeBytes: 51200,
            avgRating: 4.8,
            ratingsCount: 5,
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapApp(
          child: const ResourceHubScreen(),
          locale: const Locale('ar'),
          db: db,
          remote: remote,
          connectivity: ConnectivityStatus.offline,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('مكتبة الموارد والملخصات'), findsOneWidget);
      expect(find.text('ملخص الأشجار الثنائية'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
    },
  );

  testWidgets(
    'OfflineLibraryScreen renders Drift-downloaded items in English LTR',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final cache = LocalResourceCacheDataSource(db);
      await cache.save(
        DownloadedResource(
          id: 'r-offline',
          resourceId: 'r-offline',
          universityId: 'uni-1',
          title: 'Linear Algebra Cheat Sheet',
          fileName: 'linalg.pdf',
          mimeType: 'application/pdf',
          localPath: 'offline_resources/r-offline/linalg.pdf',
          fileSizeBytes: 42000,
          downloadedAt: DateTime.now().toUtc(),
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          child: const OfflineLibraryScreen(),
          locale: const Locale('en'),
          db: db,
          remote: InMemoryResourceRemoteDataSource(),
          connectivity: ConnectivityStatus.offline,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Offline Library'), findsOneWidget);
      expect(find.text('Linear Algebra Cheat Sheet'), findsOneWidget);
    },
  );
}
