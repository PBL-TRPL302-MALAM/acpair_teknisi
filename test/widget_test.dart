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

    expect(find.text('Masuk Mitra Teknisi'), findsOneWidget);
    expect(
      find.text(
        'Kelola pesanan servis AC dan pantau komisi harian Anda dengan cepat.',
      ),
      findsOneWidget,
    );
    expect(find.text('+62'), findsOneWidget);
    expect(find.text('Masukkan 6 digit PIN'), findsOneWidget);
    expect(find.text('Lupa PIN?'), findsOneWidget);
    expect(
      find.text(
        'Gunakan nomor ponsel yang didaftarkan ke koordinator operasional',
      ),
      findsNothing,
    );
    expect(find.text('Masuk ke Aplikasi Teknisi'), findsOneWidget);
    expect(
      find.textContaining('Belum terdaftar sebagai mitra teknisi?'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Daftar Sekarang & Mulai Terima Job'),
      findsOneWidget,
    );

    // Verify vector icons are rendered (no emojis)
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    expect(find.byIcon(Icons.verified_user_outlined), findsNothing);
  });
}
