import 'package:campuslink_core/src/result/app_failure.dart';
import 'package:campuslink_core/src/result/result.dart';
import 'package:campuslink_core/src/env/env_platform_stub.dart'
    if (dart.library.io) 'package:campuslink_core/src/env/env_platform_io.dart'
    if (dart.library.js_interop) 'package:campuslink_core/src/env/env_platform_web.dart';
import 'package:meta/meta.dart';

/// Runtime configuration for CampusLink.
///
/// Values are resolved in this order:
/// 1. Explicit constructor / [fromMap] values.
/// 2. Compile-time `--dart-define` values (`SUPABASE_URL`, ...).
/// 3. Process environment variables (native platforms only).
///
/// Never commit real keys. `SUPABASE_ANON_KEY` is safe to ship; the FastAPI
/// server keeps the service-role key and AI provider keys server-side.
@immutable
class AppEnv {
  const AppEnv({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    this.fastApiBaseUrl = defaultFastApiBaseUrl,
    this.environment = 'development',
    this.enableVerboseLogging = false,
  });

  static const String defaultFastApiBaseUrl = 'http://localhost:8000/api/v1';

  static const String _defineSupabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
  );
  static const String _defineSupabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );
  static const String _defineFastApiBaseUrl = String.fromEnvironment(
    'FASTAPI_BASE_URL',
  );
  static const String _defineEnvironment = String.fromEnvironment('APP_ENV');
  static const bool _defineVerbose = bool.fromEnvironment('VERBOSE_LOGGING');

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String fastApiBaseUrl;
  final String environment;

  /// When true, integration layers may log request metadata (never tokens).
  final bool enableVerboseLogging;

  bool get isProduction => environment.toLowerCase() == 'production';

  bool get isConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  /// Reads the platform environment, falling back to `--dart-define`.
  ///
  /// Throws a [StateError] listing every missing required key so startup fails
  /// fast instead of issuing unauthenticated requests.
  factory AppEnv.fromEnvironment() {
    final env = AppEnv(
      supabaseUrl: _firstNonEmpty(
        _defineSupabaseUrl,
        readPlatformEnvironment('SUPABASE_URL'),
      ),
      supabaseAnonKey: _firstNonEmpty(
        _defineSupabaseAnonKey,
        readPlatformEnvironment('SUPABASE_ANON_KEY'),
      ),
      fastApiBaseUrl: _firstNonEmpty(
        _defineFastApiBaseUrl,
        readPlatformEnvironment('FASTAPI_BASE_URL'),
        defaultFastApiBaseUrl,
      ),
      environment: _firstNonEmpty(
        _defineEnvironment,
        readPlatformEnvironment('APP_ENV'),
        'development',
      ),
      enableVerboseLogging:
          _defineVerbose ||
          readPlatformEnvironment('VERBOSE_LOGGING') == 'true',
    );
    final missing = env.missingRequiredKeys;
    if (missing.isNotEmpty) {
      throw StateError(
        'Missing CampusLink environment configuration: ${missing.join(', ')}. '
        'Provide them with --dart-define or environment variables.',
      );
    }
    return env;
  }

  /// Non-throwing variant used by splash/diagnostics screens and tests.
  static Result<AppEnv> tryFromEnvironment() {
    try {
      return Ok<AppEnv>(AppEnv.fromEnvironment());
    } on StateError catch (error) {
      return Err<AppEnv>(
        ValidationFailure(error.message, code: 'missing_environment'),
      );
    }
  }

  /// Builds an environment from an arbitrary map, e.g. a `.env` loader.
  factory AppEnv.fromMap(Map<String, String?> values) {
    return AppEnv(
      supabaseUrl: values['SUPABASE_URL'] ?? '',
      supabaseAnonKey: values['SUPABASE_ANON_KEY'] ?? '',
      fastApiBaseUrl: _firstNonEmpty(
        values['FASTAPI_BASE_URL'],
        defaultFastApiBaseUrl,
      ),
      environment: _firstNonEmpty(values['APP_ENV'], 'development'),
      enableVerboseLogging: values['VERBOSE_LOGGING'] == 'true',
    );
  }

  List<String> get missingRequiredKeys {
    return <String>[
      if (supabaseUrl.trim().isEmpty) 'SUPABASE_URL',
      if (supabaseAnonKey.trim().isEmpty) 'SUPABASE_ANON_KEY',
    ];
  }

  /// Base URL always ends with `/api/v1` exactly once.
  String get normalizedFastApiBaseUrl {
    final trimmed = fastApiBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      return defaultFastApiBaseUrl;
    }
    return trimmed.endsWith('/api/v1') ? trimmed : '$trimmed/api/v1';
  }

  AppEnv copyWith({
    String? supabaseUrl,
    String? supabaseAnonKey,
    String? fastApiBaseUrl,
    String? environment,
    bool? enableVerboseLogging,
  }) {
    return AppEnv(
      supabaseUrl: supabaseUrl ?? this.supabaseUrl,
      supabaseAnonKey: supabaseAnonKey ?? this.supabaseAnonKey,
      fastApiBaseUrl: fastApiBaseUrl ?? this.fastApiBaseUrl,
      environment: environment ?? this.environment,
      enableVerboseLogging: enableVerboseLogging ?? this.enableVerboseLogging,
    );
  }

  @override
  String toString() =>
      'AppEnv(environment: $environment, '
      'supabaseUrl: ${supabaseUrl.isEmpty ? '<unset>' : supabaseUrl}, '
      'fastApiBaseUrl: $normalizedFastApiBaseUrl)';
}

String _firstNonEmpty(String? first, [String? second, String? third]) {
  for (final candidate in <String?>[first, second, third]) {
    if (candidate != null && candidate.trim().isNotEmpty) {
      return candidate.trim();
    }
  }
  return '';
}
