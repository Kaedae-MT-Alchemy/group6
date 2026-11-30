import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'error_codes.dart';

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

/// Application-level failure with a user-safe message and category code.
class AppFailure {
  final String message;
  final String? code;
  final Object? cause;

  const AppFailure(this.message, {this.code, this.cause});

  /// Backend configuration is missing or invalid.
  const AppFailure.unconfigured(
      [String msg =
          'Backend configuration is missing. Set SUPABASE_URL and SUPABASE_ANON_KEY (see docs/ENVIRONMENT_SETUP.md).'])
      : message = msg,
        code = ErrorCodes.unconfigured,
        cause = null;

  const AppFailure.unauthorized(
      [String msg = 'Sign in or use an authorised account for this action.'])
      : message = msg,
        code = ErrorCodes.unauthorized,
        cause = null;

  const AppFailure.notFound(
      [String msg = 'The requested item was not found.'])
      : message = msg,
        code = ErrorCodes.notFound,
        cause = null;

  const AppFailure.network(
      [String msg =
          'Backend is temporarily unreachable. Check your connection and retry.'])
      : message = msg,
        code = ErrorCodes.network,
        cause = null;

  const AppFailure.database(
      [String msg = 'A database error prevented this operation.'])
      : message = msg,
        code = ErrorCodes.database,
        cause = null;

  const AppFailure.validation(String msg)
      : message = msg,
        code = ErrorCodes.validation,
        cause = null;

  const AppFailure.cancelled()
      : message = 'Operation cancelled.',
        code = ErrorCodes.cancelled,
        cause = null;

  bool get isUnconfigured =>
      code == ErrorCodes.unconfigured || code == ErrorCodes.invalidConfig;
  bool get isNetwork => code == ErrorCodes.network;
  bool get isUnauthorized =>
      code == ErrorCodes.unauthorized || code == ErrorCodes.forbidden;

  factory AppFailure.fromObject(Object error,
      {String fallback = 'Something went wrong. Please try again.'}) {
    if (error is AppFailure) return error;

    if (error is AuthException) {
      final status = error.statusCode;
      if (status == '429') {
        return AppFailure(
          'Too many attempts. Please wait a moment and try again.',
          code: ErrorCodes.rateLimited,
          cause: error,
        );
      }
      if (status == '401' || status == '403') {
        return AppFailure(error.message,
            code: ErrorCodes.unauthorized, cause: error);
      }
      if (error.message.toLowerCase().contains('network') ||
          error.message.toLowerCase().contains('socket') ||
          error.message.toLowerCase().contains('failed host lookup')) {
        return AppFailure.network();
      }
      return AppFailure(error.message, code: status ?? 'auth', cause: error);
    }

    if (error is PostgrestException) {
      final pgCode = error.code;
      if (pgCode == '42501' || pgCode == 'PGRST301') {
        return const AppFailure.unauthorized(
            'You do not have permission to access this resource.');
      }
      if (pgCode == 'PGRST116') {
        return const AppFailure.notFound();
      }
      if (pgCode == '23505') {
        return AppFailure(
          'This record already exists.',
          code: ErrorCodes.conflict,
          cause: error,
        );
      }
      if (pgCode == '23514' || pgCode == '22P02' || pgCode == 'P0001') {
        return AppFailure(
          error.message.isNotEmpty ? error.message : fallback,
          code: ErrorCodes.validation,
          cause: error,
        );
      }
      return AppFailure(
        error.message.isNotEmpty ? error.message : fallback,
        code: ErrorCodes.database,
        cause: error,
      );
    }

    if (error is TimeoutException) {
      return const AppFailure.network(
          'The request timed out. Check your connection and retry.');
    }

    final text = error.toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('clientexception') ||
        text.contains('failed host lookup') ||
        text.contains('connection refused') ||
        text.contains('network is unreachable') ||
        text.contains('xmlhttprequest error')) {
      return const AppFailure.network();
    }

    return AppFailure(fallback, cause: error);
  }

  @override
  String toString() => 'AppFailure($code): $message';
}
