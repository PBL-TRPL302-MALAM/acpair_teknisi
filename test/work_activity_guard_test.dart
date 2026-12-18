import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:acpair_teknisi/models/order_data.dart';
import 'package:acpair_teknisi/screens/work_activity_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    OrderState().clearTechnicianSession();
  });

  tearDown(() {
    OrderState().clearTechnicianSession();
  });

  group('OrderModel and OrderState payment-aware tab classification', () {
    test('keeps completed unpaid orders in pesananAktif and excludes them from riwayatPesanan', () {
      final state = OrderState();
      state.applyDashboardData({
        'id': 7,
        'status_ketersediaan': 'online',
        'status_verifikasi': 'disetujui',
        'pesanan_aktif': [
          {
            'id': 25,
            'kode_order': 'ORD-25',
            'status': 'selesai',
            'status_pembayaran': 'belum_bayar',
            'nama_pelanggan': 'Dwiki',
            'nama_layanan': 'Cuci AC',
            'alamat_servis': 'Jl. Uranus No. 4',
            'biaya_utama': 95000,
            'biaya_final': 95000,
          },
        ],
        'riwayat_pesanan': [
          {
            'id': 24,
            'kode_order': 'ORD-24',
            'status': 'selesai',
            'status_pembayaran': 'settlement',
            'nama_pelanggan': 'Budi',
            'nama_layanan': 'Isi Freon',
            'alamat_servis': 'Jl. Merdeka No. 1',
            'biaya_utama': 150000,
            'biaya_final': 150000,
          },
          {
            'id': 23,
            'kode_order': 'ORD-23',
            'status': 'dibatalkan',
            'status_pembayaran': 'belum_bayar',
            'nama_pelanggan': 'Siti',
            'nama_layanan': 'Bongkar Pasang',
            'alamat_servis': 'Jl. Sudirman No. 2',
            'biaya_utama': 200000,
            'biaya_final': 200000,
          },
        ],
      });

      expect(state.pesananAktif.length, 1);
      expect(state.pesananAktif.first.orderId, 25);
      expect(state.pesananAktif.first.isUnpaidCompleted, isTrue);
      expect(state.hasActiveOrder, isTrue);
      expect(state.hasUnpaidOrder, isTrue);

      expect(state.riwayatPesanan.length, 2);
      expect(state.riwayatPesanan.map((o) => o.orderId), containsAll([24, 23]));
      expect(state.jumlahProses, 1);
      expect(state.jumlahSelesai, 1);
    });

    test('moves order to riwayatPesanan and clears guard once payment is settlement', () {
      final state = OrderState();
      state.applyHistoryAndRatingData(
        ordersRaw: [
          {
            'id': 25,
            'kode_order': 'ORD-25',
            'status': 'selesai',
            'status_pembayaran': 'settlement',
            'nama_pelanggan': 'Dwiki',
            'nama_layanan': 'Cuci AC',
            'alamat_servis': 'Jl. Uranus No. 4',
            'biaya_utama': 95000,
            'biaya_final': 95000,
          },
        ],
      );

      expect(state.pesananAktif, isEmpty);
      expect(state.hasActiveOrder, isFalse);
      expect(state.hasUnpaidOrder, isFalse);
      expect(state.riwayatPesanan.length, 1);
      expect(state.riwayatPesanan.first.orderId, 25);
      expect(state.jumlahSelesai, 1);
    });
  });

  group('WorkActivityScreen UI', () {
    testWidgets('shows Selesai badge, Belum Lunas label, and Rincian Tagihan & Pembayaran in Pesanan tab', (tester) async {
      final state = OrderState();
      state.applyDashboardData({
        'id': 7,
        'status_ketersediaan': 'online',
        'status_verifikasi': 'disetujui',
        'pesanan_aktif': [
          {
            'id': 25,
            'kode_order': 'ORD-25',
            'status': 'selesai',
            'status_pembayaran': 'belum_bayar',
            'nama_pelanggan': 'Dwiki',
            'nama_layanan': 'Cuci AC',
            'alamat_servis': 'Jl. Uranus No. 4',
            'biaya_utama': 95000,
            'biaya_final': 95000,
          },
        ],
        'riwayat_pesanan': [
          {
            'id': 24,
            'kode_order': 'ORD-24',
            'status': 'selesai',
            'status_pembayaran': 'settlement',
            'nama_pelanggan': 'Budi',
            'nama_layanan': 'Isi Freon',
            'alamat_servis': 'Jl. Merdeka No. 1',
            'biaya_utama': 150000,
            'biaya_final': 150000,
          },
        ],
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: WorkActivityScreen(),
        ),
      );
      await tester.pump();

      // Tab counters: Pesanan (1) and Riwayat (1)
      expect(find.text('Pesanan'), findsOneWidget);
      expect(find.text('Riwayat'), findsOneWidget);
      expect(find.text('1'), findsNWidgets(2));

      // Active card shows Selesai + Belum Lunas + Rincian Tagihan & Pembayaran
      expect(find.text('Selesai'), findsOneWidget);
      expect(find.text('Belum Lunas'), findsOneWidget);
      expect(find.text('Rincian Tagihan & Pembayaran'), findsOneWidget);
    });
  });
}
