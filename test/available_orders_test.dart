import 'package:flutter_test/flutter_test.dart';
import 'package:acpair_teknisi/models/order_data.dart';

void main() {
  group('Available orders distance and ETA from API', () {
    test('OrderModel prioritizes jarak_km and estimasi_eta_menit from API response', () {
      final order = OrderModel.fromJson({
        'id': 501,
        'kode_order': 'ORD-501',
        'status': 'menunggu_teknisi',
        'nama_pelanggan': 'Andi',
        'nama_layanan': 'Cuci AC',
        'alamat_servis': 'Jl. Dago No. 10',
        'lokasi_lat': -6.8900,
        'lokasi_lng': 107.6100,
        'jarak_km': 4.3,
        'estimasi_eta_menit': 18,
      });

      expect(order.jarakKm, 4.3);
      expect(order.etaMenit, 18);
      // Even when technician coordinates are passed, API distance and ETA are preserved
      expect(
        order.formattedDistanceKm(techLat: -6.9175, techLng: 107.6191),
        '4.3 km',
      );
      expect(
        order.formattedEta(techLat: -6.9175, techLng: 107.6191),
        '±18 mnt',
      );
      expect(
        order.formattedCompactRouteBadge(techLat: -6.9175, techLng: 107.6191),
        '4.3 km (±18 mnt)',
      );
    });

    test('OrderModel parses estimasi_waktu_tiba text and applies available orders to OrderState', () {
      final state = OrderState();
      state.clearTechnicianSession();
      state.updateTechnicianSession(
        id: 10,
        name: 'Teknisi',
        phone: '08123456789',
        statusKetersediaan: 'online',
        statusVerifikasi: 'disetujui',
      );

      state.applyAvailableOrders([
        {
          'id': 502,
          'kode_order': 'ORD-502',
          'status': 'menunggu_teknisi',
          'nama_pelanggan': 'Siti',
          'nama_layanan': 'Isi Freon',
          'alamat_servis': 'Jl. Riau No. 20',
          'jarak_km': 2.6,
          'estimasi_waktu_tiba': '11 menit',
        },
      ]);

      expect(state.pesananTersedia.length, 1);
      expect(state.jumlahPesananMasuk, 1);
      expect(state.pesananTersedia.first.formattedDistanceKm(), '2.6 km');
      expect(state.pesananTersedia.first.formattedEta(), '±11 mnt');
      expect(state.pesananTersedia.first.isScheduledOrder, false);
      expect(
        state.pesananTersedia.first.incomingStatusBadgeText,
        'Pesanan Baru Masuk',
      );
    });

    test('Scheduled order metadata is parsed and kept without client-side time filtering', () {
      final state = OrderState();
      state.clearTechnicianSession();
      state.updateTechnicianSession(
        id: 11,
        name: 'Teknisi 2',
        phone: '08123456780',
        statusKetersediaan: 'online',
        statusVerifikasi: 'disetujui',
      );

      state.applyAvailableOrders([
        {
          'id': 503,
          'kode_order': 'ORD-503',
          'status': 'dijadwalkan',
          'is_scheduled': true,
          'jadwal_servis': '2026-12-30 10:00:00',
          'estimasi_waktu_rilis': '2026-12-30 09:00:00',
          'nama_pelanggan': 'Budi',
          'nama_layanan': 'Service AC',
          'alamat_servis': 'Jl. Merdeka No. 1',
        },
        {
          'id': 504,
          'kode_order': 'ORD-504',
          'status': 'menunggu_teknisi',
          'badge_jadwal': 'Terjadwal Besok',
          'estimasi_rilis': 'Rilis 30 mnt sebelum jadwal',
          'nama_pelanggan': 'Rina',
          'nama_layanan': 'Cuci AC',
          'alamat_servis': 'Jl. Asia Afrika No. 2',
        },
      ]);

      expect(state.pesananTersedia.length, 2);

      final first = state.pesananTersedia[0];
      expect(first.isScheduledOrder, true);
      expect(first.incomingStatusBadgeText, 'Terjadwal');
      expect(first.statusLabel, 'Terjadwal');
      expect(first.releaseEstimate, isNotEmpty);

      final second = state.pesananTersedia[1];
      expect(second.isScheduledOrder, true);
      expect(second.incomingStatusBadgeText, 'Terjadwal Besok');
      expect(second.releaseEstimate, 'Rilis 30 mnt sebelum jadwal');
    });
  });
}
