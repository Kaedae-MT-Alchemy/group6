import 'package:shared_preferences/shared_preferences.dart';

/// Durable local key-value cache for useful read/offline behaviour.
///
/// Local cache is NEVER authoritative for privileged or financial
/// operations — repositories must re-validate with the backend.
class LocalCache {
  LocalCache(this._prefs);

  final SharedPreferences _prefs;

  static const _prefix = 'mt_alchemy.';

  static Future<LocalCache> open() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalCache(prefs);
  }

  String _k(String key) => '$_prefix$key';

  String? getString(String key) => _prefs.getString(_k(key));

  Future<bool> setString(String key, String value) =>
      _prefs.setString(_k(key), value);

  Future<bool> remove(String key) => _prefs.remove(_k(key));

  /// Cached read payload with an ISO timestamp for staleness checks.
  CachedRead? readJson(String key) {
    final raw = _prefs.getString(_k(key));
    if (raw == null) return null;
    final sep = raw.indexOf('|');
    if (sep < 0) return null;
    final at = DateTime.tryParse(raw.substring(0, sep));
    if (at == null) return null;
    return CachedRead(at: at, json: raw.substring(sep + 1));
  }

  Future<void> writeJson(String key, String json) {
    final stamp = DateTime.now().toUtc().toIso8601String();
    return _prefs.setString(_k(key), '$stamp|$json');
  }

  /// True when the cached entry is older than [maxAge].
  bool isStale(CachedRead read, Duration maxAge) =>
      DateTime.now().toUtc().difference(read.at) > maxAge;
}

class CachedRead {
  final DateTime at;
  final String json;
  const CachedRead({required this.at, required this.json});
}
