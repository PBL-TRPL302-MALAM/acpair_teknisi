import 'package:flutter_test/flutter_test.dart';
import 'package:acpair_teknisi/config/api_config.dart';

void main() {
  group('ApiConfig (Teknisi)', () {
    test('normalizes BASE_URL override with trailing slash, /api, and http scheme', () {
      expect(
        ApiConfig.getBaseUrl(
          overrideBaseUrl: 'https://acpair.web.id/',
        ),
        'https://acpair.web.id',
      );
      expect(
        ApiConfig.getBaseUrl(
          overrideBaseUrl: 'http://acpair.web.id/api/',
        ),
        'https://acpair.web.id',
      );
    });

    test('apiBaseUrl defaults to production URL ending with /api', () {
      expect(
        ApiConfig.getBaseUrl(),
        'https://acpair.web.id',
      );
      expect(
        ApiConfig.apiBaseUrl,
        'https://acpair.web.id/api',
      );
    });

    test('resolveUrl normalizes relative paths, local hosts, and http URLs to HTTPS', () {
      expect(
        ApiConfig.resolveUrl('http://localhost:8000/storage/foto.jpg'),
        'https://acpair.web.id/storage/foto.jpg',
      );
      expect(
        ApiConfig.resolveUrl('http://10.0.2.2:8000/storage/foto.jpg'),
        'https://acpair.web.id/storage/foto.jpg',
      );
      expect(
        ApiConfig.resolveUrl('/storage/foto.jpg'),
        'https://acpair.web.id/storage/foto.jpg',
      );
      expect(
        ApiConfig.resolveUrl('storage/foto.jpg'),
        'https://acpair.web.id/storage/foto.jpg',
      );
      expect(
        ApiConfig.resolveUrl('http://acpair.web.id/storage/foto.jpg'),
        'https://acpair.web.id/storage/foto.jpg',
      );
    });
  });
}
