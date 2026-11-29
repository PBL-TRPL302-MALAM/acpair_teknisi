import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:acpair_teknisi/screens/login_screen.dart';

void main() {
  testWidgets('LoginScreen displays all technician login texts and vector icons',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LoginScreen(),
      ),
    );

    expect(find.text('AcPair Teknisi'), findsOneWidget);
    expect(find.text('Masuk Mitra Teknisi'), findsOneWidget);
    expect(
      find.text(
        'Kelola pesanan servis AC dan pantau komisi harian Anda dengan cepat.',
      ),
      findsOneWidget,
    );
    expect(find.text('Nomor HP / WhatsApp Terdaftar'), findsOneWidget);
    expect(find.text('+62'), findsOneWidget);
    expect(find.text('PIN Keamanan / Sandi 6 Digit'), findsOneWidget);
    expect(find.text('Lupa PIN?'), findsOneWidget);
    expect(
      find.text(
        'Gunakan nomor ponsel yang didaftarkan ke koordinator operasional',
      ),
      findsOneWidget,
    );
    expect(find.text('Masuk ke Aplikasi Teknisi'), findsOneWidget);
    expect(find.text('Belum terdaftar sebagai mitra teknisi?'), findsOneWidget);
    expect(
      find.text('Daftar Sekarang & Mulai Terima Job'),
      findsOneWidget,
    );

    // Verify vector icons are rendered (no emojis)
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    expect(find.byIcon(Icons.verified_user_outlined), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
  });
}
