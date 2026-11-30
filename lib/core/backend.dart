import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Backend availability + Supabase lifecycle.
///
/// When [isConfigured] is false the app must show a clear unconfigured
/// state and must never fake authentication, payments, or persistence.
class Backend {
  Backend._();

  static bool _initialised = false;
  static bool _configured = false;
  static String? _initError;

  static bool get isConfigured => _configured;
  static bool get isInitialised => _initialised;
  static String? get initError => _initError;

  /// Human-readable status for settings / diagnostics screens.
  static String get statusLabel {
    if (_configured) return 'Connected';
    if (_initError != null) return 'Configuration error';
    return 'Not configured';
  }

  /// Safe to call multiple times. Returns true when Supabase is ready.
  static Future<bool> init() async {
    if (_initialised) return _configured;
    _initialised = true;
    if (!AppConfig.hasSupabase) {
      _configured = false;
      _initError = null;
      return false;
    }
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        // ignore: deprecated_member_use
        anonKey: AppConfig.supabaseAnonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
      _configured = true;
      _initError = null;
      return true;
    } on Exception catch (e) {
      _configured = false;
      _initError = e.toString();
      return false;
    }
  }

  static SupabaseClient get client {
    if (!_configured) {
      throw StateError(
          'Backend is not configured. Set SUPABASE_URL and SUPABASE_ANON_KEY.');
    }
    return Supabase.instance.client;
  }

  static GoTrueClient get auth => client.auth;

  /// Test seam: force a known configuration state.
  @visibleForTesting
  static void debugReset({bool configured = false, String? error}) {
    _initialised = true;
    _configured = configured;
    _initError = error;
  }
}
