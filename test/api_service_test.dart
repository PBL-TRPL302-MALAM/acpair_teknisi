import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:acpair_teknisi/models/order_data.dart';
import 'package:acpair_teknisi/models/technician_state.dart';
import 'package:acpair_teknisi/services/api_service.dart';

void main() {
  group('ApiService', () {
    test('normalizePhone formats Indonesian phone numbers consistently', () {
      expect(ApiService.normalizePhone('812 9044 1823'), '081290441823');
      expect(ApiService.normalizePhone('812-3456-7890'), '081234567890');
      expect(ApiService.normalizePhone('081290441823'), '081290441823');
      expect(ApiService.normalizePhone('+62 812-9044-1823'), '081290441823');
      expect(ApiService.normalizePhone('6281290441823'), '081290441823');
    });

    test('baseUrl points to Railway production Laravel API', () {
      expect(ApiService.baseUrl, 'https://acpair.up.railway.app/api');
    });

    test('hasActiveSession and clearSession manage SharedPreferences session', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await ApiService.hasActiveSession(), isFalse);
      expect(await ApiService.getSavedSession(), isNull);

      SharedPreferences.setMockInitialValues({
        'token': 'test_token_123',
        'id': 5,
        'user_id': 5,
        'nama': 'Teknisi Aktif',
        'no_telepon': '081234567890',
        'status_ketersediaan': 'online',
      });
      expect(await ApiService.hasActiveSession(), isTrue);
      final saved = await ApiService.getSavedSession();
      expect(saved, isNotNull);
      expect(saved!['id'], 5);
      expect(saved['token'], 'test_token_123');

      await ApiService.clearSession();
      expect(await ApiService.hasActiveSession(), isFalse);
      expect(await ApiService.getSavedSession(), isNull);
    });

    test('normalizeVerificationStatus and pending verification session work properly', () async {
      expect(
        ApiService.normalizeVerificationStatus('menunggu'),
        'menunggu',
      );
      expect(
        ApiService.normalizeVerificationStatus('pending'),
        'menunggu',
      );
      expect(
        ApiService.normalizeVerificationStatus(
          null,
          rawMessage: 'Akun menunggu verifikasi Admin',
        ),
        'menunggu',
      );
      expect(
        ApiService.normalizeVerificationStatus('disetujui'),
        'disetujui',
      );
      expect(
        ApiService.normalizeVerificationStatus('ditolak'),
        'ditolak',
      );
      expect(
        ApiService.isDeactivatedAvailability('nonaktif'),
        isTrue,
      );
      expect(
        ApiService.isDeactivatedAvailability('offline'),
        isFalse,
      );

      final orderState = OrderState();
      orderState.clearTechnicianSession();
      orderState.updateTechnicianSession(
        id: 25,
        name: 'Teknisi Nonaktif',
        phone: '081200009999',
        statusKetersediaan: 'nonaktif',
      );
      expect(orderState.isDeactivated, isTrue);
      expect(orderState.isOnline, isFalse);
      // Tombol power tidak boleh mengubah status nonaktif ke online
      orderState.toggleOnline(true);
      expect(orderState.isOnline, isFalse);
      orderState.clearTechnicianSession();
      orderState.setPendingVerificationSession(
        id: 19,
        name: 'Budi Teknisi',
        phone: '081299998888',
        pin: '123456',
        statusVerifikasi: 'menunggu',
      );

      expect(orderState.pendingVerificationId, 19);
      expect(orderState.pendingVerificationName, 'Budi Teknisi');
      expect(orderState.pendingVerificationPhone, '081299998888');
      expect(orderState.pendingVerificationPin, '123456');
      expect(orderState.pendingVerificationStatus, 'menunggu');
      expect(orderState.technician.isApproved, isFalse);

      // Setelah disetujui Admin, simpan ke SharedPreferences
      SharedPreferences.setMockInitialValues({});
      await ApiService.saveApprovedSession(
        token: 'token_approved_19',
        id: 19,
        nama: 'Budi Teknisi',
        noTelepon: '081299998888',
        statusKetersediaan: 'offline',
        domisiliKota: 'Jl. Merdeka No. 10, Bandung',
        kompetensi: 'Keahlian: Cuci AC Inverter',
      );
      expect(await ApiService.hasActiveSession(), isTrue);
      final saved = await ApiService.getSavedSession();
      expect(saved?['id'], 19);
      expect(saved?['token'], 'token_approved_19');
    });

    test('buildRegisterTeknisiMultipartRequest attaches foto_kamera_depan, dokumen_verifikasi, and dokumen_pendukung via POST', () async {
      final tempDir = await Directory.systemTemp.createTemp('acpair_multipart_test');
      final selfieFile = File('${tempDir.path}${Platform.pathSeparator}selfie.jpg');
      final ktpFile = File('${tempDir.path}${Platform.pathSeparator}ktp.jpg');
      final certFile = File('${tempDir.path}${Platform.pathSeparator}sertifikat.pdf');
      await selfieFile.writeAsBytes(const <int>[1, 2, 3]);
      await ktpFile.writeAsBytes(const <int>[4, 5, 6]);
      await certFile.writeAsBytes(const <int>[7, 8, 9]);

      try {
        final request = await ApiService.buildRegisterTeknisiMultipartRequest(
          uri: Uri.parse('${ApiService.baseUrl}/auth/register/teknisi'),
          fields: const {
            'nama': 'Budi',
            'no_telepon': '081234567890',
            'email': 'budi@example.com',
            'otp_verified_token': 'verified_tok_123',
          },
          fotoKameraDepanPath: selfieFile.path,
          dokumenVerifikasiPath: ktpFile.path,
          dokumenPendukungPath: certFile.path,
        );

        expect(request.method, 'POST');
        expect(request.fields['email'], 'budi@example.com');
        expect(request.fields['otp_verified_token'], 'verified_tok_123');
        expect(
          request.files.map((f) => f.field).toList(),
          ['foto_kamera_depan', 'dokumen_verifikasi', 'dokumen_pendukung'],
        );
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('extractOtpVerifiedToken prioritizes otp_verified_token in data/root before legacy keys', () {
      expect(
        ApiService.extractOtpVerifiedToken({
          'token': 'legacy_root',
          'otp_verified_token': 'root_verified',
          'data': {
            'token': 'legacy_data',
            'otp_verified_token': 'data_verified',
          },
        }),
        'data_verified',
      );

      expect(
        ApiService.extractOtpVerifiedToken({
          'token': 'legacy_root',
          'otp_verified_token': 'root_verified',
          'data': {'token': 'legacy_data'},
        }),
        'root_verified',
      );

      expect(
        ApiService.extractOtpVerifiedToken({
          'data': {'token': 'legacy_data'},
        }),
        'legacy_data',
      );
    });
  });

  group('TechnicianRegistrationData', () {
    test('starts with empty non-dummy fields', () {
      final data = TechnicianRegistrationData();
      expect(data.fullName, isEmpty);
      expect(data.phone, isEmpty);
      expect(data.pin, isEmpty);
      expect(data.domisiliKota, isEmpty);
      expect(data.latitude, isNull);
      expect(data.longitude, isNull);
      expect(data.skills, isEmpty);
      expect(data.experience, isEmpty);
      expect(data.tools, isEmpty);
      expect(data.otp, isEmpty);
      expect(data.selfieFilePath, isNull);
      expect(data.selfieFileName, isEmpty);
      expect(data.selfieFileSize, isEmpty);
      expect(data.ktpFilePath, isNull);
      expect(data.ktpFileName, isEmpty);
      expect(data.certificateFilePath, isNull);
      expect(data.certificateFileName, isEmpty);
      expect(data.partnerId, isEmpty);
      expect(data.buildKompetensiSummary(), isEmpty);
    });

    test('buildKompetensiSummary formats skills, experience, and tools cleanly', () {
      final full = TechnicianRegistrationData(
        skills: ['Cuci AC Inverter', 'Isi Freon R32 / R410A'],
        experience: '1 - 3 Tahun',
        tools: ['Manifold Gauge & Pompa Vakum', 'Jet Cleaner AC & Terpal Plastik'],
      );
      expect(
        full.buildKompetensiSummary(),
        'Keahlian: Cuci AC Inverter, Isi Freon R32 / R410A | Pengalaman: 1 - 3 Tahun | Alat Mandiri: Manifold Gauge & Pompa Vakum, Jet Cleaner AC & Terpal Plastik',
      );

      final skillsOnly = TechnicianRegistrationData(
        skills: ['Cuci AC Inverter'],
      );
      expect(skillsOnly.buildKompetensiSummary(), 'Keahlian: Cuci AC Inverter');

      final noTools = TechnicianRegistrationData(
        skills: ['Cuci AC Inverter'],
        experience: '< 1 Tahun',
      );
      expect(
        noTools.buildKompetensiSummary(),
        'Keahlian: Cuci AC Inverter | Pengalaman: < 1 Tahun',
      );
    });

    test('supports manual Alamat Domisili (Sesuai KTP) stored in domisiliKota', () {
      final state = TechnicianState();
      state.reset();

      state.updateDomisiliKota(
        'Jl. Soekarno Hatta No. 120, RT 03/RW 05, Kota Bandung',
      );
      expect(
        state.data.domisiliKota,
        'Jl. Soekarno Hatta No. 120, RT 03/RW 05, Kota Bandung',
      );
    });

    test('updateSelfieFile and clearSelfieFile manage front-camera photo state', () {
      final state = TechnicianState();
      state.reset();

      state.updateSelfieFile(
        path: '/tmp/selfie_depan.jpg',
        name: 'selfie_depan.jpg',
        size: '240 KB',
      );
      expect(state.data.selfieFilePath, '/tmp/selfie_depan.jpg');
      expect(state.data.selfieFileName, 'selfie_depan.jpg');
      expect(state.data.selfieFileSize, '240 KB');

      state.clearSelfieFile();
      expect(state.data.selfieFilePath, isNull);
      expect(state.data.selfieFileName, isEmpty);
      expect(state.data.selfieFileSize, isEmpty);
    });

    test('persists and restores registration email OTP draft and cooldown', () async {
      SharedPreferences.setMockInitialValues({});
      final state = TechnicianState();
      state.reset();

      state.updateEmail('teknisi@example.com');
      state.updateOtp('654321');
      state.setOtpSentMetadata(
        email: 'teknisi@example.com',
        cooldownSeconds: 45,
        ttlSeconds: 300,
      );
      state.setOtpVerified(
        email: 'teknisi@example.com',
        token: 'tok_verified_999',
      );
      await state.saveDraftToPrefs();

      state.data = TechnicianRegistrationData();
      await state.restoreDraftFromPrefs();

      expect(state.data.email, 'teknisi@example.com');
      expect(state.data.otp, '654321');
      expect(state.data.isEmailOtpVerified, isTrue);
      expect(state.data.otpVerifiedToken, 'tok_verified_999');
      expect(state.remainingCooldownSeconds(), greaterThan(0));

      // Changing email invalidates previous OTP verification
      state.updateEmail('other@example.com');
      expect(state.data.isEmailOtpVerified, isFalse);
      expect(state.data.otpVerifiedToken, isEmpty);
    });

    test('prefillForResubmission parses existing technician profile and skills for rejected account', () {
      final state = TechnicianState();
      state.reset();

      state.prefillForResubmission(
        teknisiId: 27,
        fullName: 'Rudi Hartono',
        phone: '+62 81234567890',
        pin: '654321',
        domisiliKota: 'Jl. Cibaduyut No. 45, Bandung',
        kompetensi:
            'Keahlian: Cuci AC Inverter, Isi Freon R32 / R410A | Pengalaman: 3 - 5 Tahun | Alat Mandiri: Manifold Gauge & Pompa Vakum',
        rejectionNote: 'Foto KTP kurang jelas / buram.',
      );

      expect(state.data.isResubmission, isTrue);
      expect(state.data.teknisiId, 27);
      expect(state.data.fullName, 'Rudi Hartono');
      expect(state.data.phone, '081234567890');
      expect(state.data.pin, '654321');
      expect(state.data.domisiliKota, 'Jl. Cibaduyut No. 45, Bandung');
      expect(state.data.rejectionNote, 'Foto KTP kurang jelas / buram.');
      expect(
        state.data.skills,
        containsAll(['Cuci AC Inverter', 'Isi Freon R32 / R410A']),
      );
      expect(state.data.experience, '3 - 5 Tahun');
      expect(state.data.tools, contains('Manifold Gauge & Pompa Vakum'));
    });
  });

  group('OrderModel & OrderState', () {
    test('maps staged active order status transitions correctly', () {
      final diterima = OrderModel.fromJson({
        'id': 10,
        'status': 'diterima',
        'nama_pelanggan': 'Andi',
        'nama_layanan': 'Cuci AC',
        'alamat_servis': 'Jl. Sudirman No. 1',
        'total_biaya': 150000,
      });
      expect(diterima.nextStatusValue, 'menuju_lokasi');
      expect(diterima.nextActionLabel, 'Menuju Lokasi');
      expect(diterima.price, 'Rp 150.000');

      final otw = OrderModel.fromJson({
        'id': 10,
        'status': 'menuju_lokasi',
        'nama_pelanggan': 'Andi',
        'nama_layanan': 'Cuci AC',
        'alamat_servis': 'Jl. Sudirman No. 1',
        'total_biaya': 150000,
      });
      expect(otw.nextStatusValue, 'dikerjakan');
      expect(otw.nextActionLabel, 'Mulai Pengerjaan');

      final working = OrderModel.fromJson({
        'id': 10,
        'status': 'dikerjakan',
        'nama_pelanggan': 'Andi',
        'nama_layanan': 'Cuci AC',
        'alamat_servis': 'Jl. Sudirman No. 1',
        'total_biaya': 150000,
      });
      expect(working.nextStatusValue, 'selesai');
      expect(working.nextActionLabel, 'Selesaikan Pekerjaan');
    });

    test('parses Laravel decimal string cost and alamat_detail correctly', () {
      final order1 = OrderModel.fromJson({
        'id': 31,
        'status': 'menunggu_teknisi',
        'nama_pelanggan': 'Siti',
        'nama_layanan': 'Cuci AC',
        'estimasi_biaya': '75000.00',
        'alamat_detail': 'Jl. Merdeka No. 10, Bandung',
      });
      expect(order1.totalBiaya, 75000.0);
      expect(order1.price, 'Rp 75.000');
      expect(order1.address, 'Jl. Merdeka No. 10, Bandung');

      final order2 = OrderModel.fromJson({
        'id': 32,
        'status': 'diterima',
        'nama_pelanggan': 'Rudi',
        'nama_layanan': 'Isi Freon',
        'estimasi_biaya': null,
        'biaya_final': '125000.00',
        'alamat': 'Jl. Asia Afrika No. 5',
      });
      expect(order2.totalBiaya, 125000.0);
      expect(order2.price, 'Rp 125.000');
      expect(order2.address, 'Jl. Asia Afrika No. 5');

      final order3 = OrderModel.fromJson({
        'id': 33,
        'status': 'menuju_lokasi',
        'nama_pelanggan': 'Bima',
        'biaya_utama': '90000.00',
      });
      expect(order3.price, 'Rp 90.000');
      expect(order3.address, '-');
    });

    test('parses TemuanModel and order billing details correctly', () {
      final t1 = TemuanModel.fromJson({
        'id': 1,
        'order_id': 40,
        'deskripsi': 'Kebocoran pipa outdoor',
        'estimasi_biaya': '150000.00',
        'status': 'menunggu',
      });
      expect(t1.isPending, isTrue);
      expect(t1.statusLabel, 'Menunggu');
      expect(t1.formattedPrice, 'Rp 150.000');

      final t2 = TemuanModel.fromJson({
        'id': 2,
        'order_id': 40,
        'deskripsi': 'Ganti kapasitor',
        'estimasi_biaya': 85000,
        'status': 'disetujui',
      });
      expect(t2.isApproved, isTrue);
      expect(t2.statusLabel, 'Disetujui');

      final completedOrder = OrderModel.fromJson({
        'id': 40,
        'status': 'selesai',
        'nama_pelanggan': 'Dewi',
        'nama_layanan': 'Cuci AC',
        'alamat_detail': 'Jl. Diponegoro No. 20',
        'biaya_utama': '75000.00',
        'biaya_tambahan_total': '85000.00',
        'biaya_final': '160000.00',
        'metode_pembayaran': 'tunai',
        'status_pembayaran': 'belum_bayar',
      });
      expect(completedOrder.biayaUtama, 75000.0);
      expect(completedOrder.biayaTambahanTotal, 85000.0);
      expect(completedOrder.biayaFinal, 160000.0);
      expect(completedOrder.price, 'Rp 160.000');
      expect(completedOrder.isCashPayment, isTrue);
      expect(completedOrder.isPaid, isFalse);
      expect(completedOrder.paymentStatusLabel, 'Belum Lunas');

      final settledOrder = OrderModel.fromJson({
        'id': 41,
        'status': 'selesai',
        'nama_pelanggan': 'Budi',
        'nama_layanan': 'Cuci AC',
        'alamat_detail': 'Jl. Sudirman No. 1',
        'biaya_final': '75000.00',
        'metode_pembayaran': 'qris',
        'status_pembayaran': 'settlement',
        'transaction_id': 'TRX-MIDTRANS-9988',
      });
      expect(settledOrder.isSettlement, isTrue);
      expect(settledOrder.isPaid, isTrue);
      expect(settledOrder.paymentStatusLabel, 'Lunas (settlement)');
      expect(settledOrder.transactionId, 'TRX-MIDTRANS-9988');
    });

    test('formatTodayIndonesian formats date dynamically', () {
      final date = DateTime(2026, 11, 19); // Kamis
      expect(OrderModel.formatTodayIndonesian(date), 'Kamis, 19 Nov');
    });

    test('applyDashboardData updates technician profile and order lists', () {
      final state = OrderState();
      state.clearTechnicianSession();
      state.applyDashboardData({
        'id': 7,
        'nama': 'Teknisi Uji',
        'no_telepon': '081200001111',
        'domisili_kota': 'Bandung',
        'kompetensi': 'Cuci AC Inverter, Isi Freon R32',
        'rating_rata': 0.0,
        'status_ketersediaan': 'online',
        'jumlah_pesanan_masuk': 1,
        'jumlah_proses': 1,
        'jumlah_selesai': 0,
        'pesanan_tersedia': [
          {
            'id': 21,
            'status': 'menunggu_teknisi',
            'pelanggan': {'nama': 'Pelanggan A'},
            'layanan': {'nama_layanan': 'Cuci AC'},
            'alamat_servis': 'Bandung',
            'total_biaya': 85000,
          },
        ],
        'pesanan_aktif': [
          {
            'id': 22,
            'status': 'diterima',
            'pelanggan': {'nama': 'Pelanggan B'},
            'layanan': {'nama_layanan': 'Isi Freon'},
            'alamat_servis': 'Cimahi',
            'total_biaya': 200000,
          },
        ],
        'riwayat_pesanan': [],
      });

      expect(state.technician.id, 7);
      expect(state.technician.name, 'Teknisi Uji');
      expect(state.technician.domisiliKota, 'Bandung');
      expect(state.technician.formattedRating, '0.0');
      expect(state.technician.kompetensiList.length, 2);
      expect(state.isOnline, isTrue);
      expect(state.jumlahPesananMasuk, 1);
      expect(state.jumlahProses, 1);
      expect(state.jumlahSelesai, 0);
      expect(state.pesananTersedia.length, 1);
      expect(state.pesananAktif.length, 1);
      expect(state.riwayatPesanan, isEmpty);
      expect(state.hasActiveOrder, isTrue);
    });

    test('filters completed and cancelled orders out of pesananAktif into riwayatPesanan', () {
      final state = OrderState();
      state.clearTechnicianSession();
      state.applyDashboardData({
        'id': 7,
        'nama': 'Teknisi Uji',
        'status_ketersediaan': 'online',
        'jumlah_proses': 2,
        'pesanan_aktif': [
          {
            'id': 6,
            'kode_order': 'ORD-6',
            'status': 'selesai',
            'nama_pelanggan': 'Pelanggan 6',
            'nama_layanan': 'Cuci AC',
            'alamat_detail': 'Jl. A',
            'biaya_final': '75000.00',
          },
          {
            'id': 7,
            'kode_order': 'ORD-7',
            'status': 'dibatalkan',
            'nama_pelanggan': 'Pelanggan 7',
            'nama_layanan': 'Isi Freon',
            'alamat_detail': 'Jl. B',
            'estimasi_biaya': '100000.00',
          },
        ],
        'riwayat_pesanan': [],
      });

      expect(state.pesananAktif, isEmpty);
      expect(state.hasActiveOrder, isFalse);
      expect(state.jumlahProses, 0);
      expect(state.riwayatPesanan.length, 2);
      expect(state.jumlahSelesai, 1);
    });

    test('applyHistoryAndRatingData filters history and merges ratings by order_id', () {
      final state = OrderState();
      state.clearTechnicianSession();
      state.applyHistoryAndRatingData(
        ordersRaw: [
          {
            'id': 101,
            'status': 'selesai',
            'nama_pelanggan': 'Ibu Sari',
            'nama_layanan': 'Cuci AC',
            'alamat_detail': 'Jl. Melati 1',
            'biaya_final': '75000.00',
          },
          {
            'id': 102,
            'status': 'selesai',
            'nama_pelanggan': 'Bpk. Doni',
            'nama_layanan': 'Isi Freon',
            'alamat_detail': 'Jl. Mawar 2',
            'biaya_final': '150000.00',
          },
          {
            'id': 103,
            'status': 'dibatalkan',
            'nama_pelanggan': 'Andi',
            'nama_layanan': 'Bongkar Pasang',
            'alamat_detail': 'Jl. Kenanga 3',
            'estimasi_biaya': '250000.00',
          },
          {
            'id': 104,
            'status': 'dikerjakan',
            'nama_pelanggan': 'Budi',
            'nama_layanan': 'Cuci AC',
          },
        ],
        ratingData: {
          'rating_rata': 4.8,
          'jumlah_ulasan': 1,
          'reviews': [
            {
              'order_id': 101,
              'rating': 5,
              'komentar': 'Teknisi sangat rapi dan cepat!',
            },
          ],
        },
      );

      expect(state.technician.rating, 4.8);
      expect(state.technician.reviewsCount, 1);
      expect(state.riwayatPesanan.length, 3);
      expect(state.jumlahSelesai, 2);
      expect(state.riwayatPesanan[0].rating, 5.0);
      expect(state.riwayatPesanan[0].review, 'Teknisi sangat rapi dan cepat!');
      expect(state.riwayatPesanan[1].rating, isNull);
      expect(state.riwayatPesanan[1].review, isEmpty);
    });

    test('NotificationModel parses judul, pesan, waktu, and order_id', () {
      final n1 = NotificationModel.fromJson({
        'id': 1,
        'judul': 'Pesanan Baru',
        'pesan': 'Ada pesanan servis AC masuk dari pelanggan.',
        'waktu': '2026-11-26T10:30:00Z',
        'order_id': 42,
        'is_read': false,
      });
      expect(n1.id, 1);
      expect(n1.judul, 'Pesanan Baru');
      expect(n1.pesan, 'Ada pesanan servis AC masuk dari pelanggan.');
      expect(n1.orderId, 42);
      expect(n1.isRead, isFalse);

      final n2 = NotificationModel.fromJson({
        'id': 2,
        'title': 'Info Akun',
        'message': 'Akun teknisi aktif.',
        'waktu': 'Baru saja',
      });
      expect(n2.judul, 'Info Akun');
      expect(n2.pesan, 'Akun teknisi aktif.');
      expect(n2.waktu, 'Baru saja');
      expect(n2.orderId, isNull);
    });

    test('parses lokasi_lat, lokasi_lng, AC details, and calculates route distance & ETA', () {
      final order = OrderModel.fromJson({
        'id': 55,
        'kode_order': 'ORD-55',
        'status': 'menunggu_teknisi',
        'nama_pelanggan': 'Rina Kartika',
        'nama_layanan': 'Cuci AC Inverter',
        'merk_ac': 'Daikin',
        'tipe_ac': 'Inverter',
        'kapasitas_pk': '1.5 PK',
        'jumlah_unit': 2,
        'lokasi_lat': '-6.900000',
        'lokasi_lng': '107.630000',
        'alamat_detail': 'Jl. Dago No. 88, Bandung',
        'estimasi_biaya': '150000.00',
      });

      expect(order.id, '#ORD-55');
      expect(order.latitude, closeTo(-6.900000, 0.00001));
      expect(order.longitude, closeTo(107.630000, 0.00001));
      expect(order.merkAc, 'Daikin');
      expect(order.tipeAc, 'Inverter');
      expect(order.kapasitasPk, '1.5 PK');
      expect(order.acType, 'Daikin • Inverter • 1.5 PK');
      expect(order.unitCount, 2);

      final double? distKm = order.calculateRouteDistanceKm(
        techLat: -6.917464,
        techLng: 107.619123,
      );
      expect(distKm, isNotNull);
      expect(distKm!, greaterThan(1.0));
      expect(distKm, lessThan(10.0));
      expect(
        order.formattedDistanceKm(techLat: -6.917464, techLng: 107.619123),
        contains('km'),
      );
      expect(
        order.formattedEta(techLat: -6.917464, techLng: 107.619123),
        contains('mnt'),
      );
      expect(
        order.formattedCompactRouteBadge(
          techLat: -6.917464,
          techLng: 107.619123,
        ),
        matches(RegExp(r'^\d+\.\d km \(±\d+ mnt\)$')),
      );

      final shortOrder = OrderModel.fromJson({
        'id': 56,
        'kode_order': 'ORD-13',
        'status': 'menunggu_teknisi',
        'nama_pelanggan': 'Budi',
        'nama_layanan': 'Cuci AC',
        'lokasi_lat': '-6.915800',
        'lokasi_lng': '107.619500',
        'estimasi_biaya': '75000.00',
      });
      expect(
        shortOrder.formattedDistanceKm(techLat: -6.917464, techLng: 107.619123),
        '0.2 km',
      );
      expect(
        shortOrder.formattedCompactRouteBadge(
          techLat: -6.917464,
          techLng: 107.619123,
        ),
        '0.2 km (±3 mnt)',
      );

      // Tanpa koordinat teknisi, jangan gunakan angka dummy 45.0 km atau -6.9175
      OrderState().clearTechnicianSession();
      expect(order.calculateRouteDistanceKm(), isNull);
      expect(order.formattedDistanceKm(), 'Menunggu GPS');
      expect(order.formattedEta(), 'Menghitung...');
      expect(order.formattedCompactRouteBadge(), 'Cek Rute');
    });

    test('rejectOrderLocally hides incoming order locally without deleting database record', () {
      final state = OrderState();
      state.clearTechnicianSession();
      state.applyDashboardData({
        'id': 7,
        'nama': 'Teknisi Uji',
        'status_ketersediaan': 'online',
        'pesanan_tersedia': [
          {
            'id': 71,
            'status': 'menunggu_teknisi',
            'nama_pelanggan': 'Pelanggan 71',
            'nama_layanan': 'Cuci AC',
            'estimasi_biaya': 75000,
          },
          {
            'id': 72,
            'status': 'menunggu_teknisi',
            'nama_pelanggan': 'Pelanggan 72',
            'nama_layanan': 'Isi Freon',
            'estimasi_biaya': 150000,
          },
        ],
        'pesanan_aktif': [],
        'riwayat_pesanan': [],
      });

      expect(state.pesananTersedia.length, 2);
      expect(state.jumlahPesananMasuk, 2);

      // Tolak pesanan pertama secara lokal
      state.rejectOrderLocally(state.pesananTersedia.first);

      expect(state.pesananTersedia.length, 1);
      expect(state.pesananTersedia.first.orderId, 72);
      expect(state.jumlahPesananMasuk, 1);

      // Saat dashboard dimuat ulang dari API, pesanan #71 tetap disembunyikan secara lokal
      state.applyDashboardData({
        'id': 7,
        'nama': 'Teknisi Uji',
        'status_ketersediaan': 'online',
        'pesanan_tersedia': [
          {
            'id': 71,
            'status': 'menunggu_teknisi',
            'nama_pelanggan': 'Pelanggan 71',
            'nama_layanan': 'Cuci AC',
            'estimasi_biaya': 75000,
          },
          {
            'id': 72,
            'status': 'menunggu_teknisi',
            'nama_pelanggan': 'Pelanggan 72',
            'nama_layanan': 'Isi Freon',
            'estimasi_biaya': 150000,
          },
        ],
        'pesanan_aktif': [],
        'riwayat_pesanan': [],
      });

      expect(state.pesananTersedia.length, 1);
      expect(state.pesananTersedia.first.orderId, 72);
      expect(state.jumlahPesananMasuk, 1);
    });

    test('markNotificationAsRead and markAllNotificationsAsRead persist read keys in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'id': 9,
        'user_id': 9,
      });

      expect(await ApiService.getReadNotificationKeys(userId: 9), isEmpty);

      await ApiService.markNotificationAsRead(
        notificationId: 101,
        orderId: 50,
        judul: 'Pesanan Baru',
        waktu: '10:00',
        userId: 9,
      );

      final readAfterSingle = await ApiService.getReadNotificationKeys(userId: 9);
      expect(readAfterSingle, contains('id_101'));

      await ApiService.markAllNotificationsAsRead(
        keys: ['id_102', 'sig_51_Pembayaran Lunas_10:30'],
        notificationIds: [102, 103],
        userId: 9,
      );

      final readAfterAll = await ApiService.getReadNotificationKeys(userId: 9);
      expect(
        readAfterAll,
        containsAll([
          'id_101',
          'id_102',
          'id_103',
          'sig_51_Pembayaran Lunas_10:30',
        ]),
      );

      // Setelah logout (clearSession) dan login ulang, status notifikasi yang sudah dibaca tetap tersimpan
      await ApiService.clearSession();
      await ApiService.saveApprovedSession(
        token: 'relogin_token_9',
        id: 9,
        nama: 'Teknisi Uji',
        noTelepon: '081234567890',
        statusKetersediaan: 'online',
      );
      final readAfterRelogin = await ApiService.getReadNotificationKeys(userId: 9);
      expect(
        readAfterRelogin,
        containsAll([
          'id_101',
          'id_102',
          'id_103',
          'sig_51_Pembayaran Lunas_10:30',
        ]),
      );

      // Pastikan notifikasi dengan waktu relatif yang berubah saat login ulang tetap cocok dengan cache
      final firstLoginNotif = NotificationModel.fromJson({
        'judul': 'Pesanan Baru Masuk',
        'pesan': 'Ada pesanan servis AC #ORD-88 di Bandung.',
        'waktu': '2 menit yang lalu',
      });
      final firstKeys = ApiService.buildNotificationKeysForModel(
        firstLoginNotif,
        index: 0,
      );
      await ApiService.markAllNotificationsAsRead(keys: firstKeys, userId: 9);

      await ApiService.clearSession();
      await ApiService.saveApprovedSession(
        token: 'relogin_token_9_b',
        id: 9,
        nama: 'Teknisi Uji',
        noTelepon: '081234567890',
        statusKetersediaan: 'online',
      );

      final secondLoginNotif = NotificationModel.fromJson({
        'judul': 'Pesanan Baru Masuk',
        'pesan': 'Ada pesanan servis AC #ORD-88 di Bandung.',
        'waktu': '15 menit yang lalu',
      });
      final secondKeys = ApiService.buildNotificationKeysForModel(
        secondLoginNotif,
        index: 0,
      );
      final cachedKeys = await ApiService.getReadNotificationKeys(userId: 9);
      expect(secondKeys.any((k) => cachedKeys.contains(k)), isTrue);
    });

    test('updateTechnicianProfile and changeTechnicianPin validate and persist profile & PIN updates', () async {
      SharedPreferences.setMockInitialValues({
        'token': 'token_11',
        'id': 11,
        'user_id': 11,
        'nama': 'Andi Lama',
        'no_telepon': '081211112222',
        'domisili_kota': 'Jakarta',
        'kompetensi': 'Cuci AC',
        'saved_pin': '123456',
        'saved_pin_11': '123456',
      });

      final updateRes = await ApiService.updateTechnicianProfile(
        teknisiId: 11,
        nama: 'Andi Pratama',
        noTelepon: '0812 9999 8888',
        domisiliKota: 'Bandung',
        kompetensi: 'Cuci & Pembersihan AC, Tambah / Isi Freon',
        dokumenVerifikasiName: 'ktp_andi.jpg',
      );
      expect(updateRes.success, isTrue);
      expect(OrderState().technician.name, 'Andi Pratama');
      expect(OrderState().technician.phone, '081299998888');
      expect(OrderState().technician.domisiliKota, 'Bandung');

      final savedDocs = await ApiService.getSavedProfileDocuments(teknisiId: 11);
      expect(savedDocs['ktp_name'], 'ktp_andi.jpg');

      final wrongOldPinRes = await ApiService.changeTechnicianPin(
        teknisiId: 11,
        currentPin: '000000',
        newPin: '654321',
        confirmPin: '654321',
      );
      expect(wrongOldPinRes.success, isFalse);

      final validPinRes = await ApiService.changeTechnicianPin(
        teknisiId: 11,
        currentPin: '123456',
        newPin: '654321',
        confirmPin: '654321',
      );
      expect(validPinRes.success, isTrue);
    });
  });
}
