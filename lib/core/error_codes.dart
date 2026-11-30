/// Domain error codes shared across repositories and UI.
class ErrorCodes {
  ErrorCodes._();

  static const unconfigured = 'unconfigured';
  static const invalidConfig = 'invalid_config';
  static const unauthorized = 'unauthorized';
  static const forbidden = 'forbidden';
  static const notFound = 'not_found';
  static const network = 'network';
  static const database = 'database';
  static const validation = 'validation';
  static const cancelled = 'cancelled';
  static const conflict = 'conflict';
  static const rateLimited = 'rate_limited';
}
