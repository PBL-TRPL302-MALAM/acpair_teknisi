import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:acpair_teknisi/models/order_data.dart';
import 'package:acpair_teknisi/screens/service_settlement_screen.dart';

void main() {
  testWidgets('ServiceSettlementScreen shows BIAYA FINAL, static QRIS, proof options, and Konfirmasi Pembayaran', (tester) async {
    final order = OrderModel(
      orderId: 25,
      id: '#ORD-25',
      status: 'selesai',
      customerName: 'Dwiki',
      serviceTitle: 'Cuci AC Standar (1 Unit)',
      address: 'Jl. Uranus No. 4',
      time: '17 Des 2026, 17:22 WIB',
      price: 'Rp 95.000',
      totalBiaya: 95000,
      biayaUtama: 95000,
      biayaTambahanTotal: 0,
      biayaFinal: 95000,
      paymentMethod: 'qris',
      statusPembayaran: 'belum_bayar',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ServiceSettlementScreen(order: order),
      ),
    );
    await tester.pump();

    expect(find.text('BIAYA FINAL (TOTAL TAGIHAN)'), findsOneWidget);
    expect(find.text('Rp 95.000'), findsWidgets);
    expect(find.text('QRIS Statis AcPair'), findsOneWidget);
    expect(find.text('Kamera'), findsOneWidget);
    expect(find.text('Galeri'), findsOneWidget);
    expect(find.text('Konfirmasi Pembayaran'), findsOneWidget);
  });
}
