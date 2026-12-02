import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugPrint, kDebugMode, visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Explicit lifecycle states for the backend connection.
///
/// Distinguishes missing/invalid build-time configuration from initialization
/// failures and transient network/server unreachability.
enum BackendStatus {
  initializing,
  configurationMissing,
  configurationInvalid,
  initializationError,
  configured,
  connected,
  unavailable,
  error,
}

/// Backend availability + Supabase lifecycle.
///
/// When [isConfigured] is false the app must surface the exact reason
/// (missing config vs invalid config vs initialization error) and must
/// never fake authentication, payments, or persistence.
class Backend {
  Backend._();

  static BackendStatus _status = BackendStatus.initializing;
  static ConfigValidationResult _validation = AppConfig.validate();
  static String? _errorMessage;
  static DateTime? _lastCheckedAt;
  static bool _supabaseInitialized = false;

  static BackendStatus get status => _status;
  static ConfigValidationResult get validation => _validation;
  static String? get initError => _errorMessage;
  static DateTime? get lastCheckedAt => _lastCheckedAt;

  static bool get isInitialised => _status != BackendStatus.initializing;

  /// True whenever Supabase client was initialized with valid configuration,
  /// even if the backend is temporarily unreachable over the network.
  static bool get isConfigured =>
      _status == BackendStatus.configured ||
      _status == BackendStatus.connected ||
      _status == BackendStatus.unavailable;

  static bool get isConnected => _status == BackendStatus.connected;
  static bool get isUnavailable => _status == BackendStatus.unavailable;

  static bool get hasConfigProblem =>
      _status == BackendStatus.configurationMissing ||
      _status == BackendStatus.configurationInvalid;

  /// Human-readable status label for banners and diagnostics screens.
  static String get statusLabel => switch (_status) {
        BackendStatus.initializing => 'Initializing',
        BackendStatus.configurationMissing => 'Configuration missing',
        BackendStatus.configurationInvalid => 'Configuration invalid',
        BackendStatus.initializationError => 'Initialization failed',
        BackendStatus.configured => 'Configured',
        BackendStatus.connected => 'Connected',
        BackendStatus.unavailable => 'Temporarily unavailable',
        BackendStatus.error => 'Backend error',
      };

  /// Safe user-facing status explanation (never leaks keys or CLI instructions).
  static String get diagnosticMessage => switch (_status) {
        BackendStatus.initializing => 'Connecting to Alchemy360 services…',
        BackendStatus.configurationMissing ||
        BackendStatus.configurationInvalid =>
          'Live cloud services are currently unavailable. Public information remains accessible while backend setup completes.',
        BackendStatus.initializationError =>
          'Cloud services failed to initialize. Please retry in a moment.',
        BackendStatus.configured =>
          'Alchemy360 services configured (${AppConfig.environment.wireName}).',
        BackendStatus.connected =>
          'Connected to Alchemy360 services (${AppConfig.environment.wireName}).',
        BackendStatus.unavailable =>
          'Service temporarily unavailable. Check your internet connection and retry.',
        BackendStatus.error =>
          'Service encountered an error. Please try again shortly.',
      };

  /// Safe to call multiple times. Initializes Supabase if configuration is valid,
  /// then runs a non-blocking reachability probe.
  static Future<bool> init({bool force = false}) async {
    if (!force && _status != BackendStatus.initializing) {
      return isConfigured;
    }

    _status = BackendStatus.initializing;
    _validation = AppConfig.validate();
    _errorMessage = null;

    if (!_validation.isValid) {
      _status = _validation.hasInvalid
          ? BackendStatus.configurationInvalid
          : BackendStatus.configurationMissing;
      _errorMessage = _validation.summary;
      if (kDebugMode) {
        debugPrint(
          '[Backend] ${_validation.summary}. '
          'Pass --dart-define-from-file=config/dev.json for local live backend.',
        );
      }
      return false;
    }

    try {
      if (!_supabaseInitialized) {
        await Supabase.initialize(
          url: AppConfig.supabaseUrl.trim(),
          // ignore: deprecated_member_use
          anonKey: AppConfig.supabaseAnonKey.trim(),
          authOptions: const FlutterAuthClientOptions(
            authFlowType: AuthFlowType.pkce,
          ),
        );
        _supabaseInitialized = true;
      }
      _status = BackendStatus.configured;
      await checkHealth();
      return true;
    } on Exception catch (e) {
      _status = BackendStatus.initializationError;
      _errorMessage = 'Supabase initialization failed: ${e.toString()}';
      return false;
    }
  }

  /// Probes the configured Supabase instance to distinguish network
  /// unavailability from missing configuration.
  static Future<BackendStatus> checkHealth() async {
    if (!isConfigured && !_supabaseInitialized) {
      return _status;
    }
    _lastCheckedAt = DateTime.now().toUtc();
    try {
      await Supabase.instance.client
          .from('courses')
          .select('id')
          .limit(1)
          .timeout(const Duration(seconds: 6));
      _status = BackendStatus.connected;
      _errorMessage = null;
    } on TimeoutException {
      _status = BackendStatus.unavailable;
      _errorMessage = 'Backend connection timed out. Check your network and retry.';
    } on PostgrestException catch (e) {
      // A Postgrest response proves the server is reachable even if schema/RLS rejects.
      _status = BackendStatus.connected;
      _errorMessage = e.message;
    } on Exception catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('socket') ||
          msg.contains('failed host lookup') ||
          msg.contains('clientexception') ||
          msg.contains('xmlhttprequest') ||
          msg.contains('network') ||
          msg.contains('connection')) {
        _status = BackendStatus.unavailable;
        _errorMessage =
            'Backend is configured, but could not be reached. Check internet connectivity.';
      } else {
        _status = BackendStatus.error;
        _errorMessage = e.toString();
      }
    }
    return _status;
  }

  /// Retries initialization (if failed/uninitialized) or connectivity probe.
  static Future<BackendStatus> retry() async {
    if (!_supabaseInitialized) {
      await init(force: true);
      return _status;
    }
    return checkHealth();
  }

  static SupabaseClient get client {
    if (!isConfigured) {
      throw StateError(diagnosticMessage);
    }
    return Supabase.instance.client;
  }

  static GoTrueClient get auth => client.auth;

  /// Test seam: force a known configuration/connection state.
  @visibleForTesting
  static void debugReset({
    bool configured = false,
    BackendStatus? status,
    String? error,
    ConfigValidationResult? validation,
  }) {
    _status = status ??
        (configured
            ? BackendStatus.connected
            : BackendStatus.configurationMissing);
    _errorMessage = error;
    _validation = validation ?? AppConfig.validate();
    _supabaseInitialized = configured;
  }
}
