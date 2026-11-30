/// Lightweight result type for repository operations.
sealed class Result<T> {
  const Result();

  R when<R>({
    required R Function(T data) success,
    required R Function(AppFailure failure) failure,
  }) =>
      switch (this) {
        Success<T>(:final data) => success(data),
        Failure<T>(failure: final err) => failure(err),
      };

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Failure<T>;

  T? get dataOrNull => switch (this) {
        Success<T>(:final data) => data,
        Failure<T>() => null,
      };

  AppFailure? get failureOrNull => switch (this) {
        Failure<T>(:final failure) => failure,
        Success<T>() => null,
      };
}

final class Success<T> extends Result<T> {
  final T data;
  const Success(this.data);
}

final class Failure<T> extends Result<T> {
  final AppFailure failure;
  const Failure(this.failure);
}

/// Application-level failure with a user-safe message.
class AppFailure {
  final String message;
  final String? code;
  final Object? cause;

  const AppFailure(this.message, {this.code, this.cause});

  /// Backend / configuration is not available.
  const AppFailure.unconfigured()
      : message =
            'This feature needs backend configuration. See README → Setup.',
        code = 'unconfigured',
        cause = null;

  const AppFailure.unauthorized(
      [String msg = 'You are not authorised to perform this action.'])
      : message = msg,
        code = 'unauthorized',
        cause = null;

  const AppFailure.notFound(
      [String msg = 'The requested item was not found.'])
      : message = msg,
        code = 'not_found',
        cause = null;

  const AppFailure.network(
      [String msg = 'Network unavailable. Check your connection and try again.'])
      : message = msg,
        code = 'network',
        cause = null;

  const AppFailure.validation(String msg)
      : message = msg,
        code = 'validation',
        cause = null;

  const AppFailure.cancelled()
      : message = 'Operation cancelled.',
        code = 'cancelled',
        cause = null;

  factory AppFailure.fromObject(Object error,
      {String fallback = 'Something went wrong. Please try again.'}) {
    if (error is AppFailure) return error;
    return AppFailure(fallback, cause: error);
  }

  @override
  String toString() => 'AppFailure($code): $message';
}
