import 'dart:async';
import 'dart:convert';

import 'package:campuslink_core/src/result/app_failure.dart';
import 'package:campuslink_core/src/result/result.dart';
import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:uuid/uuid.dart';

/// Provides the current Supabase access token. Returning `null` means the user
/// is signed out; the request is still sent so public endpoints keep working.
typedef AccessTokenProvider = FutureOr<String?> Function();

/// A decoded HTTP response returned by [FastApiClient].
@immutable
class ApiResponse {
  const ApiResponse({
    required this.statusCode,
    required this.body,
    this.headers = const <String, String>{},
  });

  final int statusCode;

  /// Decoded JSON (`Map`/`List`) or the raw response body when not JSON.
  final Object? body;

  final Map<String, String> headers;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;

  Map<String, dynamic>? get jsonBody {
    final decoded = body;
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  List<dynamic>? get jsonList {
    final decoded = body;
    return decoded is List<dynamic> ? decoded : null;
  }
}

/// HTTP client for the CampusLink FastAPI gateway (`/api/v1`).
///
/// Responsibilities:
/// - Prefix every path with the configured base URL.
/// - Attach `Authorization: Bearer <SUPABASE_ACCESS_TOKEN>` automatically.
/// - Attach a fresh `X-Idempotency-Key` UUID to every mutating request.
/// - Normalise HTTP/network errors into [AppFailure] subclasses (401, 403, 429,
///   5xx, timeouts, offline) so callers never touch raw exceptions.
///
/// The client is intentionally transport-only: it knows nothing about business
/// models. Typed repositories (Tracks 04/05/06) decode [ApiResponse.body].
class FastApiClient {
  FastApiClient({
    required String baseUrl,
    http.Client? httpClient,
    this.accessTokenProvider,
    this.timeout = const Duration(seconds: 30),
    this.defaultHeaders = const <String, String>{},
    Uuid? uuid,
  }) : _baseUrl = _normalizeBaseUrl(baseUrl),
       _http = httpClient ?? http.Client(),
       _uuid = uuid ?? const Uuid();

  static const String idempotencyHeader = 'X-Idempotency-Key';
  static const String authorizationHeader = 'Authorization';

  final String _baseUrl;
  final http.Client _http;
  final Uuid _uuid;

  final AccessTokenProvider? accessTokenProvider;
  final Duration timeout;
  final Map<String, String> defaultHeaders;

  String get baseUrl => _baseUrl;

  Future<Result<ApiResponse>> get(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
    Map<String, String>? headers,
  }) {
    return _send(
      'GET',
      path,
      query: query,
      authenticated: authenticated,
      headers: headers,
      mutating: false,
    );
  }

  Future<Result<ApiResponse>> getRaw(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
    Map<String, String>? headers,
  }) {
    return _send(
      'GET',
      path,
      query: query,
      authenticated: authenticated,
      headers: headers,
      mutating: false,
      rawBytes: true,
    );
  }

  Future<Result<ApiResponse>> post(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool authenticated = true,
    String? idempotencyKey,
    bool autoIdempotencyKey = true,
    Map<String, String>? headers,
  }) {
    return _send(
      'POST',
      path,
      body: body,
      query: query,
      authenticated: authenticated,
      idempotencyKey: idempotencyKey,
      autoIdempotencyKey: autoIdempotencyKey,
      headers: headers,
      mutating: true,
    );
  }

  Future<Result<ApiResponse>> patch(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool authenticated = true,
    String? idempotencyKey,
    bool autoIdempotencyKey = true,
    Map<String, String>? headers,
  }) {
    return _send(
      'PATCH',
      path,
      body: body,
      query: query,
      authenticated: authenticated,
      idempotencyKey: idempotencyKey,
      autoIdempotencyKey: autoIdempotencyKey,
      headers: headers,
      mutating: true,
    );
  }

  Future<Result<ApiResponse>> put(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool authenticated = true,
    String? idempotencyKey,
    bool autoIdempotencyKey = true,
    Map<String, String>? headers,
  }) {
    return _send(
      'PUT',
      path,
      body: body,
      query: query,
      authenticated: authenticated,
      idempotencyKey: idempotencyKey,
      autoIdempotencyKey: autoIdempotencyKey,
      headers: headers,
      mutating: true,
    );
  }

  Future<Result<ApiResponse>> delete(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool authenticated = true,
    String? idempotencyKey,
    bool autoIdempotencyKey = true,
    Map<String, String>? headers,
  }) {
    return _send(
      'DELETE',
      path,
      body: body,
      query: query,
      authenticated: authenticated,
      idempotencyKey: idempotencyKey,
      autoIdempotencyKey: autoIdempotencyKey,
      headers: headers,
      mutating: true,
    );
  }

  Future<Result<Map<String, dynamic>>> getJson(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
  }) async {
    return (await get(
      path,
      query: query,
      authenticated: authenticated,
    )).flatMap(_expectJsonObject);
  }

  Future<Result<Map<String, dynamic>>> postJson(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool authenticated = true,
    String? idempotencyKey,
    bool autoIdempotencyKey = true,
  }) async {
    return (await post(
      path,
      body: body,
      query: query,
      authenticated: authenticated,
      idempotencyKey: idempotencyKey,
      autoIdempotencyKey: autoIdempotencyKey,
    )).flatMap(_expectJsonObject);
  }

  Future<Result<List<int>>> getBytes(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
  }) async {
    final response = await getRaw(
      path,
      query: query,
      authenticated: authenticated,
    );
    return response.flatMap((value) {
      final body = value.body;
      if (body is List<int>) {
        return Ok<List<int>>(body);
      }
      return const Err<List<int>>(
        ValidationFailure(
          'Expected a binary response body.',
          code: 'unexpected_content_type',
        ),
      );
    });
  }

  Future<Result<ApiResponse>> _send(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool authenticated = true,
    String? idempotencyKey,
    bool autoIdempotencyKey = true,
    Map<String, String>? headers,
    required bool mutating,
    bool rawBytes = false,
  }) async {
    final requestHeaders = <String, String>{
      'Accept': 'application/json',
      ...defaultHeaders,
      ...?headers,
    };
    if (body != null && body is! String && body is! List<int>) {
      requestHeaders['Content-Type'] = 'application/json; charset=utf-8';
    }

    if (authenticated) {
      final token = await Future<String?>.value(accessTokenProvider?.call());
      if (token != null && token.trim().isNotEmpty) {
        requestHeaders[authorizationHeader] = 'Bearer ${token.trim()}';
      }
    }

    if (mutating && autoIdempotencyKey) {
      final key = idempotencyKey?.trim();
      requestHeaders[idempotencyHeader] = key == null || key.isEmpty
          ? _uuid.v4()
          : key;
    }

    final uri = _resolve(path, query);

    try {
      final http.Response response;
      switch (method) {
        case 'GET':
          response = await _http
              .get(uri, headers: requestHeaders)
              .timeout(timeout);
        case 'POST':
          response = await _http
              .post(uri, headers: requestHeaders, body: _encodeBody(body))
              .timeout(timeout);
        case 'PATCH':
          response = await _http
              .patch(uri, headers: requestHeaders, body: _encodeBody(body))
              .timeout(timeout);
        case 'PUT':
          response = await _http
              .put(uri, headers: requestHeaders, body: _encodeBody(body))
              .timeout(timeout);
        case 'DELETE':
          response = await _http
              .delete(uri, headers: requestHeaders, body: _encodeBody(body))
              .timeout(timeout);
        default:
          return Err<ApiResponse>(
            ValidationFailure('Unsupported HTTP method: $method'),
          );
      }

      final decoded = _decodeBody(response, rawBytes: rawBytes);
      final apiResponse = ApiResponse(
        statusCode: response.statusCode,
        body: decoded,
        headers: response.headers,
      );

      if (apiResponse.isSuccess) {
        return Ok<ApiResponse>(apiResponse);
      }
      return Err<ApiResponse>(
        failureForResponse(
          response.statusCode,
          body: decoded,
          headers: response.headers,
        ),
      );
    } on TimeoutException catch (error, stackTrace) {
      return Err<ApiResponse>(
        NetworkFailure(
          'The request timed out. Check your connection and try again.',
          code: 'timeout',
          cause: error,
          stackTrace: stackTrace,
        ),
      );
    } on http.ClientException catch (error, stackTrace) {
      return Err<ApiResponse>(
        NetworkFailure(
          'Could not reach CampusLink services. Check your connection.',
          cause: error,
          stackTrace: stackTrace,
        ),
      );
    } catch (error, stackTrace) {
      return Err<ApiResponse>(
        NetworkFailure(
          'Unexpected network error. Please try again.',
          cause: error,
          stackTrace: stackTrace,
        ),
      );
    }
  }

  /// Converts a non-2xx HTTP response into the domain failure hierarchy.
  ///
  /// Public so feature repositories and tests can reuse the exact mapping when
  /// they issue requests through Supabase's own client.
  AppFailure failureForResponse(
    int statusCode, {
    Object? body,
    Map<String, String> headers = const <String, String>{},
  }) {
    final detail = _extractDetail(body);
    switch (statusCode) {
      case 401:
        return AuthFailure(
          detail ?? 'Your session expired. Please sign in again.',
          statusCode: statusCode,
        );
      case 403:
        return AuthFailure(
          detail ?? 'You do not have permission to perform this action.',
          code: 'forbidden',
          statusCode: statusCode,
        );
      case 429:
        return QuotaExceededFailure(
          detail ?? 'Daily AI quota exceeded. Try again tomorrow.',
          statusCode: statusCode,
          retryAfter: _parseRetryAfter(headers['retry-after']),
        );
      case 500:
      case 502:
      case 503:
      case 504:
        return NetworkFailure(
          detail ?? 'The server is temporarily unavailable. Please retry.',
          code: 'server_error',
          statusCode: statusCode,
          retryAfter: _parseRetryAfter(headers['retry-after']),
        );
      default:
        return ValidationFailure(
          detail ?? 'The request could not be processed.',
          statusCode: statusCode,
          fieldErrors: _extractFieldErrors(body),
        );
    }
  }

  /// Releases the underlying HTTP client. Do not reuse the instance afterwards.
  void close() => _http.close();

  Uri _resolve(String path, Map<String, dynamic>? query) {
    var uri = Uri.parse(
      '$_baseUrl/',
    ).resolve(path.replaceFirst(RegExp(r'^/+'), ''));
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(
        queryParameters: <String, String>{
          ...uri.queryParameters,
          for (final entry in query.entries)
            if (entry.value != null) entry.key: entry.value.toString(),
        },
      );
    }
    return uri;
  }

  static String _normalizeBaseUrl(String baseUrl) {
    final trimmed = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      throw ArgumentError.value(baseUrl, 'baseUrl', 'must not be empty');
    }
    return trimmed;
  }

  static Object? _encodeBody(Object? body) {
    if (body == null || body is String || body is List<int>) {
      return body;
    }
    return jsonEncode(body);
  }

  static Object? _decodeBody(http.Response response, {bool rawBytes = false}) {
    if (response.bodyBytes.isEmpty) {
      return null;
    }
    if (rawBytes) {
      return response.bodyBytes;
    }
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (text.trim().isEmpty) {
      return null;
    }
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }

  static Result<Map<String, dynamic>> _expectJsonObject(ApiResponse response) {
    final body = response.body;
    if (body is Map<String, dynamic>) {
      return Ok<Map<String, dynamic>>(body);
    }
    return const Err<Map<String, dynamic>>(
      ValidationFailure(
        'Expected a JSON object in the response.',
        code: 'unexpected_content_type',
      ),
    );
  }

  static String? _extractDetail(Object? body) {
    if (body is Map<String, dynamic>) {
      final detail = body['detail'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail.trim();
      }
      if (detail is List<dynamic>) {
        final messages = detail
            .whereType<Map<String, dynamic>>()
            .map((item) => item['msg'])
            .whereType<String>()
            .where((message) => message.trim().isNotEmpty)
            .toList();
        if (messages.isNotEmpty) {
          return messages.join('; ');
        }
      }
      final message = body['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    }
    return null;
  }

  static Map<String, String> _extractFieldErrors(Object? body) {
    if (body is! Map<String, dynamic>) {
      return const <String, String>{};
    }
    final detail = body['detail'];
    if (detail is! List<dynamic>) {
      return const <String, String>{};
    }
    final result = <String, String>{};
    for (final item in detail.whereType<Map<String, dynamic>>()) {
      final location = item['loc'];
      final message = item['msg'];
      if (message is! String) {
        continue;
      }
      final field = location is List<dynamic> && location.isNotEmpty
          ? location.last.toString()
          : '_';
      result.putIfAbsent(field, () => message);
    }
    return result;
  }

  static Duration? _parseRetryAfter(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    final seconds = int.tryParse(value.trim());
    if (seconds != null) {
      return Duration(seconds: seconds);
    }
    final date = DateTime.tryParse(value);
    if (date != null) {
      final delta = date.difference(DateTime.now().toUtc());
      return delta.isNegative ? Duration.zero : delta;
    }
    return null;
  }
}
