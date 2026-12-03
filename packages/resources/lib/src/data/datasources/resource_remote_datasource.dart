import 'dart:convert';
import 'dart:typed_data';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_resources/src/domain/entities/resource_category.dart';
import 'package:campuslink_resources/src/domain/entities/resource_filter.dart';
import 'package:campuslink_resources/src/domain/entities/resource_item.dart';
import 'package:campuslink_resources/src/domain/entities/resource_rating.dart';
import 'package:campuslink_resources/src/domain/repositories/resource_repository.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

typedef IdTokenProvider = Future<String?> Function();

/// Cloud backend contract for the Resource Hub (Firebase Firestore + Cloud Storage).
abstract interface class ResourceRemoteDataSource {
  Future<List<ResourceCategory>> fetchCategories();

  Future<List<ResourceItem>> fetchResources({
    required String universityId,
    ResourceFilter filter = const ResourceFilter(),
  });

  Future<ResourceItem?> fetchResourceById({
    required String universityId,
    required String resourceId,
  });

  Future<ResourceItem> uploadResource(UploadResourceInput input);

  Future<Uri> createSignedDownloadUrl({
    required String universityId,
    required ResourceItem resource,
  });

  Future<Uint8List> downloadBytes(Uri signedUrl);

  Future<void> incrementDownloadCount(String resourceId);

  Future<List<ResourceRating>> fetchRatings(String resourceId);

  Future<ResourceRating> upsertRating({
    required String resourceId,
    required String userId,
    required int rating,
    String? reviewerName,
    String? review,
  });

  Future<void> submitReport({
    required String reporterId,
    required String universityId,
    required String resourceId,
    required String reason,
    String? details,
  });
}

/// Production Firebase implementation backed by Cloud Firestore REST API v1,
/// Firebase Cloud Storage download URLs, and Cloud Functions callables.
class FirebaseResourceRemoteDataSource implements ResourceRemoteDataSource {
  FirebaseResourceRemoteDataSource({
    required this.projectId,
    required this.storageBucket,
    required this.getIdToken,
    http.Client? httpClient,
    this.functionsBaseUrl,
    this.firestoreBaseUrl,
    this.storageBaseUrl,
  }) : _client = httpClient ?? http.Client();

  final String projectId;
  final String storageBucket;
  final IdTokenProvider getIdToken;
  final http.Client _client;
  final String? functionsBaseUrl;
  final String? firestoreBaseUrl;
  final String? storageBaseUrl;
  static const Uuid _uuid = Uuid();

  String get _docsBase =>
      '${firestoreBaseUrl ?? 'https://firestore.googleapis.com'}/v1/projects/$projectId/databases/(default)/documents';

  String get _storageBase =>
      storageBaseUrl ?? 'https://firebasestorage.googleapis.com/v0';

  String get _functionsBase =>
      functionsBaseUrl ?? 'https://us-central1-$projectId.cloudfunctions.net';

  Future<Map<String, String>> _authHeaders({
    String contentType = 'application/json',
  }) async {
    final token = await getIdToken();
    return <String, String>{
      'Content-Type': contentType,
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  @override
  Future<List<ResourceCategory>> fetchCategories() async {
    final resp = await _client.get(
      Uri.parse('$_docsBase/resource_categories?pageSize=50'),
      headers: await _authHeaders(),
    );
    _assertSuccess(resp, 'fetchCategories');
    final decoded = jsonDecode(resp.body) as Map<String, Object?>;
    final docs = (decoded['documents'] as List<Object?>?) ?? const <Object?>[];
    final categories =
        docs
            .whereType<Map<String, Object?>>()
            .map((doc) => ResourceCategory.fromJson(_decodeFirestoreDoc(doc)))
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return categories;
  }

  @override
  Future<List<ResourceItem>> fetchResources({
    required String universityId,
    ResourceFilter filter = const ResourceFilter(),
  }) async {
    final structuredQuery = <String, Object?>{
      'structuredQuery': <String, Object?>{
        'from': <Map<String, Object?>>[
          <String, Object?>{'collectionId': 'resources'},
        ],
        'where': <String, Object?>{
          'compositeFilter': <String, Object?>{
            'op': 'AND',
            'filters': <Map<String, Object?>>[
              _fieldFilter('university_id', 'EQUAL', universityId),
              _fieldFilter('is_deleted', 'EQUAL', false),
              _fieldFilter('moderation_status', 'EQUAL', 'approved'),
            ],
          },
        },
        'limit': 100,
      },
    };

    final resp = await _client.post(
      Uri.parse('$_docsBase:runQuery'),
      headers: await _authHeaders(),
      body: jsonEncode(structuredQuery),
    );
    _assertSuccess(resp, 'fetchResources');
    final rows = jsonDecode(resp.body) as List<Object?>;
    final items = <ResourceItem>[];
    for (final entry in rows) {
      if (entry is Map<String, Object?> &&
          entry['document'] is Map<String, Object?>) {
        final doc = entry['document']! as Map<String, Object?>;
        items.add(ResourceItem.fromJson(_decodeFirestoreDoc(doc)));
      }
    }
    return applyResourceFilter(
      items,
      universityId: universityId,
      filter: filter,
    );
  }

  @override
  Future<ResourceItem?> fetchResourceById({
    required String universityId,
    required String resourceId,
  }) async {
    final resp = await _client.get(
      Uri.parse('$_docsBase/resources/$resourceId'),
      headers: await _authHeaders(),
    );
    if (resp.statusCode == 404) {
      return null;
    }
    _assertSuccess(resp, 'fetchResourceById');
    final item = ResourceItem.fromJson(
      _decodeFirestoreDoc(jsonDecode(resp.body) as Map<String, Object?>),
    );
    if (item.universityId != universityId || item.isDeleted) {
      return null;
    }
    return item;
  }

  @override
  Future<ResourceItem> uploadResource(UploadResourceInput input) async {
    final resourceId = _uuid.v4();
    final safeFile = input.fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    // Canonical Firebase Storage path: resources/{universityId}/{uploaderId}/{resourceId}/{fileName}
    final storagePath =
        'resources/${input.universityId}/${input.uploaderId}/$resourceId/$safeFile';

    final uploadUri = Uri.parse(
      '$_storageBase/b/$storageBucket/o?uploadType=media&name=${Uri.encodeQueryComponent(storagePath)}',
    );
    final uploadResp = await _client.post(
      uploadUri,
      headers: await _authHeaders(contentType: input.mimeType),
      body: input.bytes,
    );
    _assertSuccess(uploadResp, 'uploadStorageObject');

    final now = DateTime.now().toUtc();
    final item = ResourceItem(
      id: resourceId,
      uploaderId: input.uploaderId,
      uploaderName: input.uploaderName,
      universityId: input.universityId,
      facultyId: input.facultyId,
      courseId: input.courseId,
      courseName: input.courseName,
      categoryId: input.categoryId,
      title: input.title.trim(),
      description: input.description?.trim(),
      storagePath: storagePath,
      fileName: input.fileName,
      mimeType: input.mimeType,
      fileSizeBytes: input.bytes.length,
      createdAt: now,
      updatedAt: now,
    );

    final createResp = await _client.patch(
      Uri.parse('$_docsBase/resources/$resourceId'),
      headers: await _authHeaders(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFirestoreFields(<String, Object?>{
          ...item.toJson(),
          'server_updated_at': now.toIso8601String(),
        }),
      }),
    );
    _assertSuccess(createResp, 'createResourceDoc');
    return item;
  }

  @override
  Future<Uri> createSignedDownloadUrl({
    required String universityId,
    required ResourceItem resource,
  }) async {
    if (resource.universityId != universityId) {
      throw const AuthFailure(
        'Cannot generate download URL across university boundaries.',
        code: 'forbidden',
        statusCode: 403,
      );
    }
    final encodedPath = Uri.encodeComponent(resource.storagePath);
    final metaUri = Uri.parse('$_storageBase/b/$storageBucket/o/$encodedPath');
    final resp = await _client.get(metaUri, headers: await _authHeaders());
    _assertSuccess(resp, 'createSignedDownloadUrl');
    final body = jsonDecode(resp.body) as Map<String, Object?>;
    final downloadTokens = (body['downloadTokens'] as String?) ?? '';
    final token = downloadTokens
        .split(',')
        .firstWhere((t) => t.trim().isNotEmpty, orElse: () => '');
    return Uri.parse(
      '$_storageBase/b/$storageBucket/o/$encodedPath?alt=media'
      '${token.isNotEmpty ? '&token=${Uri.encodeQueryComponent(token)}' : ''}',
    );
  }

  @override
  Future<Uint8List> downloadBytes(Uri signedUrl) async {
    final resp = await _client.get(signedUrl, headers: await _authHeaders());
    _assertSuccess(resp, 'downloadBytes');
    return resp.bodyBytes;
  }

  @override
  Future<void> incrementDownloadCount(String resourceId) async {
    final resp = await _client.post(
      Uri.parse('$_functionsBase/incrementResourceDownloadCount'),
      headers: await _authHeaders(),
      body: jsonEncode(<String, Object?>{
        'data': <String, Object?>{'resource_id': resourceId},
      }),
    );
    _assertSuccess(resp, 'incrementResourceDownloadCount');
  }

  @override
  Future<List<ResourceRating>> fetchRatings(String resourceId) async {
    final query = <String, Object?>{
      'structuredQuery': <String, Object?>{
        'from': <Map<String, Object?>>[
          <String, Object?>{'collectionId': 'resource_ratings'},
        ],
        'where': _fieldFilter('resource_id', 'EQUAL', resourceId),
        'limit': 100,
      },
    };
    final resp = await _client.post(
      Uri.parse('$_docsBase:runQuery'),
      headers: await _authHeaders(),
      body: jsonEncode(query),
    );
    _assertSuccess(resp, 'fetchRatings');
    final rows = jsonDecode(resp.body) as List<Object?>;
    return rows
        .whereType<Map<String, Object?>>()
        .where((e) => e['document'] is Map<String, Object?>)
        .map(
          (e) => ResourceRating.fromJson(
            _decodeFirestoreDoc(e['document']! as Map<String, Object?>),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<ResourceRating> upsertRating({
    required String resourceId,
    required String userId,
    required int rating,
    String? reviewerName,
    String? review,
  }) async {
    // Canonical Firestore deterministic composite ID: {resource_id}_{user_id}
    final ratingId = '${resourceId}_$userId';
    final now = DateTime.now().toUtc();
    final item = ResourceRating(
      id: ratingId,
      resourceId: resourceId,
      userId: userId,
      reviewerName: reviewerName,
      rating: rating,
      review: review?.trim(),
      createdAt: now,
      updatedAt: now,
    );
    final resp = await _client.patch(
      Uri.parse('$_docsBase/resource_ratings/$ratingId'),
      headers: await _authHeaders(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFirestoreFields(item.toJson()),
      }),
    );
    _assertSuccess(resp, 'upsertRating');
    return item;
  }

  @override
  Future<void> submitReport({
    required String reporterId,
    required String universityId,
    required String resourceId,
    required String reason,
    String? details,
  }) async {
    final reportId = _uuid.v4();
    final now = DateTime.now().toUtc();
    final resp = await _client.patch(
      Uri.parse('$_docsBase/reports/$reportId'),
      headers: await _authHeaders(),
      body: jsonEncode(<String, Object?>{
        'fields': _encodeFirestoreFields(<String, Object?>{
          'id': reportId,
          'reporter_id': reporterId,
          'university_id': universityId,
          'target_type': 'resource',
          'target_id': resourceId,
          'reason': reason,
          'details': details,
          'status': 'open',
          'resolved_by': null,
          'resolved_at': null,
          'created_at': now.toIso8601String(),
        }),
      }),
    );
    _assertSuccess(resp, 'submitReport');
  }

  void _assertSuccess(http.Response resp, String operation) {
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return;
    }
    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw AuthFailure(
        'Not authorized for $operation.',
        statusCode: resp.statusCode,
      );
    }
    throw NetworkFailure(
      'Firebase request $operation failed (HTTP ${resp.statusCode}).',
      statusCode: resp.statusCode,
    );
  }
}

/// Deterministic in-memory data source used for offline demos and unit/widget tests.
class InMemoryResourceRemoteDataSource implements ResourceRemoteDataSource {
  InMemoryResourceRemoteDataSource({
    List<ResourceCategory>? categories,
    List<ResourceItem>? resources,
    Map<String, Uint8List>? filePayloads,
  }) : _categories = List<ResourceCategory>.from(
         categories ?? defaultSeedCategories,
       ),
       _resources = List<ResourceItem>.from(
         resources ?? const <ResourceItem>[],
       ),
       _filePayloads = Map<String, Uint8List>.from(
         filePayloads ?? const <String, Uint8List>{},
       );

  final List<ResourceCategory> _categories;
  final List<ResourceItem> _resources;
  final Map<String, Uint8List> _filePayloads;
  final Map<String, List<ResourceRating>> _ratingsByResource =
      <String, List<ResourceRating>>{};
  final List<Map<String, Object?>> submittedReports = <Map<String, Object?>>[];
  static const Uuid _uuid = Uuid();

  static const List<ResourceCategory> defaultSeedCategories =
      <ResourceCategory>[
        ResourceCategory(
          id: 'cat-summaries',
          name: 'Lecture Summaries',
          nameAr: 'ملخصات المحاضرات',
          slug: 'lecture-summaries',
          icon: 'auto_stories',
          sortOrder: 1,
        ),
        ResourceCategory(
          id: 'cat-exams',
          name: 'Past Exams',
          nameAr: 'امتحانات سابقة',
          slug: 'past-exams',
          icon: 'quiz',
          sortOrder: 2,
        ),
        ResourceCategory(
          id: 'cat-slides',
          name: 'Lecture Slides',
          nameAr: 'شرائح المحاضرات',
          slug: 'slides',
          icon: 'slideshow',
          sortOrder: 3,
        ),
        ResourceCategory(
          id: 'cat-books',
          name: 'Textbooks & References',
          nameAr: 'كتب ومراجع',
          slug: 'textbooks',
          icon: 'menu_book',
          sortOrder: 4,
        ),
        ResourceCategory(
          id: 'cat-labs',
          name: 'Lab Sheets',
          nameAr: 'شيتات المعامل',
          slug: 'lab-sheets',
          icon: 'science',
          sortOrder: 5,
        ),
      ];

  @override
  Future<List<ResourceCategory>> fetchCategories() async {
    return List<ResourceCategory>.unmodifiable(_categories);
  }

  @override
  Future<List<ResourceItem>> fetchResources({
    required String universityId,
    ResourceFilter filter = const ResourceFilter(),
  }) async {
    return applyResourceFilter(
      _resources,
      universityId: universityId,
      filter: filter,
    );
  }

  @override
  Future<ResourceItem?> fetchResourceById({
    required String universityId,
    required String resourceId,
  }) async {
    for (final item in _resources) {
      if (item.id == resourceId &&
          item.universityId == universityId &&
          !item.isDeleted) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<ResourceItem> uploadResource(UploadResourceInput input) async {
    final resourceId = _uuid.v4();
    final safeFile = input.fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final storagePath =
        'resources/${input.universityId}/${input.uploaderId}/$resourceId/$safeFile';
    final now = DateTime.now().toUtc();
    final item = ResourceItem(
      id: resourceId,
      uploaderId: input.uploaderId,
      uploaderName: input.uploaderName,
      universityId: input.universityId,
      facultyId: input.facultyId,
      courseId: input.courseId,
      courseName: input.courseName,
      categoryId: input.categoryId,
      title: input.title.trim(),
      description: input.description?.trim(),
      storagePath: storagePath,
      fileName: input.fileName,
      mimeType: input.mimeType,
      fileSizeBytes: input.bytes.length,
      createdAt: now,
      updatedAt: now,
    );
    _resources.insert(0, item);
    _filePayloads[storagePath] = Uint8List.fromList(input.bytes);
    return item;
  }

  @override
  Future<Uri> createSignedDownloadUrl({
    required String universityId,
    required ResourceItem resource,
  }) async {
    if (resource.universityId != universityId) {
      throw const AuthFailure(
        'Cannot sign URL for another university resource.',
        code: 'forbidden',
        statusCode: 403,
      );
    }
    return Uri.parse(
      'https://firebasestorage.googleapis.com/v0/b/campuslink-dev/o/'
      '${Uri.encodeComponent(resource.storagePath)}?alt=media&token=signed-demo',
    );
  }

  @override
  Future<Uint8List> downloadBytes(Uri signedUrl) async {
    final encodedPath = signedUrl.pathSegments.isNotEmpty
        ? Uri.decodeComponent(signedUrl.pathSegments.last)
        : '';
    return _filePayloads[encodedPath] ??
        Uint8List.fromList(utf8.encode('%PDF-1.4\nCampusLink offline copy\n'));
  }

  @override
  Future<void> incrementDownloadCount(String resourceId) async {
    final idx = _resources.indexWhere((r) => r.id == resourceId);
    if (idx != -1) {
      final current = _resources[idx];
      _resources[idx] = current.copyWith(
        downloadCount: current.downloadCount + 1,
      );
    }
  }

  @override
  Future<List<ResourceRating>> fetchRatings(String resourceId) async {
    return List<ResourceRating>.unmodifiable(
      _ratingsByResource[resourceId] ?? const <ResourceRating>[],
    );
  }

  @override
  Future<ResourceRating> upsertRating({
    required String resourceId,
    required String userId,
    required int rating,
    String? reviewerName,
    String? review,
  }) async {
    final ratingId = '${resourceId}_$userId';
    final now = DateTime.now().toUtc();
    final newRating = ResourceRating(
      id: ratingId,
      resourceId: resourceId,
      userId: userId,
      reviewerName: reviewerName,
      rating: rating,
      review: review?.trim(),
      createdAt: now,
      updatedAt: now,
    );
    final list = _ratingsByResource.putIfAbsent(
      resourceId,
      () => <ResourceRating>[],
    );
    final existingIdx = list.indexWhere((r) => r.userId == userId);
    if (existingIdx == -1) {
      list.insert(0, newRating);
    } else {
      list[existingIdx] = newRating;
    }

    // Mirror Cloud Function `onResourceRatingWritten` denormalized stats
    final resIdx = _resources.indexWhere((r) => r.id == resourceId);
    if (resIdx != -1) {
      final total = list.fold<int>(0, (sum, r) => sum + r.rating);
      final avg = list.isEmpty ? 0.0 : total / list.length;
      _resources[resIdx] = _resources[resIdx].copyWith(
        avgRating: double.parse(avg.toStringAsFixed(2)),
        ratingsCount: list.length,
        updatedAt: now,
      );
    }
    return newRating;
  }

  @override
  Future<void> submitReport({
    required String reporterId,
    required String universityId,
    required String resourceId,
    required String reason,
    String? details,
  }) async {
    submittedReports.add(<String, Object?>{
      'id': _uuid.v4(),
      'reporter_id': reporterId,
      'university_id': universityId,
      'target_type': 'resource',
      'target_id': resourceId,
      'reason': reason,
      'details': details,
      'status': 'open',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}

/// Applies strict `university_id` filtering, text search, facet filters and sorting.
List<ResourceItem> applyResourceFilter(
  Iterable<ResourceItem> items, {
  required String universityId,
  required ResourceFilter filter,
}) {
  final q = filter.query.trim().toLowerCase();
  final filtered = items.where((item) {
    if (item.universityId != universityId || item.isDeleted) {
      return false;
    }
    if (item.moderationStatus != ResourceModerationStatus.approved) {
      return false;
    }
    if (filter.categoryId != null && item.categoryId != filter.categoryId) {
      return false;
    }
    if (filter.facultyId != null && item.facultyId != filter.facultyId) {
      return false;
    }
    if (filter.courseId != null && item.courseId != filter.courseId) {
      return false;
    }
    if (q.isNotEmpty) {
      final haystack = <String>[
        item.title,
        item.description ?? '',
        item.fileName,
        item.courseName ?? '',
      ].join(' ').toLowerCase();
      if (!haystack.contains(q)) {
        return false;
      }
    }
    return true;
  }).toList();

  switch (filter.sortOrder) {
    case ResourceSortOrder.newest:
      filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    case ResourceSortOrder.highestRated:
      filtered.sort((a, b) => b.avgRating.compareTo(a.avgRating));
    case ResourceSortOrder.mostDownloaded:
      filtered.sort((a, b) => b.downloadCount.compareTo(a.downloadCount));
  }
  return filtered;
}

// ---------------------------------------------------------------------------
// Minimal Firestore REST v1 JSON codecs
// ---------------------------------------------------------------------------

Map<String, Object?> _fieldFilter(String field, String op, Object value) {
  return <String, Object?>{
    'fieldFilter': <String, Object?>{
      'field': <String, Object?>{'fieldPath': field},
      'op': op,
      'value': _encodeFirestoreValue(value),
    },
  };
}

Map<String, Object?> _encodeFirestoreFields(Map<String, Object?> map) {
  return <String, Object?>{
    for (final entry in map.entries)
      entry.key: _encodeFirestoreValue(entry.value),
  };
}

Map<String, Object?> _encodeFirestoreValue(Object? value) {
  if (value == null) {
    return const <String, Object?>{'nullValue': null};
  }
  if (value is bool) {
    return <String, Object?>{'booleanValue': value};
  }
  if (value is int) {
    return <String, Object?>{'integerValue': value.toString()};
  }
  if (value is double) {
    return <String, Object?>{'doubleValue': value};
  }
  if (value is String) {
    return <String, Object?>{'stringValue': value};
  }
  if (value is List<Object?>) {
    return <String, Object?>{
      'arrayValue': <String, Object?>{
        'values': value.map(_encodeFirestoreValue).toList(growable: false),
      },
    };
  }
  return <String, Object?>{'stringValue': value.toString()};
}

Map<String, Object?> _decodeFirestoreDoc(Map<String, Object?> doc) {
  final name = (doc['name'] as String?) ?? '';
  final idFromName = name.contains('/') ? name.split('/').last : '';
  final fields =
      (doc['fields'] as Map<String, Object?>?) ?? const <String, Object?>{};
  final result = <String, Object?>{'id': idFromName};
  for (final entry in fields.entries) {
    if (entry.value is Map<String, Object?>) {
      result[entry.key] = _decodeFirestoreValue(
        entry.value! as Map<String, Object?>,
      );
    }
  }
  return result;
}

Object? _decodeFirestoreValue(Map<String, Object?> raw) {
  if (raw.containsKey('stringValue')) {
    return raw['stringValue'];
  }
  if (raw.containsKey('timestampValue')) {
    return raw['timestampValue'];
  }
  if (raw.containsKey('booleanValue')) {
    return raw['booleanValue'];
  }
  if (raw.containsKey('integerValue')) {
    return int.tryParse(raw['integerValue'].toString()) ?? 0;
  }
  if (raw.containsKey('doubleValue')) {
    return (raw['doubleValue'] as num?)?.toDouble() ?? 0.0;
  }
  if (raw.containsKey('arrayValue')) {
    final array = raw['arrayValue'] as Map<String, Object?>?;
    final values = (array?['values'] as List<Object?>?) ?? const <Object?>[];
    return values
        .whereType<Map<String, Object?>>()
        .map(_decodeFirestoreValue)
        .toList(growable: false);
  }
  return null;
}
