import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:acpair_teknisi/models/order_data.dart';
import 'package:acpair_teknisi/services/api_service.dart';
import 'package:acpair_teknisi/services/location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocationService.resetForTest();
    OrderState().clearTechnicianSession();
  });

  tearDown(() {
    LocationService.resetForTest();
    OrderState().clearTechnicianSession();
  });

  group('LocationService interval configuration', () {
    test('defaults to 2 minutes and clamps configuration between 1 and 5 minutes', () async {
      expect(LocationService.intervalMinutes, 2);
      expect(LocationService.trackingInterval, const Duration(minutes: 2));

      await LocationService.setIntervalMinutes(0);
      expect(LocationService.intervalMinutes, 1);
      expect(LocationService.trackingInterval, const Duration(minutes: 1));

      await LocationService.setIntervalMinutes(4);
      expect(LocationService.intervalMinutes, 4);
      expect(LocationService.trackingInterval, const Duration(minutes: 4));

      await LocationService.setIntervalMinutes(10);
      expect(LocationService.intervalMinutes, 5);
      expect(LocationService.trackingInterval, const Duration(minutes: 5));

      LocationService.resetForTest();
      final loaded = await LocationService.loadConfiguredIntervalMinutes();
      expect(loaded, 5);
    });
  });

  group('LocationService timer lifecycle', () {
    test('runs only when technician is online or has menuju_lokasi order, and stops on dikerjakan/selesai/dibatalkan/offline', () {
      final orderState = OrderState();
      LocationService.syncTrackingWithOrderState(orderState);
      expect(LocationService.isTrackingActive, isFalse);

      // Technician goes online -> timer starts
      orderState.updateTechnicianSession(
        id: 1,
        name: 'Teknisi Uji',
        phone: '08123456789',
        statusKetersediaan: 'online',
      );
      orderState.toggleOnline(true);
      expect(LocationService.isTrackingActive, isTrue);

      // Technician goes offline -> timer stops
      orderState.toggleOnline(false);
      expect(LocationService.isTrackingActive, isFalse);

      // Offline, but has order with status menuju_lokasi -> timer starts
      orderState.applyDashboardData({
        'id': 1,
        'status_ketersediaan': 'offline',
        'pesanan_aktif': [
          {
            'id': 101,
            'kode_order': 'ORD-101',
            'status': 'menuju_lokasi',
          },
        ],
      });
      expect(LocationService.isTrackingActive, isTrue);

      // Order changes to dikerjakan (even if online) -> timer stops
      orderState.applyDashboardData({
        'id': 1,
        'status_ketersediaan': 'online',
        'pesanan_aktif': [
          {
            'id': 101,
            'kode_order': 'ORD-101',
            'status': 'dikerjakan',
          },
        ],
      });
      expect(LocationService.isTrackingActive, isFalse);

      // Explicit status transition to selesai / dibatalkan stops active timer
      orderState.applyDashboardData({
        'id': 1,
        'status_ketersediaan': 'online',
        'pesanan_aktif': [],
      });
      expect(LocationService.isTrackingActive, isTrue);
      LocationService.handleOrderStatusChanged('selesai', orderId: 101);
      expect(LocationService.isTrackingActive, isFalse);

      LocationService.handleOrderStatusChanged('menuju_lokasi', orderId: 102);
      expect(LocationService.isTrackingActive, isTrue);
      LocationService.handleOrderStatusChanged('dibatalkan', orderId: 102);
      expect(LocationService.isTrackingActive, isFalse);
    });
  });

  group('LocationService Haversine 25m filter', () {
    test('calculates Haversine distance accurately in meters', () {
      const double lat = -6.917500;
      const double lng = 107.619100;

      expect(
        LocationService.haversineDistanceMeters(lat, lng, lat, lng),
        closeTo(0.0, 0.001),
      );

      // ~11.1 meters north
      final double dSmall = LocationService.haversineDistanceMeters(
        lat,
        lng,
        lat + 0.0001,
        lng,
      );
      expect(dSmall, inInclusiveRange(10.0, 12.0));

      // ~27.8 meters north
      final double dLarge = LocationService.haversineDistanceMeters(
        lat,
        lng,
        lat + 0.00025,
        lng,
      );
      expect(dLarge, greaterThanOrEqualTo(25.0));
    });

    test('calls location API only when moved >= 25m from last successfully sent coordinates', () async {
      int apiCallCount = 0;
      bool nextCallShouldSucceed = false;

      LocationService.setLocationSenderForTest(({
        required double latitude,
        required double longitude,
        int? teknisiId,
        int? orderId,
      }) async {
        apiCallCount++;
        return ApiResponse(
          success: nextCallShouldSucceed,
          message: nextCallShouldSucceed ? 'ok' : 'failed',
        );
      });

      const double baseLat = -6.917500;
      const double baseLng = 107.619100;

      // 1. First send fails -> should not record as last sent coordinate
      final bool firstAttempt = await LocationService.syncLocationIfMoved(
        latitude: baseLat,
        longitude: baseLng,
      );
      expect(firstAttempt, isFalse);
      expect(apiCallCount, 1);
      expect(LocationService.lastSentLatitude, isNull);

      // 2. Retry succeeds -> records last sent coordinate
      nextCallShouldSucceed = true;
      final bool secondAttempt = await LocationService.syncLocationIfMoved(
        latitude: baseLat,
        longitude: baseLng,
      );
      expect(secondAttempt, isTrue);
      expect(apiCallCount, 2);
      expect(LocationService.lastSentLatitude, baseLat);
      expect(LocationService.lastSentLongitude, baseLng);

      // 3. Move ~11m (< 25m) -> API must NOT be called
      final bool smallMoveAttempt = await LocationService.syncLocationIfMoved(
        latitude: baseLat + 0.0001,
        longitude: baseLng,
      );
      expect(smallMoveAttempt, isFalse);
      expect(apiCallCount, 2);

      // 4. Move ~27.8m (>= 25m) -> API MUST be called and update lastSent
      final bool largeMoveAttempt = await LocationService.syncLocationIfMoved(
        latitude: baseLat + 0.00025,
        longitude: baseLng,
      );
      expect(largeMoveAttempt, isTrue);
      expect(apiCallCount, 3);
      expect(LocationService.lastSentLatitude, baseLat + 0.00025);
    });
  });
}
