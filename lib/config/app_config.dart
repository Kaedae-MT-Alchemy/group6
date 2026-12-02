/// Environment profiles supported by Alchemy360.
enum AppEnvironment {
  development('dev'),
  testing('test'),
  staging('staging'),
  production('production');

  const AppEnvironment(this.wireName);
  final String wireName;

  static AppEnvironment parse(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'test':
      case 'testing':
        return AppEnvironment.testing;
      case 'stage':
      case 'staging':
        return AppEnvironment.staging;
      case 'prod':
      case 'production':
        return AppEnvironment.production;
      default:
        return AppEnvironment.development;
    }
  }
}

/// Result of validating build-time environment configuration.
class ConfigValidationResult {
  final List<String> missingKeys;
  final List<String> invalidKeys;

  const ConfigValidationResult({
    this.missingKeys = const [],
    this.invalidKeys = const [],
  });

  bool get isValid => missingKeys.isEmpty && invalidKeys.isEmpty;
  bool get hasMissing => missingKeys.isNotEmpty;
  bool get hasInvalid => invalidKeys.isNotEmpty;

  String get summary {
    final parts = <String>[];
    if (missingKeys.isNotEmpty) {
      parts.add('Missing: ${missingKeys.join(', ')}');
    }
    if (invalidKeys.isNotEmpty) {
      parts.add('Invalid: ${invalidKeys.join(', ')}');
    }
    return parts.isEmpty ? 'Configuration valid' : parts.join(' · ');
  }
}

/// Environment-based application configuration.
///
/// Values are injected at build/run time with `--dart-define` or
/// `--dart-define-from-file=config/dev.json`:
/// ```bash
/// flutter run --dart-define-from-file=config/dev.json
/// ```
///
/// Privileged keys (service-role, payment secrets) must NEVER be passed
/// here — they belong on server-side infrastructure (Supabase Edge Functions).
class AppConfig {
  AppConfig._();

  static const String supabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
  static const String contactEmail =
      String.fromEnvironment('CONTACT_EMAIL', defaultValue: '');
  static const String appEnv =
      String.fromEnvironment('APP_ENV', defaultValue: 'dev');
  static const String certificateBaseUrl =
      String.fromEnvironment('CERTIFICATE_BASE_URL', defaultValue: '');
  static const String paymentProvider =
      String.fromEnvironment('PAYMENT_PROVIDER', defaultValue: 'sandbox');
  static const bool paymentSandbox =
      bool.fromEnvironment('PAYMENT_SANDBOX', defaultValue: true);

  static AppEnvironment get environment => AppEnvironment.parse(appEnv);
  static bool get isDevelopment => environment == AppEnvironment.development;
  static bool get isTesting => environment == AppEnvironment.testing;
  static bool get isStaging => environment == AppEnvironment.staging;
  static bool get isProduction => environment == AppEnvironment.production;

  /// Validates [url] and [anonKey] (injectable for unit tests).
  static ConfigValidationResult validateValues({
    required String url,
    required String anonKey,
    AppEnvironment? env,
    bool? sandboxEnabled,
  }) {
    final activeEnv = env ?? environment;
    final sandbox = sandboxEnabled ?? paymentSandbox;
    final missing = <String>[];
    final invalid = <String>[];

    final trimmedUrl = url.trim();
    if (trimmedUrl.isEmpty) {
      missing.add('SUPABASE_URL');
    } else if (!_isValidSupabaseUrl(trimmedUrl, activeEnv)) {
      invalid.add('SUPABASE_URL');
    }

    final trimmedKey = anonKey.trim();
    if (trimmedKey.isEmpty) {
      missing.add('SUPABASE_ANON_KEY');
    } else if (_isPlaceholderKey(trimmedKey)) {
      invalid.add('SUPABASE_ANON_KEY');
    }

    // Prevent staging/sandbox configuration from shipping into production builds.
    if (activeEnv == AppEnvironment.production && sandbox) {
      invalid.add('PAYMENT_SANDBOX');
    }

    return ConfigValidationResult(missingKeys: missing, invalidKeys: invalid);
  }

  static ConfigValidationResult validate() => validateValues(
        url: supabaseUrl,
        anonKey: supabaseAnonKey,
        env: environment,
      );

  /// True only when both Supabase URL and publishable anon key are present
  /// and pass format validation.
  static bool get hasSupabase => validate().isValid;

  /// Demo fallback is strictly forbidden in production builds.
  static bool get allowDemoFallback => !isProduction && !hasSupabase;

  /// Valid RFC-ish email used for contact compose links.
  static bool get hasContactEmail =>
      contactEmail.isNotEmpty && _isEmail(contactEmail);

  static bool _isValidSupabaseUrl(String value, AppEnvironment env) {
    final lower = value.toLowerCase();
    if (lower.contains('your_project') ||
        lower.contains('your-project') ||
        lower.contains('your_dev_project') ||
        lower.contains('your_test_or_staging_project') ||
        lower.contains('your_staging_project') ||
        lower.contains('your_prod_project') ||
        lower.contains('example.supabase.co') ||
        lower.contains('<')) {
      return false;
    }
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return false;
    if (uri.scheme == 'https') return true;
    // Allow local Supabase CLI (http://127.0.0.1:54321 or localhost) in dev/test only.
    if ((env == AppEnvironment.development || env == AppEnvironment.testing) &&
        uri.scheme == 'http' &&
        (uri.host == 'localhost' ||
            uri.host == '127.0.0.1' ||
            uri.host == '10.0.2.2')) {
      return true;
    }
    return false;
  }

  static bool _isPlaceholderKey(String value) {
    final lower = value.toLowerCase();
    if (value.length < 20) return true;
    return lower.contains('your_anon_key') ||
        lower.contains('your-anon-key') ||
        lower.contains('your_dev_supabase') ||
        lower.contains('your_test_supabase') ||
        lower.contains('your_staging_supabase') ||
        lower.contains('your_prod_supabase') ||
        lower.contains('placeholder') ||
        lower.contains('<');
  }

  static bool _isEmail(String value) {
    final v = value.trim();
    if (v.isEmpty || v.contains(' ')) return false;
    return RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]{2,}$').hasMatch(v);
  }
}
