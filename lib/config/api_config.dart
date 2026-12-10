import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Konfigurasi URL API & Backend acpair_teknisi
/// Mendukung override per lingkungan melalui `--dart-define=API_BASE_URL=...`
/// dan `--dart-define=API_PORT=...`, serta resolusi otomatis platform:
/// - Chrome / Web: http://localhost:PORT
/// - Android Emulator (Pixel 7): http://10.0.2.2:PORT
/// - iOS Simulator / Desktop: http://localhost:PORT
class ApiConfig {
  ApiConfig._();

  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const int defaultPort = int.fromEnvironment(
    'API_PORT',
    defaultValue: 8000,
  );

  /// Mengembalikan base URL (tanpa `/api`) sesuai lingkungan atau platform target.
  static String getBaseUrl({int port = defaultPort}) {
    final String overrideUrl = _envBaseUrl.trim();
    if (overrideUrl.isNotEmpty) {
      return overrideUrl.endsWith('/')
          ? overrideUrl.substring(0, overrideUrl.length - 1)
          : overrideUrl;
    }

    if (kIsWeb) {
      return 'http://localhost:$port';
    }

    if (Platform.isAndroid) {
      // 10.0.2.2 adalah IP loopback alias khusus dari Android Emulator ke host machine
      return 'http://10.0.2.2:$port';
    }

    return 'http://localhost:$port';
  }

  /// Mengembalikan base URL lengkap untuk endpoint REST API (`/api`).
  static String get apiBaseUrl => '${getBaseUrl()}/api';

  /// Helper untuk meresolusi URL jika ada string `localhost`
  static String resolveUrl(String url) {
    if (!kIsWeb && Platform.isAndroid && url.contains('localhost')) {
      return url.replaceAll('localhost', '10.0.2.2');
    }
    return url;
  }
}

