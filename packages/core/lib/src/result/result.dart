import 'dart:async';

import 'package:campuslink_core/src/result/app_failure.dart';
import 'package:meta/meta.dart';

/// A functional result: either [Ok] with a value or [Err] with an [AppFailure].
///
/// The codebase deliberately avoids throwing across layer boundaries. Use
/// [Result.guard] at the edge of third-party code and pattern-match in the
/// presentation layer:
///
/// ```dart
/// switch (result) {
///   case Ok(value: final quiz): renderQuiz(quiz);
///   case Err(failure: final failure): renderError(failure);
/// }
/// ```
@immutable
sealed class Result<T> {
  const Result();

  const factory Result.ok(T value) = Ok<T>;
  const factory Result.err(AppFailure failure) = Err<T>;

  /// Runs [body] and converts any thrown error into a [StorageFailure].
  ///
  /// Pass [onError] to map domain exceptions to a more specific failure.
  static Future<Result<T>> guard<T>(
    FutureOr<T> Function() body, {
    AppFailure Function(Object error, StackTrace stackTrace)? onError,
  }) async {
    try {
      return Ok<T>(await body());
    } on AppFailure catch (error) {
      return Err<T>(error);
    } catch (error, stackTrace) {
      return Err<T>(
        onError?.call(error, stackTrace) ??
            StorageFailure(
              error.toString(),
              cause: error,
              stackTrace: stackTrace,
            ),
      );
    }
  }

  bool get isOk => this is Ok<T>;

  bool get isErr => this is Err<T>;

  T? get valueOrNull => switch (this) {
    Ok<T>(:final value) => value,
    Err<T>() => null,
  };

  AppFailure? get failureOrNull => switch (this) {
    Ok<T>() => null,
    Err<T>(:final failure) => failure,
  };

  /// The value or [fallback] when this is an [Err].
  T getOrElse(T fallback) => valueOrNull ?? fallback;

  /// The value, or throws the failure. Only use in tests or `main`.
  T get requireValue => switch (this) {
    Ok<T>(:final value) => value,
    Err<T>(:final failure) => throw StateError(failure.toString()),
  };

  R fold<R>(R Function(T value) onOk, R Function(AppFailure failure) onErr) =>
      switch (this) {
        Ok<T>(:final value) => onOk(value),
        Err<T>(:final failure) => onErr(failure),
      };

  Result<R> map<R>(R Function(T value) transform) => switch (this) {
    Ok<T>(:final value) => Ok<R>(transform(value)),
    Err<T>(:final failure) => Err<R>(failure),
  };

  Result<R> flatMap<R>(Result<R> Function(T value) transform) => switch (this) {
    Ok<T>(:final value) => transform(value),
    Err<T>(:final failure) => Err<R>(failure),
  };

  /// Recovers from a failure by returning a successful fallback value.
  Result<T> recover(T Function(AppFailure failure) recover) => switch (this) {
    Ok<T>() => this,
    Err<T>(:final failure) => Ok<T>(recover(failure)),
  };
}

@immutable
final class Ok<T> extends Result<T> {
  const Ok(this.value);

  final T value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Ok<T> &&
          runtimeType == other.runtimeType &&
          value == other.value;

  @override
  int get hashCode => Object.hash(runtimeType, value);

  @override
  String toString() => 'Ok<$T>($value)';
}

@immutable
final class Err<T> extends Result<T> {
  const Err(this.failure);

  final AppFailure failure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Err<T> &&
          runtimeType == other.runtimeType &&
          failure == other.failure;

  @override
  int get hashCode => Object.hash(runtimeType, failure);

  @override
  String toString() => 'Err<$T>($failure)';
}
