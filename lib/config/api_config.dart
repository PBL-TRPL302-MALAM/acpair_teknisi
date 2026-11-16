import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Konfigurasi URL API & Backend acpair_teknisi
/// Menyediakan resolusi otomatis untuk:
/// - Chrome / Web: http://localhost:PORT
/// - Android Emulator (Pixel 7): http://10.0.2.2:PORT
/// - iOS Simulator / Real Device: http://localhost:PORT atau host IP LAN
class ApiConfig {
  ApiConfig._();

  static const int defaultPort = 8000;

  /// Mengembalikan base URL yang sesuai dengan platform target
  static String getBaseUrl({int port = defaultPort}) {
    if (kIsWeb) {
      return 'http://localhost:$port';
    }

    if (Platform.isAndroid) {
      // 10.0.2.2 adalah IP loopback alias khusus dari Android Emulator ke host machine
      return 'http://10.0.2.2:$port';
    }

    return 'http://localhost:$port';
  }

  /// Helper untuk meresolusi URL jika ada string `localhost`
  static String resolveUrl(String url) {
    if (!kIsWeb && Platform.isAndroid && url.contains('localhost')) {
      return url.replaceAll('localhost', '10.0.2.2');
    }
    return url;
  }
}

