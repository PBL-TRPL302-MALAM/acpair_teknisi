import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:acpair_teknisi/models/technician_state.dart';
import 'package:acpair_teknisi/screens/register_step2_screen.dart';
import 'package:acpair_teknisi/screens/register_step3_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TechnicianState().reset();
  });

  tearDown(() {
    TechnicianState().reset();
  });

  testWidgets(
    'Step 2 displays email OTP verification and blocks incomplete OTP',
    (WidgetTester tester) async {
      TechnicianState().updateEmail('teknisi@example.com');
      TechnicianState().setOtpSentMetadata(
        email: 'teknisi@example.com',
        cooldownSeconds: 40,
        ttlSeconds: 300,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: RegisterStep2Screen(autoSendOnInit: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Langkah 2 dari 3: Verifikasi OTP Email'), findsOneWidget);
      expect(find.text('teknisi@example.com'), findsOneWidget);
      expect(find.text('Verifikasi OTP & Lanjut'), findsOneWidget);

      await tester.tap(find.text('Verifikasi OTP & Lanjut'));
      await tester.pump();

      expect(
        find.text('Masukkan 6-digit kode OTP yang dikirim ke email Anda.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Step 2 displays lock banner and countdown when OTP is locked',
    (WidgetTester tester) async {
      TechnicianState().updateEmail('teknisi@example.com');
      TechnicianState().setOtpSentMetadata(
        email: 'teknisi@example.com',
        cooldownSeconds: 120,
        ttlSeconds: 300,
        isLocked: true,
        attemptsRemaining: 0,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: RegisterStep2Screen(autoSendOnInit: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('OTP dikunci sementara karena terlalu banyak percobaan.'),
        findsOneWidget,
      );
      expect(find.textContaining('Buka kunci dalam '), findsOneWidget);
    },
  );

  testWidgets(
    'Step 3 displays mandatory front-camera selfie, mandatory KTP, and optional certificate',
    (WidgetTester tester) async {
      TechnicianState().updateEmail('teknisi@example.com');
      TechnicianState().setOtpVerified(
        email: 'teknisi@example.com',
        token: 'verified_tok_1',
      );

      await tester.pumpWidget(
        const MaterialApp(home: RegisterStep3Screen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Langkah 3 dari 3: Dokumen & Identitas'), findsOneWidget);
      expect(find.text('Email Terverifikasi OTP'), findsOneWidget);
      expect(find.text('Foto Wajah (Kamera Depan)'), findsOneWidget);
      expect(find.text('Foto Dokumen Verifikasi (e-KTP)'), findsOneWidget);
      expect(find.text('Sertifikat Keahlian BNSP / HVAC'), findsOneWidget);
      expect(find.text('Wajib'), findsNWidgets(2));
      expect(find.text('Opsional'), findsOneWidget);
      expect(find.text('Ambil Foto Kamera Depan'), findsOneWidget);
    },
  );

  testWidgets(
    'Step 3 blocks submission with clear error when front-camera photo is missing',
    (WidgetTester tester) async {
      TechnicianState().updateEmail('teknisi@example.com');
      TechnicianState().setOtpVerified(
        email: 'teknisi@example.com',
        token: 'verified_tok_1',
      );

      await tester.pumpWidget(
        const MaterialApp(home: RegisterStep3Screen()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kirim Pendaftaran & Verifikasi'));
      await tester.pump();

      expect(
        find.text(
          'Foto kamera depan wajib diambil terlebih dahulu sebelum mengirim pendaftaran.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Step 3 shows selfie preview with retake button and blocks submit if KTP is missing',
    (WidgetTester tester) async {
      final tempDir = await Directory.systemTemp.createTemp('acpair_selfie_test');
      final selfieFile = File('${tempDir.path}${Platform.pathSeparator}selfie.jpg');
      await selfieFile.writeAsBytes(const <int>[1, 2, 3, 4]);

      try {
        TechnicianState().updateEmail('teknisi@example.com');
        TechnicianState().setOtpVerified(
          email: 'teknisi@example.com',
          token: 'verified_tok_1',
        );
        TechnicianState().updateSelfieFile(
          path: selfieFile.path,
          name: 'selfie.jpg',
          size: '1 KB',
        );

        await tester.pumpWidget(
          const MaterialApp(home: RegisterStep3Screen()),
        );
        await tester.pumpAndSettle();

        expect(find.text('selfie.jpg'), findsOneWidget);
        expect(find.text('Ambil Ulang Foto Kamera Depan'), findsOneWidget);

        await tester.tap(find.text('Kirim Pendaftaran & Verifikasi'));
        await tester.pump();

        expect(
          find.text(
            'Foto e-KTP wajib diunggah terlebih dahulu sebelum mengirim pendaftaran.',
          ),
          findsOneWidget,
        );
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    },
  );
}
