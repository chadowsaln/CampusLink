import 'dart:convert';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('FastApiClient', () {
    test('resolves paths and attaches the Supabase bearer token', () async {
      http.Request? captured;
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1/',
        accessTokenProvider: () => 'jwt-token',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode(<String, dynamic>{'ok': true}),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      final result = await client.get(
        '/ai/quotas/me',
        query: <String, dynamic>{'scope': 'daily', 'limit': 10},
      );

      expect(result, isA<Ok<ApiResponse>>());
      expect(captured!.method, 'GET');
      expect(
        captured!.url.toString(),
        'https://api.campuslink.test/api/v1/ai/quotas/me?scope=daily&limit=10',
      );
      expect(captured!.headers['Authorization'], 'Bearer jwt-token');
      expect(result.valueOrNull!.jsonBody, <String, dynamic>{'ok': true});
      client.close();
    });

    test('does not send Authorization when the token is empty', () async {
      http.Request? captured;
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        accessTokenProvider: () => null,
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('{}', 200);
        }),
      );

      await client.get('health');
      expect(captured!.headers.containsKey('Authorization'), isFalse);
      client.close();
    });

    test('adds a unique idempotency key to every mutating request', () async {
      final keys = <String>[];
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient((request) async {
          keys.add(request.headers[FastApiClient.idempotencyHeader]!);
          return http.Response('{}', 200);
        }),
      );

      await client.post('ai/summarize', body: <String, dynamic>{'x': 1});
      await client.post('ai/summarize', body: <String, dynamic>{'x': 1});

      expect(keys, hasLength(2));
      expect(keys[0], isNotEmpty);
      expect(keys[1], isNotEmpty);
      expect(keys[0], isNot(keys[1]));
      client.close();
    });

    test('honours an explicitly supplied idempotency key', () async {
      http.Request? captured;
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('{}', 200);
        }),
      );

      await client.post('sync', idempotencyKey: 'fixed-key');
      expect(captured!.headers[FastApiClient.idempotencyHeader], 'fixed-key');
      client.close();
    });

    test('encodes JSON bodies with a JSON content type', () async {
      http.Request? captured;
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('{}', 200);
        }),
      );

      await client.post(
        'ai/quizzes/generate',
        body: <String, dynamic>{'document_id': 'doc-1', 'question_count': 5},
      );

      expect(captured!.headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(captured!.body), <String, dynamic>{
        'document_id': 'doc-1',
        'question_count': 5,
      });
      client.close();
    });

    test('maps 401 and 403 to AuthFailure', () async {
      var status = 401;
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{'detail': 'JWT expired'}),
            status,
          ),
        ),
      );

      final unauthorized = await client.get('private');
      expect(unauthorized.failureOrNull, isA<AuthFailure>());
      expect(unauthorized.failureOrNull!.message, 'JWT expired');
      expect(
        (unauthorized.failureOrNull! as AuthFailure).requiresReauthentication,
        isTrue,
      );

      status = 403;
      final forbidden = await client.get('private');
      expect(forbidden.failureOrNull, isA<AuthFailure>());
      expect(forbidden.failureOrNull!.code, 'forbidden');
      client.close();
    });

    test('maps 429 to QuotaExceededFailure and parses Retry-After', () async {
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{'detail': 'Quota exhausted'}),
            429,
            headers: <String, String>{'retry-after': '120'},
          ),
        ),
      );

      final result = await client.post('ai/explain', body: <String, dynamic>{});
      final failure = result.failureOrNull;
      expect(failure, isA<QuotaExceededFailure>());
      expect(
        (failure! as QuotaExceededFailure).retryAfter,
        const Duration(seconds: 120),
      );
      expect(failure.statusCode, 429);
      client.close();
    });

    test('maps 5xx to NetworkFailure', () async {
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{'detail': 'upstream down'}),
            503,
          ),
        ),
      );

      final result = await client.get('status');
      expect(result.failureOrNull, isA<NetworkFailure>());
      expect(result.failureOrNull!.statusCode, 503);
      expect(result.failureOrNull!.message, 'upstream down');
      client.close();
    });

    test('maps 422 to ValidationFailure with field errors', () async {
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{
              'detail': <Map<String, dynamic>>[
                <String, dynamic>{
                  'loc': <String>['body', 'question_count'],
                  'msg': 'must be between 1 and 20',
                },
              ],
            }),
            422,
          ),
        ),
      );

      final result = await client.post(
        'ai/quizzes/generate',
        body: <String, dynamic>{},
      );
      final failure = result.failureOrNull;
      expect(failure, isA<ValidationFailure>());
      expect((failure! as ValidationFailure).fieldErrors, <String, String>{
        'question_count': 'must be between 1 and 20',
      });
      client.close();
    });

    test('maps timeouts and transport exceptions to NetworkFailure', () async {
      final slow = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        timeout: const Duration(milliseconds: 5),
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return http.Response('{}', 200);
        }),
      );
      final timeoutResult = await slow.get('slow');
      expect(timeoutResult.failureOrNull, isA<NetworkFailure>());
      expect(timeoutResult.failureOrNull!.code, 'timeout');
      slow.close();

      final broken = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient((_) async => throw http.ClientException('down')),
      );
      final brokenResult = await broken.get('broken');
      expect(brokenResult.failureOrNull, isA<NetworkFailure>());
      broken.close();
    });

    test('returns raw text and rejects it when JSON is expected', () async {
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient((_) async => http.Response('OK', 200)),
      );

      final raw = await client.get('health');
      expect(raw.valueOrNull!.body, 'OK');

      final json = await client.getJson('health');
      expect(json.failureOrNull, isA<ValidationFailure>());
      client.close();
    });

    test('getBytes returns raw bytes for signed resource downloads', () async {
      final client = FastApiClient(
        baseUrl: 'https://api.campuslink.test/api/v1',
        httpClient: MockClient(
          (_) async => http.Response.bytes(<int>[1, 2, 3], 200),
        ),
      );

      final bytes = await client.getBytes('resources/file');
      expect(bytes.valueOrNull, <int>[1, 2, 3]);
      client.close();
    });

    test('normalises base URLs and validates empty input', () {
      final client = FastApiClient(baseUrl: 'https://example.test/');
      expect(client.baseUrl, 'https://example.test');
      client.close();
      expect(() => FastApiClient(baseUrl: '  '), throwsArgumentError);
    });
  });
}
