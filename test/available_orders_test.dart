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
    });
  });
}
