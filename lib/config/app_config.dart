/// Environment-based application configuration.
///
/// Values are injected at build/run time with `--dart-define`:
/// ```bash
/// flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJ... \
///   --dart-define=CONTACT_EMAIL=hello@example.com \
///   --dart-define=APP_ENV=dev
/// ```
///
/// Privileged keys (service-role, payment secrets) must NEVER be passed
/// here — they belong on server-side infrastructure only.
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

  /// True only when both Supabase URL and anon key are present.
  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Valid RFC-ish email used for contact compose links.
  static bool get hasContactEmail =>
      contactEmail.isNotEmpty && _isEmail(contactEmail);

  static bool _isEmail(String value) {
    final v = value.trim();
    if (v.isEmpty || v.contains(' ')) return false;
    return RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]{2,}$').hasMatch(v);
  }

  static bool get isProduction => appEnv == 'production' || appEnv == 'prod';
}
