import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/order_data.dart';
import 'api_service.dart';

class GeoPoint {
  final double latitude;
  final double longitude;
  final String source; // 'gps', 'api', 'order'
  final String cityName;

  const GeoPoint({
    required this.latitude,
    required this.longitude,
    this.source = 'gps',
    this.cityName = '',
  });

  bool get isValid =>
      !latitude.isNaN &&
      !longitude.isNaN &&
      latitude.abs() > 0.0001 &&
      longitude.abs() > 0.0001 &&
      latitude.abs() <= 90.0 &&
      longitude.abs() <= 180.0;
}

/// Layanan pembacaan posisi GPS teknisi secara real-time (melalui Android LocationManager
/// MethodChannel) dengan fallback ke koordinat profil/API teknisi dan sinkronisasi
/// berkala ke endpoint lokasi/tracking Laravel.
class LocationService {
  LocationService._();

  static const MethodChannel _channel = MethodChannel('acpair_teknisi/gps');

  static const int minIntervalMinutes = 1;
  static const int maxIntervalMinutes = 5;
  static const int defaultIntervalMinutes = 2;
  static const double minDisplacementMeters = 25.0;
  static const double _earthRadiusMeters = 6371000.0;

  static const String _intervalPrefsKey = 'gps_sync_interval_minutes';
  static const String _lastSentLatPrefsKey = 'last_sent_latitude';
  static const String _lastSentLngPrefsKey = 'last_sent_longitude';

  static Timer? _trackingTimer;
  static int _intervalMinutes = defaultIntervalMinutes;
  static bool _isBoundToOrderState = false;
  static bool _isSyncingToBackend = false;
  static double? _lastSentLatitude;
  static double? _lastSentLongitude;
  static bool _loadedLastSentFromPrefs = false;

  static Future<ApiResponse> Function({
    required double latitude,
    required double longitude,
    int? teknisiId,
    int? orderId,
  })? _locationSenderOverride;

  static Future<GeoPoint?> Function({
    int? activeOrderId,
    bool syncToBackend,
  })? _positionFetcherOverride;

  static int get intervalMinutes => _intervalMinutes;
  static Duration get trackingInterval => Duration(minutes: _intervalMinutes);
  static bool get isTrackingActive => _trackingTimer?.isActive ?? false;
  static double? get lastSentLatitude => _lastSentLatitude;
  static double? get lastSentLongitude => _lastSentLongitude;

  /// Menghitung jarak Haversine dalam satuan meter antara dua koordinat.
  static double haversineDistanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    final double dLat = (lat2 - lat1) * (math.pi / 180.0);
    final double dLng = (lng2 - lng1) * (math.pi / 180.0);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * (math.pi / 180.0)) *
            math.cos(lat2 * (math.pi / 180.0)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusMeters * c;
  }

  /// Memuat interval pengiriman GPS yang tersimpan (dibatasi 1-5 menit).
  static Future<int> loadConfiguredIntervalMinutes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final int? saved = prefs.getInt(_intervalPrefsKey);
      if (saved != null) {
        _intervalMinutes = saved.clamp(minIntervalMinutes, maxIntervalMinutes);
      }
    } catch (_) {}
    return _intervalMinutes;
  }

  /// Mengonfigurasi interval pengiriman GPS (1-5 menit, default 2 menit).
  static Future<void> setIntervalMinutes(
    int minutes, {
    bool restartIfActive = true,
  }) async {
    final int clamped = minutes.clamp(minIntervalMinutes, maxIntervalMinutes);
    final bool changed = clamped != _intervalMinutes;
    _intervalMinutes = clamped;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_intervalPrefsKey, clamped);
    } catch (_) {}

    if (restartIfActive && changed && isTrackingActive) {
      stopTracking();
      startTracking();
    }
  }

  /// Menentukan apakah timer pengiriman lokasi boleh berjalan:
  /// hanya saat teknisi `online` atau sedang dalam pesanan `menuju_lokasi`,
  /// dan berhenti jika sedang mengerjakan pesanan (`dikerjakan`).
  static bool isTrackingEligible([OrderState? state]) {
    final OrderState orderState = state ?? OrderState();
    final bool hasEnRouteOrder =
        orderState.pesananAktif.any((o) => o.isEnRoute);
    if (hasEnRouteOrder) return true;

    final bool hasWorkingOrder =
        orderState.pesananAktif.any((o) => o.isWorking);
    if (hasWorkingOrder) return false;

    return orderState.isOnline;
  }

  static void ensureBoundToOrderState() {
    if (_isBoundToOrderState) return;
    _isBoundToOrderState = true;
    OrderState().addListener(_handleOrderStateChanged);
  }

  static void _handleOrderStateChanged() {
    syncTrackingWithOrderState();
  }

  /// Menyelaraskan status timer GPS dengan state teknisi & pesanan aktif saat ini.
  static void syncTrackingWithOrderState([OrderState? state]) {
    ensureBoundToOrderState();
    if (isTrackingEligible(state)) {
      startTracking();
    } else {
      stopTracking();
    }
  }

  /// Menangani transisi status pesanan secara eksplisit agar timer langsung
  /// berhenti pada `dikerjakan`, `selesai`, atau `dibatalkan`, dan aktif pada `menuju_lokasi`.
  static void handleOrderStatusChanged(String status, {int? orderId}) {
    final String normalized = status.trim().toLowerCase();
    if (normalized == 'dikerjakan' ||
        normalized == 'sedang_dikerjakan' ||
        normalized == 'proses' ||
        normalized == 'in_progress' ||
        normalized == 'selesai' ||
        normalized == 'completed' ||
        normalized == 'dibatalkan' ||
        normalized == 'batal' ||
        normalized == 'cancelled' ||
        normalized == 'ditolak') {
      stopTracking();
      return;
    }

    if (normalized == 'menuju_lokasi' ||
        normalized == 'otw' ||
        normalized == 'dalam_perjalanan') {
      ensureBoundToOrderState();
      if (_trackingTimer == null || !_trackingTimer!.isActive) {
        _trackingTimer = Timer.periodic(
          trackingInterval,
          (_) => unawaited(_runPeriodicSyncTick()),
        );
      }
    }
  }

  /// Memulai timer pengiriman lokasi berkala jika memenuhi syarat
  /// (tidak me-reset timer yang sudah aktif).
  static void startTracking({bool syncImmediately = false}) {
    ensureBoundToOrderState();
    if (!isTrackingEligible()) {
      stopTracking();
      return;
    }

    if (_trackingTimer == null || !_trackingTimer!.isActive) {
      _trackingTimer = Timer.periodic(
        trackingInterval,
        (_) => unawaited(_runPeriodicSyncTick()),
      );
    }

    if (syncImmediately) {
      unawaited(_runPeriodicSyncTick());
    }
  }

  /// Menghentikan timer pengiriman lokasi berkala.
  static void stopTracking() {
    _trackingTimer?.cancel();
    _trackingTimer = null;
  }

  static Future<void> _runPeriodicSyncTick() async {
    final OrderState orderState = OrderState();
    if (!isTrackingEligible(orderState)) {
      stopTracking();
      return;
    }

    int? activeOrderId;
    for (final order in orderState.pesananAktif) {
      if (order.isEnRoute && order.orderId > 0) {
        activeOrderId = order.orderId;
        break;
      }
    }
    activeOrderId ??= orderState.pesananAktif.isNotEmpty &&
            orderState.pesananAktif.first.orderId > 0
        ? orderState.pesananAktif.first.orderId
        : null;

    if (_positionFetcherOverride != null) {
      await _positionFetcherOverride!(
        activeOrderId: activeOrderId,
        syncToBackend: true,
      );
      return;
    }

    await getCurrentTechnicianPosition(
      activeOrderId: activeOrderId,
      syncToBackend: true,
    );
  }

  static Future<void> _ensureLastSentLoaded() async {
    if (_loadedLastSentFromPrefs) return;
    _loadedLastSentFromPrefs = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final double? savedLat = prefs.getDouble(_lastSentLatPrefsKey);
      final double? savedLng = prefs.getDouble(_lastSentLngPrefsKey);
      if (_isValidCoord(savedLat, savedLng)) {
        _lastSentLatitude = savedLat;
        _lastSentLongitude = savedLng;
      }
    } catch (_) {}
  }

  /// Mengecek apakah koordinat baru bergeser minimal 25 meter dari koordinat
  /// terakhir yang berhasil dikirim (atau belum pernah dikirim).
  static Future<bool> shouldSendCoordinates(
    double latitude,
    double longitude,
  ) async {
    if (!_isValidCoord(latitude, longitude)) return false;
    await _ensureLastSentLoaded();

    if (!_isValidCoord(_lastSentLatitude, _lastSentLongitude)) {
      return true;
    }

    final double distanceMeters = haversineDistanceMeters(
      _lastSentLatitude!,
      _lastSentLongitude!,
      latitude,
      longitude,
    );
    return distanceMeters >= minDisplacementMeters;
  }

  /// Mengirim lokasi ke API hanya jika koordinat bergeser >= 25 meter dari
  /// koordinat terakhir yang berhasil dikirim.
  static Future<bool> syncLocationIfMoved({
    required double latitude,
    required double longitude,
    int? activeOrderId,
    int? teknisiId,
  }) async {
    if (!_isValidCoord(latitude, longitude)) return false;
    if (_isSyncingToBackend) return false;

    final bool shouldSend = await shouldSendCoordinates(latitude, longitude);
    if (!shouldSend) return false;

    _isSyncingToBackend = true;
    try {
      final sender = _locationSenderOverride ?? ApiService.updateTechnicianLocation;
      final ApiResponse res = await sender(
        latitude: latitude,
        longitude: longitude,
        orderId: activeOrderId,
        teknisiId: teknisiId,
      );
      if (res.success) {
        _lastSentLatitude = latitude;
        _lastSentLongitude = longitude;
        _loadedLastSentFromPrefs = true;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setDouble(_lastSentLatPrefsKey, latitude);
          await prefs.setDouble(_lastSentLngPrefsKey, longitude);
        } catch (_) {}
        return true;
      }
      return false;
    } finally {
      _isSyncingToBackend = false;
    }
  }

  /// Menghapus cache koordinat terakhir yang berhasil dikirim (mis. saat logout).
  static Future<void> resetLastSentCoordinates() async {
    _lastSentLatitude = null;
    _lastSentLongitude = null;
    _loadedLastSentFromPrefs = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastSentLatPrefsKey);
      await prefs.remove(_lastSentLngPrefsKey);
    } catch (_) {}
  }

  @visibleForTesting
  static void setLocationSenderForTest(
    Future<ApiResponse> Function({
      required double latitude,
      required double longitude,
      int? teknisiId,
      int? orderId,
    })? sender,
  ) {
    _locationSenderOverride = sender;
  }

  @visibleForTesting
  static void setPositionFetcherForTest(
    Future<GeoPoint?> Function({
      int? activeOrderId,
      bool syncToBackend,
    })? fetcher,
  ) {
    _positionFetcherOverride = fetcher;
  }

  @visibleForTesting
  static void resetForTest() {
    stopTracking();
    _intervalMinutes = defaultIntervalMinutes;
    _isSyncingToBackend = false;
    _lastSentLatitude = null;
    _lastSentLongitude = null;
    _loadedLastSentFromPrefs = false;
    _locationSenderOverride = null;
    _positionFetcherOverride = null;
  }

  static bool _isValidCoord(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    if (lat.isNaN || lng.isNaN) return false;
    return lat.abs() > 0.0001 &&
        lng.abs() > 0.0001 &&
        lat.abs() <= 90.0 &&
        lng.abs() <= 180.0;
  }

  static bool isValidCoordinate(double? lat, double? lng) =>
      _isValidCoord(lat, lng);

  /// Membuka aplikasi peta navigasi eksternal (Google Maps / geo intent)
  /// menuju koordinat tujuan pelanggan. Mengembalikan `true` jika berhasil
  /// membuka aplikasi eksternal, atau `false` jika tidak ada handler / gagal.
  static Future<bool> openExternalMaps({
    required double latitude,
    required double longitude,
    String? label,
  }) async {
    if (!_isValidCoord(latitude, longitude)) return false;
    try {
      final bool? launched = await _channel.invokeMethod<bool>(
        'openExternalMaps',
        <String, dynamic>{
          'latitude': latitude,
          'longitude': longitude,
          if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
        },
      );
      return launched ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Meminta izin akses lokasi perangkat Android jika belum diberikan.
  static Future<bool> requestPermission() async {
    try {
      final bool? granted =
          await _channel.invokeMethod<bool>('requestLocationPermission');
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Mengambil koordinat terkini teknisi:
  /// 1. Sensor GPS perangkat (`acpair_teknisi/gps` -> `getCurrentPosition`)
  /// 2. Koordinat `latitude`/`longitude` teknisi dari profil/dashboard (`OrderState().technician`)
  /// 3. Koordinat tersimpan di `SharedPreferences` (`last_latitude`, `last_longitude`)
  /// 4. Jika `syncToBackend == true`, otomatis mengirim koordinat ke backend Laravel.
  static Future<GeoPoint?> getCurrentTechnicianPosition({
    int? activeOrderId,
    bool syncToBackend = true,
  }) async {
    final OrderState orderState = OrderState();
    double? lat;
    double? lng;
    String source = 'gps';
    String nativeCity = '';

    // 1. Coba baca langsung dari sensor GPS perangkat
    try {
      final dynamic raw = await _channel
          .invokeMethod<dynamic>('getCurrentPosition')
          .timeout(const Duration(seconds: 3));
      if (raw is Map) {
        final double? gpsLat =
            double.tryParse('${raw['latitude'] ?? ''}'.trim());
        final double? gpsLng =
            double.tryParse('${raw['longitude'] ?? ''}'.trim());
        final String rawCity = '${raw['city'] ?? ''}'.trim();
        if (rawCity.isNotEmpty) {
          nativeCity = cleanCityName(rawCity);
        }
        if (_isValidCoord(gpsLat, gpsLng)) {
          lat = gpsLat;
          lng = gpsLng;
          source = 'gps';
        }
      }
    } catch (_) {
      // Lanjut ke fallback koordinat profil/API
    }

    // 2. Fallback ke koordinat teknisi yang sudah dimuat dari API / OrderState
    if (!_isValidCoord(lat, lng)) {
      if (_isValidCoord(
        orderState.technician.latitude,
        orderState.technician.longitude,
      )) {
        lat = orderState.technician.latitude;
        lng = orderState.technician.longitude;
        source = 'api';
      }
    }

    // 3. Fallback ke SharedPreferences (koordinat terakhir dari login/dashboard)
    if (!_isValidCoord(lat, lng)) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final double? savedLat = prefs.getDouble('last_latitude');
        final double? savedLng = prefs.getDouble('last_longitude');
        if (_isValidCoord(savedLat, savedLng)) {
          lat = savedLat;
          lng = savedLng;
          source = 'api';
        }
      } catch (_) {}
    }

    // 4. Jika masih belum ada, muat ulang dashboard dari API untuk menarik lat_terakhir/lng_terakhir teknisi
    if (!_isValidCoord(lat, lng)) {
      try {
        final int? teknisiId =
            orderState.technician.id > 0 ? orderState.technician.id : null;
        final dash = await ApiService.getDashboard(teknisiId: teknisiId);
        if (dash.success && dash.data != null) {
          orderState.applyDashboardData(dash.data!);
          if (_isValidCoord(
            orderState.technician.latitude,
            orderState.technician.longitude,
          )) {
            lat = orderState.technician.latitude;
            lng = orderState.technician.longitude;
            source = 'api';
          }
        }
      } catch (_) {}
    }

    if (!_isValidCoord(lat, lng)) {
      return null;
    }

    final double resolvedLat = lat!;
    final double resolvedLng = lng!;

    // Simpan ke OrderState & SharedPreferences
    orderState.updateTechnicianCoordinates(
      latitude: resolvedLat,
      longitude: resolvedLng,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('last_latitude', resolvedLat);
      await prefs.setDouble('last_longitude', resolvedLng);
    } catch (_) {}

    // Kirim pembaruan lokasi ke backend Laravel di latar belakang
    // hanya jika koordinat bergeser >= 25 meter dari pengiriman berhasil terakhir.
    if (syncToBackend) {
      unawaited(
        syncLocationIfMoved(
          latitude: resolvedLat,
          longitude: resolvedLng,
          activeOrderId: activeOrderId,
          teknisiId:
              orderState.technician.id > 0 ? orderState.technician.id : null,
        ),
      );
    }

    return GeoPoint(
      latitude: resolvedLat,
      longitude: resolvedLng,
      source: source,
      cityName: nativeCity,
    );
  }

  /// Membersihkan awalan "Kota " / "Kabupaten " agar nama kota ringkas & konsisten.
  static String cleanCityName(String raw) {
    final String cleaned = raw
        .replaceFirst(
          RegExp(r'^(Kota|Kabupaten|Kab\.)\s+', caseSensitive: false),
          '',
        )
        .trim();
    return cleaned.isNotEmpty ? cleaned : raw.trim();
  }

  static const List<({String name, double lat, double lng})>
      indonesianMajorCities = [
    (name: 'Bandung', lat: -6.9175, lng: 107.6191),
    (name: 'Cimahi', lat: -6.8841, lng: 107.5413),
    (name: 'Jakarta Selatan', lat: -6.2615, lng: 106.8106),
    (name: 'Jakarta Pusat', lat: -6.1805, lng: 106.8284),
    (name: 'Jakarta Barat', lat: -6.1674, lng: 106.7637),
    (name: 'Jakarta Timur', lat: -6.2250, lng: 106.9004),
    (name: 'Jakarta Utara', lat: -6.1384, lng: 106.8639),
    (name: 'Bekasi', lat: -6.2383, lng: 106.9756),
    (name: 'Depok', lat: -6.4025, lng: 106.7942),
    (name: 'Tangerang', lat: -6.1783, lng: 106.6319),
    (name: 'Tangerang Selatan', lat: -6.2886, lng: 106.7179),
    (name: 'Bogor', lat: -6.5971, lng: 106.8060),
    (name: 'Surabaya', lat: -7.2575, lng: 112.7521),
    (name: 'Sidoarjo', lat: -7.4478, lng: 112.7183),
    (name: 'Malang', lat: -7.9666, lng: 112.6326),
    (name: 'Semarang', lat: -6.9667, lng: 110.4167),
    (name: 'Surakarta', lat: -7.5755, lng: 110.8243),
    (name: 'Yogyakarta', lat: -7.7956, lng: 110.3695),
    (name: 'Medan', lat: 3.5952, lng: 98.6722),
    (name: 'Palembang', lat: -2.9761, lng: 104.7754),
    (name: 'Pekanbaru', lat: 0.5071, lng: 101.4478),
    (name: 'Batam', lat: 1.0456, lng: 104.0305),
    (name: 'Bandar Lampung', lat: -5.3971, lng: 105.2668),
    (name: 'Denpasar', lat: -8.6705, lng: 115.2126),
    (name: 'Makassar', lat: -5.1477, lng: 119.4327),
    (name: 'Balikpapan', lat: -1.2379, lng: 116.8529),
    (name: 'Samarinda', lat: -0.5022, lng: 117.1536),
    (name: 'Banjarmasin', lat: -3.3194, lng: 114.5908),
    (name: 'Pontianak', lat: -0.0263, lng: 109.3425),
    (name: 'Manado', lat: 1.4748, lng: 124.8421),
  ];

  /// Menentukan nama kota terdekat di Indonesia berdasarkan koordinat (`latitude`, `longitude`)
  /// sebagai fallback instan tanpa jaringan.
  static String nearestIndonesianCity(double latitude, double longitude) {
    String closestName = 'Bandung';
    double minDistanceKm = double.infinity;

    for (final city in indonesianMajorCities) {
      final double dLat = (city.lat - latitude) * (math.pi / 180.0);
      final double dLng = (city.lng - longitude) * (math.pi / 180.0);
      final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
          math.cos(latitude * (math.pi / 180.0)) *
              math.cos(city.lat * (math.pi / 180.0)) *
              math.sin(dLng / 2) *
              math.sin(dLng / 2);
      final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
      final double distKm = 6371.0 * c;
      if (distKm < minDistanceKm) {
        minDistanceKm = distKm;
        closestName = city.name;
      }
    }

    return closestName;
  }

  /// Mengambil koordinat GPS teknisi sekaligus nama kota domisili dari lokasi perangkat:
  /// 1. Geocoder bawaan Android (`cityName` dari `getCurrentPosition`)
  /// 2. Reverse geocoding OpenStreetMap Nominatim (`nominatim.openstreetmap.org`)
  /// 3. Fallback pencocokan koordinat kota terdekat di Indonesia (`nearestIndonesianCity`)
  static Future<({String city, double latitude, double longitude})?>
      detectCurrentCityFromGps() async {
    await requestPermission();
    final GeoPoint? point = await getCurrentTechnicianPosition(
      syncToBackend: false,
    );
    if (point == null || !point.isValid) {
      return null;
    }

    if (point.cityName.trim().isNotEmpty) {
      return (
        city: cleanCityName(point.cityName),
        latitude: point.latitude,
        longitude: point.longitude,
      );
    }

    // Coba reverse geocoding via OpenStreetMap Nominatim
    try {
      final Uri uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${point.latitude}&lon=${point.longitude}&zoom=10&accept-language=id',
      );
      final res = await http.get(
        uri,
        headers: const {
          'User-Agent': 'AcPairTeknisiApp/1.0 (Flutter Android)',
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 4));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) {
          final dynamic addrRaw = decoded['address'];
          if (addrRaw is Map) {
            final String rawCity = (addrRaw['city'] ??
                    addrRaw['town'] ??
                    addrRaw['municipality'] ??
                    addrRaw['county'] ??
                    addrRaw['state_district'] ??
                    addrRaw['state'] ??
                    '')
                .toString()
                .trim();
            if (rawCity.isNotEmpty) {
              return (
                city: cleanCityName(rawCity),
                latitude: point.latitude,
                longitude: point.longitude,
              );
            }
          }
        }
      }
    } catch (_) {}

    return (
      city: nearestIndonesianCity(point.latitude, point.longitude),
      latitude: point.latitude,
      longitude: point.longitude,
    );
  }
}
