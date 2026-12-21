import 'package:flutter_test/flutter_test.dart';
import 'package:acpair_teknisi/config/api_config.dart';

void main() {
  group('ApiConfig (Teknisi)', () {
    test('normalizes BASE_URL override with trailing slash, /api, and http scheme', () {
      expect(
        ApiConfig.getBaseUrl(
          overrideBaseUrl: 'https://acpair.up.railway.app/',
        ),
        'https://acpair.up.railway.app',
      );
      expect(
        ApiConfig.getBaseUrl(
          overrideBaseUrl: 'http://acpair.up.railway.app/api/',
        ),
        'https://acpair.up.railway.app',
      );
    });

    test('apiBaseUrl defaults to Railway production URL ending with /api', () {
      expect(
        ApiConfig.getBaseUrl(),
        'https://acpair.up.railway.app',
      );
      expect(
        ApiConfig.apiBaseUrl,
        'https://acpair.up.railway.app/api',
      );
    });

    test('resolveUrl normalizes relative paths, local hosts, and http URLs to HTTPS', () {
      expect(
        ApiConfig.resolveUrl('http://localhost:8000/storage/foto.jpg'),
        'https://acpair.up.railway.app/storage/foto.jpg',
      );
      expect(
        ApiConfig.resolveUrl('http://10.0.2.2:8000/storage/foto.jpg'),
        'https://acpair.up.railway.app/storage/foto.jpg',
      );
      expect(
        ApiConfig.resolveUrl('/storage/foto.jpg'),
        'https://acpair.up.railway.app/storage/foto.jpg',
      );
      expect(
        ApiConfig.resolveUrl('storage/foto.jpg'),
        'https://acpair.up.railway.app/storage/foto.jpg',
      );
      expect(
        ApiConfig.resolveUrl('http://acpair.up.railway.app/storage/foto.jpg'),
        'https://acpair.up.railway.app/storage/foto.jpg',
      );
    });
  });
}
