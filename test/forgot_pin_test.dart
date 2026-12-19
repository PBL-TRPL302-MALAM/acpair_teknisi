import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:acpair_teknisi/screens/forgot_pin_screen.dart';
import 'package:acpair_teknisi/screens/login_screen.dart';

void main() {
  testWidgets(
    'LoginScreen keeps phone + PIN login and opens ForgotPinScreen on Lupa PIN tap',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: LoginScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('PIN Keamanan / Sandi 6 Digit'), findsOneWidget);
      expect(find.text('Lupa PIN?'), findsOneWidget);

      await tester.ensureVisible(find.text('Lupa PIN?'));
      await tester.tap(find.text('Lupa PIN?'));
      await tester.pumpAndSettle();

      expect(find.text('Lupa PIN Keamanan'), findsOneWidget);
      expect(
        find.text('Langkah 1 dari 3: Masukkan Email Terdaftar'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ForgotPinScreen validates email before sending OTP',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ForgotPinScreen()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kirim Kode OTP'));
      await tester.pump();

      expect(
        find.text('Masukkan alamat email terdaftar yang valid.'),
        findsOneWidget,
      );
    },
  );
}
