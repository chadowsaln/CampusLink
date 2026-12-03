import 'package:campuslink_core/campuslink_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Result', () {
    test('fold, map and flatMap operate on Ok', () {
      const Result<int> result = Ok<int>(2);
      expect(result.isOk, isTrue);
      expect(result.isErr, isFalse);
      expect(result.valueOrNull, 2);
      expect(result.failureOrNull, isNull);
      expect(result.fold((value) => value * 3, (_) => -1), 6);
      expect(result.map((value) => 'v$value').valueOrNull, 'v2');
      expect(result.flatMap((value) => Ok<int>(value + 1)).valueOrNull, 3);
    });

    test('propagates Err through map and flatMap', () {
      const Err<int> result = Err<int>(ValidationFailure('bad'));
      expect(result.isOk, isFalse);
      expect(result.valueOrNull, isNull);
      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(
        result.map((value) => value * 3).failureOrNull,
        isA<ValidationFailure>(),
      );
      expect(
        result.flatMap((value) => Ok<int>(value)).failureOrNull,
        isA<ValidationFailure>(),
      );
    });

    test(
      'guard converts thrown errors into StorageFailure by default',
      () async {
        final result = await Result.guard<int>(
          () async => throw StateError('disk'),
        );
        expect(result.failureOrNull, isA<StorageFailure>());
        expect(result.failureOrNull!.cause, isA<StateError>());
      },
    );

    test('guard preserves AppFailure and honours onError', () async {
      final preserved = await Result.guard<int>(
        () async => throw const NetworkFailure('offline'),
      );
      expect(preserved.failureOrNull, isA<NetworkFailure>());

      final mapped = await Result.guard<int>(
        () async => throw ArgumentError('bad'),
        onError: (error, stackTrace) =>
            ValidationFailure(error.toString(), stackTrace: stackTrace),
      );
      expect(mapped.failureOrNull, isA<ValidationFailure>());
    });

    test('getOrElse and requireValue behave predictably', () {
      const Result<int> ok = Ok<int>(5);
      const Result<int> err = Err<int>(NetworkFailure('down'));
      expect(ok.getOrElse(0), 5);
      expect(err.getOrElse(0), 0);
      expect(ok.requireValue, 5);
      expect(() => err.requireValue, throwsStateError);
    });
  });

  group('AppEnv', () {
    test('reads values from a map and normalises the FastAPI URL', () {
      final env = AppEnv.fromMap(<String, String?>{
        'SUPABASE_URL': 'https://project.supabase.co',
        'SUPABASE_ANON_KEY': 'anon',
        'FASTAPI_BASE_URL': 'https://api.campuslink.app/',
        'APP_ENV': 'production',
        'VERBOSE_LOGGING': 'true',
      });

      expect(env.isConfigured, isTrue);
      expect(env.isProduction, isTrue);
      expect(env.enableVerboseLogging, isTrue);
      expect(env.normalizedFastApiBaseUrl, 'https://api.campuslink.app/api/v1');
      expect(env.toString(), isNot(contains('anon')));
    });

    test('reports every missing required key', () {
      final env = AppEnv.fromMap(<String, String?>{
        'FASTAPI_BASE_URL': 'http://localhost:8000',
      });
      expect(env.isConfigured, isFalse);
      expect(env.missingRequiredKeys, <String>[
        'SUPABASE_URL',
        'SUPABASE_ANON_KEY',
      ]);
    });

    test('does not append /api/v1 twice', () {
      const env = AppEnv(
        supabaseUrl: 'u',
        supabaseAnonKey: 'k',
        fastApiBaseUrl: 'https://api.test/api/v1/',
      );
      expect(env.normalizedFastApiBaseUrl, 'https://api.test/api/v1');
    });

    test('tryFromEnvironment returns a ValidationFailure when unset', () {
      final result = AppEnv.tryFromEnvironment();
      if (result.isErr) {
        expect(result.failureOrNull, isA<ValidationFailure>());
        expect(result.failureOrNull!.code, 'missing_environment');
      } else {
        // CI may inject real university test keys; both outcomes are valid.
        expect(result.valueOrNull!.isConfigured, isTrue);
      }
    });
  });

  group('ConnectivityStatus', () {
    test('maps platform results to online/offline', () {
      expect(
        ConnectivityStatus.fromResults(<Object?>[]),
        ConnectivityStatus.offline,
      );
      expect(
        ConnectivityStatus.fromResults(<Object?>['ConnectivityResult.none']),
        ConnectivityStatus.offline,
      );
      expect(
        ConnectivityStatus.fromResults(<Object?>[
          'ConnectivityResult.none',
          'ConnectivityResult.wifi',
        ]),
        ConnectivityStatus.online,
      );
    });
  });
}
