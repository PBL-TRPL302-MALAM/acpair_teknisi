/// Konfigurasi terpusat URL API & Backend `acpair_teknisi`.
///
/// Default mengarah ke server production Railway:
/// `https://acpair.up.railway.app` (endpoint API: `https://acpair.up.railway.app/api`).
///
/// Mendukung override per lingkungan melalui:
/// - `--dart-define=BASE_URL=https://acpair.up.railway.app`
/// - `--dart-define=API_BASE_URL=...` (kompatibilitas mundur)
class ApiConfig {
  ApiConfig._();

  /// Base URL production Railway (tanpa akhiran `/api`).
  static const String defaultBaseUrl = 'https://acpair.up.railway.app';

  static const String _envBaseUrl = String.fromEnvironment('BASE_URL');
  static const String _legacyEnvBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Menormalkan nilai base URL:
  /// - Menghapus whitespace dan trailing `/`
  /// - Menghapus akhiran `/api`
  /// - Menormalisasi skema `http://` menjadi `https://`
  static String normalizeBaseUrl(String rawUrl) {
    var normalized = rawUrl.trim();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.endsWith('/api')) {
      normalized = normalized.substring(0, normalized.length - 4);
    }
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.startsWith('http://')) {
      normalized = 'https://${normalized.substring(7)}';
    }
    return normalized;
  }

  /// Mengembalikan base URL (tanpa `/api`) untuk backend aktif.
  static String getBaseUrl({String? overrideBaseUrl}) {
    final String rawOverride = (overrideBaseUrl ??
            (_envBaseUrl.trim().isNotEmpty ? _envBaseUrl : _legacyEnvBaseUrl))
        .trim();
    if (rawOverride.isNotEmpty) {
      return normalizeBaseUrl(rawOverride);
    }
    return normalizeBaseUrl(defaultBaseUrl);
  }

  /// Mengembalikan base URL lengkap untuk endpoint REST API (`/api`).
  static String get apiBaseUrl => '${getBaseUrl()}/api';

  static bool _isLocalOrLanHost(String host) {
    final lower = host.toLowerCase();
    if (lower == 'localhost' || lower == '127.0.0.1' || lower == '10.0.2.2') {
      return true;
    }
    if (lower.startsWith('192.168.') || lower.startsWith('10.')) {
      return true;
    }
    return RegExp(r'^172\.(1[6-9]|2\d|3[0-1])\.').hasMatch(lower);
  }

  /// Meresolusi URL gambar/aset/dokumen agar selalu memakai HTTPS yang valid:
  /// - Path relatif (`/storage/...` atau `storage/...`) digabung dengan [getBaseUrl].
  /// - Host lokal/LAN (`localhost`, `127.0.0.1`, `10.0.2.2`, IP privat)
  ///   ditulis ulang mengikuti origin & base path [getBaseUrl].
  /// - URL `http://` dinormalisasi ke `https://` untuk mencegah mixed content.
  static String resolveUrl(String url, {String? overrideBaseUrl}) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('data:')) return trimmed;

    final origin = getBaseUrl(overrideBaseUrl: overrideBaseUrl);
    final originUri = Uri.tryParse(origin);
    final originPath = (originUri?.path ?? '').replaceAll(RegExp(r'/+$'), '');

    String joinWithOrigin(String path, {String? query}) {
      var cleanPath = path.startsWith('/') ? path : '/$path';
      if (originPath.isNotEmpty &&
          (cleanPath == originPath || cleanPath.startsWith('$originPath/'))) {
        cleanPath = cleanPath.substring(originPath.length);
        if (!cleanPath.startsWith('/')) {
          cleanPath = '/$cleanPath';
        }
      }
      final base = '$origin$cleanPath';
      if (query != null && query.isNotEmpty) {
        return '$base?$query';
      }
      return base;
    }

    if (!trimmed.contains('://')) {
      return joinWithOrigin(trimmed);
    }

    final parsed = Uri.tryParse(trimmed);
    if (parsed == null) return trimmed;

    if (originUri != null && _isLocalOrLanHost(parsed.host)) {
      return joinWithOrigin(
        parsed.path,
        query: parsed.hasQuery ? parsed.query : null,
      );
    }

    if (parsed.scheme == 'http') {
      return parsed.replace(scheme: 'https').toString();
    }

    return trimmed;
  }
}
