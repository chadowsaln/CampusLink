import 'dart:convert';

import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const resolver = FieldLevelLwwResolver();

  Map<String, dynamic> row({
    required String title,
    required String description,
    required int serverUpdatedAt,
    Map<String, DateTime>? fieldTimestamps,
    bool isDeleted = false,
  }) {
    return <String, dynamic>{
      'id': 'assignment-1',
      'title': title,
      'description': description,
      'isDeleted': isDeleted,
      'serverUpdatedAt': serverUpdatedAt,
      'fieldTimestampsJson': FieldLevelLwwResolver.encodeTimestamps(
        fieldTimestamps ?? const <String, DateTime>{},
      ),
    };
  }

  group('FieldLevelLwwResolver', () {
    test('newer remote field wins while newer local field is preserved', () {
      final at = DateTime.utc(2026, 12, 2, 10);
      final local = row(
        title: 'Local title',
        description: 'local description',
        serverUpdatedAt: at.millisecondsSinceEpoch,
        fieldTimestamps: <String, DateTime>{
          'title': at.add(const Duration(minutes: 5)),
        },
      );
      final remote = row(
        title: 'Remote title',
        description: 'remote description',
        serverUpdatedAt: at
            .add(const Duration(minutes: 10))
            .millisecondsSinceEpoch,
        fieldTimestamps: <String, DateTime>{
          'title': at.add(const Duration(minutes: 1)),
        },
      );

      final merged = resolver.resolve(local, remote);

      expect(merged['title'], 'Local title');
      expect(merged['description'], 'remote description');
      expect(merged['serverUpdatedAt'], remote['serverUpdatedAt']);
    });

    test('records without field timestamps fall back to server watermark', () {
      final local = row(
        title: 'Local title',
        description: 'stale',
        serverUpdatedAt: 1000,
      );
      final remote = row(
        title: 'Remote title',
        description: 'fresh',
        serverUpdatedAt: 2000,
      );

      final merged = resolver.resolve(local, remote);
      expect(merged['title'], 'Remote title');
      expect(merged['description'], 'fresh');
    });

    test('an older remote row never overwrites a newer local row', () {
      final local = row(
        title: 'Local title',
        description: 'local',
        serverUpdatedAt: 5000,
      );
      final remote = row(
        title: 'Remote title',
        description: 'remote',
        serverUpdatedAt: 4000,
      );

      final merged = resolver.resolve(local, remote);
      expect(merged['title'], 'Local title');
      expect(merged['description'], 'local');
      expect(merged['serverUpdatedAt'], 4000);
    });

    test('exact ties keep local by default and remote when configured', () {
      final local = row(title: 'Local', description: 'x', serverUpdatedAt: 10);
      final remote = row(
        title: 'Remote',
        description: 'x',
        serverUpdatedAt: 10,
      );

      expect(resolver.resolve(local, remote)['title'], 'Local');
      expect(
        const FieldLevelLwwResolver(
          preferRemoteOnTie: true,
        ).resolve(local, remote)['title'],
        'Remote',
      );
    });

    test('merges field timestamp maps as a per-field max union', () {
      final at = DateTime.utc(2026, 12, 2, 9);
      final local = row(
        title: 'Local',
        description: 'x',
        serverUpdatedAt: at.millisecondsSinceEpoch,
        fieldTimestamps: <String, DateTime>{
          'title': at,
          'dueAt': at.add(const Duration(minutes: 2)),
        },
      );
      final remote = row(
        title: 'Remote',
        description: 'y',
        serverUpdatedAt: at
            .add(const Duration(minutes: 1))
            .millisecondsSinceEpoch,
        fieldTimestamps: <String, DateTime>{
          'title': at.add(const Duration(minutes: 3)),
          'description': at.add(const Duration(minutes: 1)),
        },
      );

      final merged = resolver.resolve(local, remote);
      final mergedTimestamps = FieldLevelLwwResolver.parseTimestamps(
        merged['fieldTimestampsJson'],
      );

      expect(merged['title'], 'Remote');
      expect(
        mergedTimestamps['title'],
        at.add(const Duration(minutes: 3)).millisecondsSinceEpoch,
      );
      expect(
        mergedTimestamps['dueAt'],
        at.add(const Duration(minutes: 2)).millisecondsSinceEpoch,
      );
      expect(
        mergedTimestamps['description'],
        at.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
      );
    });

    test('adopts fields that only exist on the remote row', () {
      final local = row(
        title: 'Local title',
        description: 'local',
        serverUpdatedAt: 5000,
      );
      final remote = <String, dynamic>{
        ...row(
          title: 'Remote title',
          description: 'remote',
          serverUpdatedAt: 4000,
        ),
        'newField': 'from server migration',
      };

      final merged = resolver.resolve(local, remote);

      expect(merged['title'], 'Local title');
      expect(merged['newField'], 'from server migration');
    });

    test('soft-delete tombstones propagate when newer', () {
      final local = row(
        title: 'Local',
        description: 'x',
        serverUpdatedAt: 1000,
      );
      final remote = row(
        title: 'Local',
        description: 'x',
        serverUpdatedAt: 2000,
        isDeleted: true,
      );

      expect(resolver.resolve(local, remote)['isDeleted'], isTrue);
    });

    test('parseTimestamps accepts JSON strings, maps, ISO and millis', () {
      final iso = DateTime.utc(2026, 12, 2, 12);
      expect(
        FieldLevelLwwResolver.parseTimestamps(
          jsonEncode(<String, dynamic>{
            'title': iso.toIso8601String(),
            'dueAt': 1234,
          }),
        ),
        <String, int>{'title': iso.millisecondsSinceEpoch, 'dueAt': 1234},
      );
      expect(
        FieldLevelLwwResolver.parseTimestamps(<String, dynamic>{'title': iso}),
        <String, int>{'title': iso.millisecondsSinceEpoch},
      );
      expect(FieldLevelLwwResolver.parseTimestamps('not-json'), isEmpty);
      expect(FieldLevelLwwResolver.parseTimestamps(null), isEmpty);
    });

    test('timestampsFor stamps every changed field at the same instant', () {
      final at = DateTime.utc(2026, 12, 2, 8, 30);
      final stamps = FieldLevelLwwResolver.timestampsFor(<String>[
        'title',
        'dueAt',
      ], at);
      expect(stamps, <String, DateTime>{'title': at, 'dueAt': at});
      final encoded = FieldLevelLwwResolver.encodeTimestamps(stamps);
      expect(FieldLevelLwwResolver.parseTimestamps(encoded), <String, int>{
        'title': at.millisecondsSinceEpoch,
        'dueAt': at.millisecondsSinceEpoch,
      });
    });
  });
}
