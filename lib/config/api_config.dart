import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Konfigurasi terpusat URL API & Backend `acpair_teknisi`.
///
/// Mendukung override per lingkungan melalui:
/// - `--dart-define=BASE_URL=https://api.domainanda.com`
/// - `--dart-define=API_BASE_URL=...` (kompatibilitas mundur)
/// - `--dart-define=API_PORT=8000`
///
/// Jika `BASE_URL` tidak diset, host dipilih otomatis untuk pengembangan lokal:
/// - Chrome / Web: `http://127.0.0.1:8000`
/// - Android Emulator: `http://10.0.2.2:8000`
/// - iOS Simulator / Desktop: `http://127.0.0.1:8000`
class ApiConfig {
  ApiConfig._();

  static const String _envBaseUrl = String.fromEnvironment('BASE_URL');
  static const String _legacyEnvBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const int defaultPort = int.fromEnvironment(
    'API_PORT',
    defaultValue: 8000,
  );

  /// Menormalkan nilai base URL (menghapus trailing `/` dan `/api`).
  static String normalizeBaseUrl(String rawUrl) {
    var normalized = rawUrl.trim();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.endsWith('/api')) {
      normalized = normalized.substring(0, normalized.length - 4);
    }
    return normalized;
  }

  /// Mengembalikan base URL (tanpa `/api`) sesuai lingkungan atau platform target.
  static String getBaseUrl({
    int port = defaultPort,
    String? overrideBaseUrl,
  }) {
    final String rawOverride = (overrideBaseUrl ??
            (_envBaseUrl.trim().isNotEmpty ? _envBaseUrl : _legacyEnvBaseUrl))
        .trim();
    if (rawOverride.isNotEmpty) {
      return normalizeBaseUrl(rawOverride);
    }

    if (kIsWeb) {
      return 'http://127.0.0.1:$port';
    }

    if (Platform.isAndroid) {
      // 10.0.2.2 adalah IP loopback alias khusus dari Android Emulator ke host machine
      return 'http://10.0.2.2:$port';
    }

    return 'http://127.0.0.1:$port';
  }

  /// Mengembalikan base URL lengkap untuk endpoint REST API (`/api`).
  static String get apiBaseUrl => '${getBaseUrl()}/api';

  /// Meresolusi URL relatif atau host lokal (`localhost`/`127.0.0.1`/`10.0.2.2`)
  /// agar mengikuti origin [getBaseUrl] yang sedang aktif (termasuk HTTPS saat deployment).
  static String resolveUrl(String url, {String? overrideBaseUrl}) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;

    final origin = getBaseUrl(overrideBaseUrl: overrideBaseUrl);
    if (trimmed.startsWith('/')) {
      return '$origin$trimmed';
    }

    final parsed = Uri.tryParse(trimmed);
    final originUri = Uri.tryParse(origin);
    if (parsed != null &&
        originUri != null &&
        (parsed.host == 'localhost' ||
            parsed.host == '127.0.0.1' ||
            parsed.host == '10.0.2.2')) {
      return Uri(
        scheme: originUri.scheme,
        host: originUri.host,
        port: originUri.hasPort ? originUri.port : null,
        path: parsed.path,
        query: parsed.hasQuery ? parsed.query : null,
      ).toString();
    }
    return trimmed;
  }
}
