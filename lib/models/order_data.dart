import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../config/api_config.dart';

class TechnicianAccount {
  int id;
  String name;
  String phone;
  String domisiliKota;
  String kompetensi;
  double rating;
  int reviewsCount;
  String statusKetersediaan;
  String statusVerifikasi;
  String catatanVerifikasi;
  bool isApproved;
  double? latitude;
  double? longitude;

  TechnicianAccount({
    this.id = 0,
    this.name = 'Teknisi',
    this.phone = '',
    this.domisiliKota = '',
    this.kompetensi = '',
    this.rating = 0.0,
    this.reviewsCount = 0,
    this.statusKetersediaan = 'offline',
    this.statusVerifikasi = 'disetujui',
    this.catatanVerifikasi = '',
    this.isApproved = true,
    this.latitude,
    this.longitude,
  });

  bool get isOnline => statusKetersediaan.trim().toLowerCase() == 'online';

  bool get isDeactivated {
    final String s = statusKetersediaan.trim().toLowerCase();
    return s == 'nonaktif' || s == 'non_aktif' || s == 'inactive' || s == 'suspended';
  }

  set isOnline(bool value) {
    if (isDeactivated && value) return;
    statusKetersediaan = value ? 'online' : 'offline';
  }

  String get formattedRating => rating.toStringAsFixed(1);

  String get verificationStatusLabel {
    final String s = statusVerifikasi.trim().toLowerCase();
    if (s == 'disetujui' || s == 'approved' || s == 'aktif') {
      return 'Disetujui (Terverifikasi)';
    }
    if (s == 'menunggu' || s == 'pending') {
      return 'Menunggu Verifikasi';
    }
    if (s == 'ditolak' || s == 'rejected') {
      return 'Ditolak';
    }
    return isApproved ? 'Disetujui (Terverifikasi)' : 'Menunggu Verifikasi';
  }

  List<String> get kompetensiList {
    if (kompetensi.trim().isEmpty) return const [];
    final String separator = kompetensi.contains('|') ? '|' : ',';
    return kompetensi
        .split(separator)
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'T';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }
}

class ACUnitItem {
  final String title;
  final String location;
  final String freonType;
  final String serviceDescription;

  const ACUnitItem({
    required this.title,
    required this.location,
    required this.freonType,
    required this.serviceDescription,
  });
}

class TemuanModel {
  final int id;
  final int orderId;
  final String deskripsi;
  final double estimasiBiaya;
  final String status;
  final String fotoUrl;
  final String createdAt;

  const TemuanModel({
    this.id = 0,
    this.orderId = 0,
    required this.deskripsi,
    required this.estimasiBiaya,
    this.status = 'menunggu',
    this.fotoUrl = '',
    this.createdAt = '',
  });

  String get normalizedStatus => status.trim().toLowerCase();

  bool get isApproved =>
      normalizedStatus == 'disetujui' ||
      normalizedStatus == 'approved' ||
      normalizedStatus == 'setuju';

  bool get isRejected =>
      normalizedStatus == 'ditolak' ||
      normalizedStatus == 'rejected' ||
      normalizedStatus == 'tolak';

  bool get isPending => !isApproved && !isRejected;

  String get statusLabel {
    if (isApproved) return 'Disetujui';
    if (isRejected) return 'Ditolak';
    return 'Menunggu';
  }

  String get formattedPrice => OrderModel.formatRupiah(estimasiBiaya);

  factory TemuanModel.fromJson(Map<String, dynamic> json) {
    final int id = OrderModel._parseInt(json['id'] ?? json['temuan_id']);
    final int orderId = OrderModel._parseInt(json['order_id']);
    final String deskripsi = (OrderModel._firstNonEmpty([
              json['deskripsi'],
              json['deskripsi_kerusakan'],
              json['keterangan'],
              json['catatan'],
              json['judul'],
            ]) ??
            '-')
        .toString()
        .trim();

    final dynamic rawCost = OrderModel._firstNonEmpty([
          json['estimasi_biaya'],
          json['biaya'],
          json['nominal'],
          json['harga'],
        ]) ??
        0;
    final double estimasiBiaya =
        double.tryParse(rawCost.toString().trim()) ?? 0.0;

    final String status = (OrderModel._firstNonEmpty([
              json['status_approval'],
              json['status'],
              json['status_persetujuan'],
              json['status_temuan'],
            ]) ??
            'menunggu')
        .toString()
        .trim()
        .toLowerCase();

    final String rawFotoUrl = (OrderModel._firstNonEmpty([
              json['foto_bukti'],
              json['foto_url'],
              json['foto'],
            ]) ??
            '')
        .toString()
        .trim();
    final String fotoUrl = ApiConfig.resolveUrl(rawFotoUrl);

    final String createdAt = OrderModel.formatDateTimeDisplay(
      json['created_at'] ?? json['tanggal'],
    );

    return TemuanModel(
      id: id,
      orderId: orderId,
      deskripsi: deskripsi,
      estimasiBiaya: estimasiBiaya,
      status: status,
      fotoUrl: fotoUrl,
      createdAt: createdAt,
    );
  }
}

class NotificationModel {
  final int id;
  final String rawId;
  final String judul;
  final String pesan;
  final String waktu;
  final String createdAt;
  final int? orderId;
  final bool isRead;
  final String tipe;

  const NotificationModel({
    this.id = 0,
    this.rawId = '',
    required this.judul,
    required this.pesan,
    required this.waktu,
    this.createdAt = '',
    this.orderId,
    this.isRead = false,
    this.tipe = '',
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? nestedData = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : (json['data'] is Map
            ? Map<String, dynamic>.from(json['data'] as Map)
            : null);

    final dynamic rawIdValue = OrderModel._firstNonEmpty([
      json['id'],
      json['notification_id'],
      json['id_notifikasi'],
      nestedData?['id'],
      nestedData?['notification_id'],
    ]);
    final int id = OrderModel._parseInt(rawIdValue);
    final String rawId = (rawIdValue ?? '').toString().trim();

    final String judul = (OrderModel._firstNonEmpty([
              json['judul'],
              json['title'],
              json['subject'],
              nestedData?['judul'],
              nestedData?['title'],
              nestedData?['subject'],
            ]) ??
            'Notifikasi')
        .toString()
        .trim();
    final String pesan = (OrderModel._firstNonEmpty([
              json['pesan'],
              json['message'],
              json['body'],
              json['deskripsi'],
              nestedData?['pesan'],
              nestedData?['message'],
              nestedData?['body'],
              nestedData?['deskripsi'],
            ]) ??
            '')
        .toString()
        .trim();
    final String createdAt = (OrderModel._firstNonEmpty([
              json['created_at'],
              json['tanggal'],
              nestedData?['created_at'],
              nestedData?['tanggal'],
            ]) ??
            '')
        .toString()
        .trim();
    final String waktu = OrderModel.formatDateTimeDisplay(
      OrderModel._firstNonEmpty([
        json['waktu'],
        json['created_at'],
        json['updated_at'],
        json['tanggal'],
        nestedData?['waktu'],
        nestedData?['created_at'],
      ]),
    );

    int parsedOrderId = OrderModel._parseInt(
      OrderModel._firstNonEmpty([
        json['order_id'],
        json['id_order'],
        json['pesanan_id'],
        json['id_pesanan'],
        nestedData?['order_id'],
        nestedData?['id_order'],
        nestedData?['pesanan_id'],
        nestedData?['id_pesanan'],
      ]),
    );
    if (parsedOrderId <= 0) {
      final RegExpMatch? match =
          RegExp(r'ORD-(\d+)', caseSensitive: false).firstMatch('$judul $pesan');
      if (match != null) {
        parsedOrderId = int.tryParse(match.group(1) ?? '') ?? 0;
      }
    }

    final bool isRead = json['is_read'] == true ||
        json['is_read'] == 1 ||
        json['dibaca'] == true ||
        json['dibaca'] == 1 ||
        json['read_at'] != null ||
        nestedData?['is_read'] == true ||
        nestedData?['is_read'] == 1 ||
        nestedData?['dibaca'] == true ||
        nestedData?['dibaca'] == 1;
    final String tipe = (OrderModel._firstNonEmpty([
              json['tipe'],
              json['type'],
              nestedData?['tipe'],
              nestedData?['type'],
            ]) ??
            '')
        .toString()
        .trim()
        .toLowerCase();

    return NotificationModel(
      id: id,
      rawId: rawId,
      judul: judul,
      pesan: pesan,
      waktu: waktu,
      createdAt: createdAt,
      orderId: parsedOrderId > 0 ? parsedOrderId : null,
      isRead: isRead,
      tipe: tipe,
    );
  }
}

class OrderModel {
  final int orderId;
  final String id;
  final String status;
  final String customerName;
  final String customerPhone;
  final String serviceTitle;
  final String address;
  final String distance;
  final double? jarakKm;
  final int? etaMenit;
  final String etaText;
  final String time;
  final String price;
  final double totalBiaya;
  final double biayaUtama;
  final double biayaTambahanTotal;
  final double biayaFinal;
  final String notes;
  final String landmark;
  final String paymentMethod;
  final String statusPembayaran;
  final String transactionId;
  final int unitCount;
  final String acType;
  final String merkAc;
  final String tipeAc;
  final String kapasitasPk;
  final double? rating;
  final String review;
  final double? latitude;
  final double? longitude;
  final List<ACUnitItem> units;
  final List<TemuanModel> temuanList;
  final bool isScheduled;
  final String scheduleBadge;
  final String releaseEstimate;
  bool isAccepted;

  OrderModel({
    this.orderId = 0,
    required this.id,
    this.status = 'menunggu_teknisi',
    required this.customerName,
    this.customerPhone = '',
    required this.serviceTitle,
    required this.address,
    this.distance = '',
    this.jarakKm,
    this.etaMenit,
    this.etaText = '',
    required this.time,
    required this.price,
    this.totalBiaya = 0,
    double? biayaUtama,
    this.biayaTambahanTotal = 0,
    double? biayaFinal,
    this.notes = '',
    this.landmark = '',
    this.paymentMethod = 'tunai',
    this.statusPembayaran = 'belum_bayar',
    this.transactionId = '',
    this.unitCount = 1,
    this.acType = '',
    this.merkAc = '',
    this.tipeAc = '',
    this.kapasitasPk = '',
    this.rating,
    this.review = '',
    this.latitude,
    this.longitude,
    this.units = const [],
    this.temuanList = const [],
    this.isScheduled = false,
    this.scheduleBadge = '',
    this.releaseEstimate = '',
    this.isAccepted = false,
  })  : biayaUtama = biayaUtama ?? totalBiaya,
        biayaFinal = biayaFinal ?? totalBiaya;

  factory OrderModel.empty() {
    return OrderModel(
      orderId: 0,
      id: '-',
      status: '',
      customerName: '-',
      serviceTitle: '-',
      address: '-',
      time: '-',
      price: 'Rp 0',
    );
  }

  String get normalizedStatus => status.trim().toLowerCase();

  bool get isActiveRunning =>
      normalizedStatus == 'diterima' ||
      normalizedStatus == 'dikonfirmasi' ||
      normalizedStatus == 'assigned' ||
      normalizedStatus == 'menuju_lokasi' ||
      normalizedStatus == 'otw' ||
      normalizedStatus == 'dalam_perjalanan' ||
      normalizedStatus == 'dikerjakan' ||
      normalizedStatus == 'sedang_dikerjakan' ||
      normalizedStatus == 'proses' ||
      normalizedStatus == 'in_progress';

  bool get isEnRoute =>
      normalizedStatus == 'menuju_lokasi' ||
      normalizedStatus == 'otw' ||
      normalizedStatus == 'dalam_perjalanan';

  bool get isWorking =>
      normalizedStatus == 'dikerjakan' ||
      normalizedStatus == 'sedang_dikerjakan' ||
      normalizedStatus == 'proses' ||
      normalizedStatus == 'in_progress';

  bool get isCompleted =>
      normalizedStatus == 'selesai' || normalizedStatus == 'completed';

  bool get isUnpaidCompleted => isCompleted && !isPaid;

  bool get isFinishedForHistory => (isCompleted && isPaid) || isCancelled;

  bool get belongsInActiveTab => isActiveRunning || isUnpaidCompleted;

  bool get isCancelled =>
      normalizedStatus == 'dibatalkan' ||
      normalizedStatus == 'batal' ||
      normalizedStatus == 'cancelled' ||
      normalizedStatus == 'ditolak';

  bool get isSettlement =>
      statusPembayaran.trim().toLowerCase() == 'settlement';

  bool get isPaid {
    final String s = statusPembayaran.trim().toLowerCase();
    return s == 'settlement' ||
        s == 'lunas' ||
        s == 'paid' ||
        s == 'berhasil' ||
        s == 'sudah_bayar' ||
        s == 'settled' ||
        s == 'terkonfirmasi';
  }

  String get paymentStatusLabel {
    if (isSettlement) return 'Lunas (settlement)';
    if (isPaid) return 'Lunas';
    return 'Belum Lunas';
  }

  bool get isCashPayment {
    final String m = paymentMethod.trim().toLowerCase();
    return m.isEmpty ||
        m == '-' ||
        m.contains('tunai') ||
        m.contains('cash') ||
        m.contains('cod');
  }

  bool get isScheduledOrder =>
      isScheduled ||
      normalizedStatus == 'dijadwalkan' ||
      normalizedStatus == 'terjadwal' ||
      normalizedStatus == 'scheduled' ||
      scheduleBadge.isNotEmpty ||
      releaseEstimate.isNotEmpty;

  String get incomingStatusBadgeText {
    if (scheduleBadge.isNotEmpty) return scheduleBadge;
    if (isScheduledOrder) return 'Terjadwal';
    if (normalizedStatus.isNotEmpty &&
        normalizedStatus != 'menunggu_teknisi' &&
        normalizedStatus != 'pending') {
      return statusLabel;
    }
    return 'Pesanan Baru Masuk';
  }

  String get statusLabel {
    switch (normalizedStatus) {
      case 'menunggu_teknisi':
      case 'pending':
        return 'Menunggu Teknisi';
      case 'dijadwalkan':
      case 'terjadwal':
      case 'scheduled':
        return 'Terjadwal';
      case 'diterima':
      case 'dikonfirmasi':
      case 'assigned':
        return 'Diterima';
      case 'menuju_lokasi':
      case 'otw':
      case 'dalam_perjalanan':
        return 'Menuju Lokasi';
      case 'dikerjakan':
      case 'sedang_dikerjakan':
      case 'proses':
      case 'in_progress':
        return 'Sedang Dikerjakan';
      case 'selesai':
      case 'completed':
        return 'Selesai';
      case 'dibatalkan':
      case 'batal':
      case 'cancelled':
        return 'Dibatalkan';
      default:
        if (status.trim().isEmpty) return '-';
        return status
            .replaceAll('_', ' ')
            .split(' ')
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
    }
  }

  /// Status berikutnya untuk alur bertahap pesanan aktif:
  /// diterima -> menuju_lokasi -> dikerjakan -> selesai
  String? get nextStatusValue {
    switch (normalizedStatus) {
      case 'diterima':
      case 'dikonfirmasi':
      case 'assigned':
      case 'dijadwalkan':
        return 'menuju_lokasi';
      case 'menuju_lokasi':
      case 'otw':
      case 'dalam_perjalanan':
        return 'dikerjakan';
      case 'dikerjakan':
      case 'sedang_dikerjakan':
      case 'proses':
      case 'in_progress':
        return 'selesai';
      default:
        return null;
    }
  }

  String? get nextActionLabel {
    switch (nextStatusValue) {
      case 'menuju_lokasi':
        return 'Menuju Lokasi';
      case 'dikerjakan':
        return 'Mulai Pengerjaan';
      case 'selesai':
        return 'Selesaikan Pekerjaan';
      default:
        return null;
    }
  }

  static dynamic _firstNonEmpty(List<dynamic> candidates) {
    for (final candidate in candidates) {
      if (candidate == null) continue;
      if (candidate.toString().trim().isNotEmpty) {
        return candidate;
      }
    }
    return null;
  }

  static double _parseDouble(dynamic value, {double fallback = 0.0}) {
    if (value == null) return fallback;
    return double.tryParse(value.toString().trim().replaceAll(',', '.')) ??
        fallback;
  }

  static int _parseInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? fallback;
  }

  static bool _parseBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value == null) return false;
    final String normalized = value.toString().trim().toLowerCase();
    return normalized == 'true' ||
        normalized == '1' ||
        normalized == 'ya' ||
        normalized == 'yes';
  }

  static String formatRupiah(num amount) {
    final int rounded = amount.round();
    final bool negative = rounded < 0;
    final String digits = rounded.abs().toString();
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final int posFromEnd = digits.length - i;
      buffer.write(digits[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('.');
      }
    }
    return '${negative ? '-Rp ' : 'Rp '}${buffer.toString()}';
  }

  static String formatTodayIndonesian([DateTime? date]) {
    final DateTime now = date ?? DateTime.now();
    const List<String> days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final String dayName = days[(now.weekday - 1).clamp(0, 6)];
    final String monthName = months[(now.month - 1).clamp(0, 11)];
    return '$dayName, ${now.day} $monthName';
  }

  static String formatDateTimeDisplay(dynamic raw) {
    if (raw == null) return '-';
    final String str = raw.toString().trim();
    if (str.isEmpty) return '-';
    final DateTime? parsed = DateTime.tryParse(str);
    if (parsed == null) return str;

    final DateTime local = parsed.isUtc ? parsed.toLocal() : parsed;
    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final String hh = local.hour.toString().padLeft(2, '0');
    final String mm = local.minute.toString().padLeft(2, '0');
    return '${local.day} ${months[local.month - 1]} ${local.year}, $hh:$mm WIB';
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final int parsedOrderId = _parseInt(json['id'] ?? json['order_id']);
    final String rawCode = (json['kode_order'] ??
            json['nomor_order'] ??
            json['order_code'] ??
            '')
        .toString()
        .trim();
    final String displayId = rawCode.isNotEmpty
        ? (rawCode.startsWith('#') ? rawCode : '#$rawCode')
        : (parsedOrderId > 0 ? '#ORD-$parsedOrderId' : '-');

    final Map<String, dynamic>? pelangganMap =
        json['pelanggan'] is Map<String, dynamic>
            ? json['pelanggan'] as Map<String, dynamic>
            : (json['customer'] is Map<String, dynamic>
                ? json['customer'] as Map<String, dynamic>
                : (json['user'] is Map<String, dynamic>
                    ? json['user'] as Map<String, dynamic>
                    : null));

    final Map<String, dynamic>? layananMap =
        json['layanan'] is Map<String, dynamic>
            ? json['layanan'] as Map<String, dynamic>
            : (json['service'] is Map<String, dynamic>
                ? json['service'] as Map<String, dynamic>
                : null);

    final Map<String, dynamic>? ulasanMap =
        json['ulasan'] is Map<String, dynamic>
            ? json['ulasan'] as Map<String, dynamic>
            : (json['ulasan'] is Map
                ? Map<String, dynamic>.from(json['ulasan'] as Map)
                : (json['review'] is Map<String, dynamic>
                    ? json['review'] as Map<String, dynamic>
                    : (json['rating_ulasan'] is Map
                        ? Map<String, dynamic>.from(
                            json['rating_ulasan'] as Map,
                          )
                        : null)));

    final String customerName = (pelangganMap?['nama'] ??
            pelangganMap?['name'] ??
            json['nama_pelanggan'] ??
            json['customer_name'] ??
            'Pelanggan')
        .toString()
        .trim();

    final String customerPhone = (pelangganMap?['no_telepon'] ??
            pelangganMap?['phone'] ??
            json['no_telepon_pelanggan'] ??
            json['customer_phone'] ??
            '')
        .toString()
        .trim();

    final int unitCount = _parseInt(
      json['jumlah_unit'] ?? json['qty'] ?? json['unit_count'],
      fallback: 1,
    );

    final String baseService = (layananMap?['nama_layanan'] ??
            layananMap?['nama'] ??
            json['nama_layanan'] ??
            json['jenis_layanan'] ??
            json['layanan_nama'] ??
            json['service_title'] ??
            'Layanan Servis AC')
        .toString()
        .trim();

    final String serviceTitle = unitCount > 1 &&
            !baseService.toLowerCase().contains('unit')
        ? '$baseService ($unitCount Unit)'
        : baseService;

    final String address = (_firstNonEmpty([
              json['alamat_detail'],
              json['alamat'],
              json['alamat_servis'],
              json['alamat_lengkap'],
              json['address'],
              json['lokasi'],
            ]) ??
            '-')
        .toString()
        .trim();

    final dynamic rawCost = _firstNonEmpty([
          json['estimasi_biaya'],
          json['biaya_final'],
          json['biaya_utama'],
          json['harga_layanan'],
          json['harga'],
          json['total_biaya'],
          json['total_harga'],
          json['biaya_total'],
          json['biaya_dasar'],
          layananMap?['harga_layanan'],
          layananMap?['harga'],
          layananMap?['harga_dasar'],
        ]) ??
        0;
    final double totalBiaya =
        double.tryParse(rawCost.toString().trim()) ?? 0.0;

    final List<TemuanModel> parsedTemuan = <TemuanModel>[];
    final dynamic rawTemuanList = json['temuan'] ??
        json['temuan_tambahan'] ??
        json['temuans'] ??
        json['additional_findings'];
    if (rawTemuanList is List) {
      for (final t in rawTemuanList) {
        if (t is Map<String, dynamic>) {
          parsedTemuan.add(TemuanModel.fromJson(t));
        } else if (t is Map) {
          parsedTemuan.add(
            TemuanModel.fromJson(Map<String, dynamic>.from(t)),
          );
        }
      }
    }

    final double approvedTemuanSum = parsedTemuan
        .where((t) => t.isApproved)
        .fold<double>(0.0, (sum, t) => sum + t.estimasiBiaya);

    final dynamic rawBiayaUtama = _firstNonEmpty([
      json['biaya_utama'],
      json['harga_layanan'],
      json['biaya_dasar'],
      json['estimasi_biaya'],
      json['harga'],
      layananMap?['harga_layanan'],
      layananMap?['harga'],
      layananMap?['harga_dasar'],
    ]);
    final double biayaUtama = rawBiayaUtama != null
        ? (double.tryParse(rawBiayaUtama.toString().trim()) ?? totalBiaya)
        : totalBiaya;

    final dynamic rawBiayaTambahan = _firstNonEmpty([
      json['biaya_tambahan_total'],
      json['total_biaya_tambahan'],
      json['biaya_tambahan'],
    ]);
    final double biayaTambahanTotal = rawBiayaTambahan != null
        ? (double.tryParse(rawBiayaTambahan.toString().trim()) ??
            approvedTemuanSum)
        : approvedTemuanSum;

    final dynamic rawBiayaFinal = _firstNonEmpty([
      json['biaya_final'],
      json['total_biaya'],
      json['total_harga'],
      json['biaya_total'],
    ]);
    double biayaFinal = rawBiayaFinal != null
        ? (double.tryParse(rawBiayaFinal.toString().trim()) ?? 0.0)
        : 0.0;
    if (biayaFinal <= 0) {
      biayaFinal = biayaUtama + biayaTambahanTotal;
    }
    if (biayaFinal <= 0) {
      biayaFinal = totalBiaya;
    }

    final double displayCost =
        biayaFinal > 0 ? biayaFinal : (totalBiaya > 0 ? totalBiaya : biayaUtama);

    final String status =
        (json['status'] ?? json['status_order'] ?? 'menunggu_teknisi')
            .toString()
            .trim();

    final dynamic rawTime = json['jadwal'] ??
        json['jadwal_servis'] ??
        json['waktu_servis'] ??
        json['tanggal_servis'] ??
        json['scheduled_at'] ??
        json['created_at'];

    final String notes = (json['catatan'] ??
            json['keluhan'] ??
            json['deskripsi_keluhan'] ??
            json['notes'] ??
            '')
        .toString()
        .trim();

    final String landmark =
        (json['patokan'] ?? json['landmark'] ?? '').toString().trim();

    final Map<String, dynamic>? pembayaranMap =
        json['pembayaran'] is Map<String, dynamic>
            ? json['pembayaran'] as Map<String, dynamic>
            : (json['payment'] is Map<String, dynamic>
                ? json['payment'] as Map<String, dynamic>
                : null);

    final String paymentMethod = (_firstNonEmpty([
              json['metode_pembayaran'],
              json['payment_method'],
              json['metode_bayar'],
              pembayaranMap?['metode'],
              pembayaranMap?['metode_pembayaran'],
            ]) ??
            'tunai')
        .toString()
        .trim();

    final String statusPembayaran = (_firstNonEmpty([
              json['status_pembayaran'],
              json['payment_status'],
              json['status_bayar'],
              pembayaranMap?['status_pembayaran'],
              pembayaranMap?['status'],
              (json['is_paid'] == true || json['lunas'] == true)
                  ? 'lunas'
                  : null,
            ]) ??
            'belum_bayar')
        .toString()
        .trim();

    final String transactionId = (_firstNonEmpty([
              json['transaction_id'],
              pembayaranMap?['transaction_id'],
              json['kode_transaksi'],
              pembayaranMap?['kode_transaksi'],
            ]) ??
            '')
        .toString()
        .trim();

    final String merkAc =
        (_firstNonEmpty([
                  json['merek'],
                  json['merk_ac'],
                  json['merek_ac'],
                  json['merk'],
                ]) ??
                '')
            .toString()
            .trim();
    final String tipeAc =
        (_firstNonEmpty([json['tipe_ac'], json['jenis_ac'], json['tipe']]) ??
                '')
            .toString()
            .trim();
    final String kapasitasPk =
        (_firstNonEmpty([json['kapasitas_pk'], json['pk'], json['ukuran_pk']]) ??
                '')
            .toString()
            .trim();

    final String acType = [
      merkAc,
      tipeAc,
      kapasitasPk,
    ].where((s) => s.isNotEmpty).join(' • ');

    final Map<String, dynamic>? ratingMap =
        json['rating'] is Map<String, dynamic>
            ? json['rating'] as Map<String, dynamic>
            : (json['rating'] is Map
                ? Map<String, dynamic>.from(json['rating'] as Map)
                : null);

    final dynamic rawRating = ulasanMap?['rating'] ??
        ulasanMap?['skor'] ??
        ratingMap?['skor'] ??
        ratingMap?['rating'] ??
        json['skor'] ??
        (json['rating'] is num || json['rating'] is String
            ? json['rating']
            : null) ??
        json['nilai_rating'];
    final double? parsedRating =
        rawRating != null ? _parseDouble(rawRating, fallback: 0.0) : null;
    final double? rating =
        (parsedRating != null && parsedRating > 0) ? parsedRating : null;

    final String reviewText = (_firstNonEmpty([
              ulasanMap?['komentar'],
              ulasanMap?['ulasan'],
              ulasanMap?['review'],
              ratingMap?['ulasan'],
              ratingMap?['komentar'],
              ratingMap?['review'],
              json['ulasan'] is String ? json['ulasan'] : null,
              json['komentar'],
              json['review'],
              json['catatan_ulasan'],
            ]) ??
            '')
        .toString()
        .trim();

    final dynamic rawLat = _firstNonEmpty([
      json['lokasi_lat'],
      json['latitude'],
      json['lat'],
    ]);
    final dynamic rawLng = _firstNonEmpty([
      json['lokasi_lng'],
      json['longitude'],
      json['lng'],
    ]);

    final List<ACUnitItem> units = <ACUnitItem>[
      ACUnitItem(
        title: acType.isNotEmpty ? acType : baseService,
        location: '$unitCount Unit',
        freonType: (json['jenis_freon'] ?? '-').toString(),
        serviceDescription: baseService,
      ),
    ];

    final dynamic rawJarakKm =
        json['jarak_km'] ?? json['distance_km'] ?? json['jarak'] ?? json['distance'];
    double? validJarakKm;
    if (rawJarakKm != null) {
      if (rawJarakKm is num) {
        final double d = rawJarakKm.toDouble();
        if (!d.isNaN && d >= 0) validJarakKm = d;
      } else {
        final String cleaned = rawJarakKm
            .toString()
            .toLowerCase()
            .replaceAll('km', '')
            .replaceAll(',', '.')
            .trim();
        final double? parsed = double.tryParse(cleaned);
        if (parsed != null && !parsed.isNaN && parsed >= 0) {
          validJarakKm = parsed;
        }
      }
    }

    final dynamic rawEtaMenit = json['estimasi_eta_menit'] ??
        json['eta_minutes'] ??
        json['estimasi_waktu_tiba_menit'] ??
        json['eta_menit'] ??
        json['estimasi_menit'];
    int parsedEtaMenit =
        rawEtaMenit != null ? _parseInt(rawEtaMenit, fallback: 0) : 0;

    final String rawEtaText = (_firstNonEmpty([
              json['estimasi_waktu_tiba'],
              json['estimasi_eta'],
              json['eta'],
            ]) ??
            '')
        .toString()
        .trim();

    if (parsedEtaMenit <= 0 && rawEtaText.isNotEmpty) {
      final RegExpMatch? match = RegExp(r'(\d+)').firstMatch(rawEtaText);
      if (match != null) {
        final int? extracted = int.tryParse(match.group(1) ?? '');
        if (extracted != null && extracted > 0 && !rawEtaText.contains('jam')) {
          parsedEtaMenit = extracted;
        }
      }
    }
    final int? validEtaMenit = parsedEtaMenit > 0 ? parsedEtaMenit : null;

    final String resolvedDistanceStr = (_firstNonEmpty([
              json['jarak'],
              json['distance'],
              validJarakKm != null
                  ? '${validJarakKm.toStringAsFixed(1)} km'
                  : null,
            ]) ??
            '')
        .toString()
        .trim();

    final String scheduleBadge = (_firstNonEmpty([
              json['badge_jadwal'],
              json['schedule_badge'],
              json['label_jadwal'],
              json['status_jadwal'],
            ]) ??
            '')
        .toString()
        .trim();

    final dynamic rawReleaseEstimate = _firstNonEmpty([
      json['estimasi_waktu_rilis'],
      json['estimasi_rilis'],
      json['waktu_rilis'],
      json['release_estimate'],
      json['release_at'],
      json['released_at'],
      json['rilis_pada'],
    ]);
    final String formattedRelease = rawReleaseEstimate != null
        ? formatDateTimeDisplay(rawReleaseEstimate)
        : '';
    final String releaseEstimate =
        formattedRelease == '-' ? '' : formattedRelease;

    final String orderType = (_firstNonEmpty([
              json['jenis_order'],
              json['tipe_order'],
              json['order_type'],
            ]) ??
            '')
        .toString()
        .trim()
        .toLowerCase();

    final String statusLower = status.toLowerCase();
    final bool isScheduled = _parseBool(
          json['is_scheduled'] ?? json['terjadwal'] ?? json['is_terjadwal'],
        ) ||
        orderType == 'terjadwal' ||
        orderType == 'scheduled' ||
        orderType == 'dijadwalkan' ||
        statusLower == 'dijadwalkan' ||
        statusLower == 'terjadwal' ||
        statusLower == 'scheduled' ||
        scheduleBadge.isNotEmpty ||
        releaseEstimate.isNotEmpty;

    return OrderModel(
      orderId: parsedOrderId,
      id: displayId,
      status: status,
      customerName: customerName.isNotEmpty ? customerName : 'Pelanggan',
      customerPhone: customerPhone,
      serviceTitle: serviceTitle,
      address: address.isNotEmpty ? address : '-',
      distance: resolvedDistanceStr,
      jarakKm: validJarakKm,
      etaMenit: validEtaMenit,
      etaText: rawEtaText,
      time: formatDateTimeDisplay(rawTime),
      price: formatRupiah(displayCost),
      totalBiaya: displayCost,
      biayaUtama: biayaUtama,
      biayaTambahanTotal: biayaTambahanTotal,
      biayaFinal: biayaFinal,
      notes: notes,
      landmark: landmark,
      paymentMethod: paymentMethod.isNotEmpty ? paymentMethod : 'tunai',
      statusPembayaran: statusPembayaran,
      transactionId: transactionId,
      unitCount: unitCount,
      acType: acType,
      merkAc: merkAc,
      tipeAc: tipeAc,
      kapasitasPk: kapasitasPk,
      rating: rating,
      review: reviewText,
      latitude: rawLat != null ? _parseDouble(rawLat) : null,
      longitude: rawLng != null ? _parseDouble(rawLng) : null,
      units: units,
      temuanList: parsedTemuan,
      isScheduled: isScheduled,
      scheduleBadge: scheduleBadge,
      releaseEstimate: releaseEstimate,
      isAccepted: statusLower != 'menunggu_teknisi' &&
          statusLower != 'dijadwalkan' &&
          statusLower != 'terjadwal',
    );
  }

  /// Menghitung jarak rute asli (km) antara koordinat teknisi (`techLat`, `techLng`)
  /// dan koordinat lokasi pelanggan (`lokasi_lat`, `lokasi_lng` / `latitude`, `longitude`)
  /// menggunakan rumus Haversine tanpa batas maksimum palsu 45.0 km dan tanpa koordinat dummy.
  double? calculateRouteDistanceKm({double? techLat, double? techLng}) {
    // Prioritaskan jarak dari respons API jika tersedia.
    if (jarakKm != null && !jarakKm!.isNaN && jarakKm! >= 0) {
      if (jarakKm! < 0.05) return 0.1;
      return double.parse(jarakKm!.toStringAsFixed(1));
    }

    if (distance.isNotEmpty) {
      final cleaned =
          distance.toLowerCase().replaceAll('km', '').replaceAll(',', '.').trim();
      final parsed = double.tryParse(cleaned);
      if (parsed != null && parsed >= 0) {
        if (parsed < 0.05) return 0.1;
        return double.parse(parsed.toStringAsFixed(1));
      }
    }

    final double? destLat = latitude;
    final double? destLng = longitude;
    final double? originLat = techLat ?? OrderState().technician.latitude;
    final double? originLng = techLng ?? OrderState().technician.longitude;

    final bool hasValidDest = destLat != null &&
        destLng != null &&
        !destLat.isNaN &&
        !destLng.isNaN &&
        !(destLat.abs() <= 0.0001 && destLng.abs() <= 0.0001);
    final bool hasValidOrigin = originLat != null &&
        originLng != null &&
        !originLat.isNaN &&
        !originLng.isNaN &&
        !(originLat.abs() <= 0.0001 && originLng.abs() <= 0.0001);

    if (hasValidOrigin && hasValidDest) {
      const double earthRadiusKm = 6371.0;
      final double dLat = _degToRad(destLat - originLat);
      final double dLng = _degToRad(destLng - originLng);
      final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
          math.cos(_degToRad(originLat)) *
              math.cos(_degToRad(destLat)) *
              math.sin(dLng / 2) *
              math.sin(dLng / 2);
      final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
      final double straightKm = earthRadiusKm * c;
      if (straightKm < 0.05) {
        return 0.1;
      }
      return double.parse(straightKm.toStringAsFixed(1));
    }

    return null;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  String formattedDistanceKm({double? techLat, double? techLng}) {
    final double? km = calculateRouteDistanceKm(
      techLat: techLat,
      techLng: techLng,
    );
    if (km == null) return 'Menunggu GPS';
    return '${km.toStringAsFixed(1)} km';
  }

  int? estimateEtaMinutes({double? techLat, double? techLng}) {
    // Prioritaskan estimasi waktu tiba (menit) dari respons API jika tersedia.
    if (etaMenit != null && etaMenit! > 0) {
      return etaMenit;
    }

    final double? km = calculateRouteDistanceKm(
      techLat: techLat,
      techLng: techLng,
    );
    if (km == null) {
      return null;
    }
    // Kecepatan rata-rata kendaraan teknisi dalam kota ~25 km/jam (+2 menit persiapan)
    final int mins = ((km / 25.0) * 60.0).ceil() + 2;
    return mins < 2 ? 2 : mins;
  }

  String formattedEta({double? techLat, double? techLng}) {
    final int? mins = estimateEtaMinutes(techLat: techLat, techLng: techLng);
    if (mins == null) {
      return etaText.isNotEmpty ? etaText : 'Menghitung...';
    }
    if (mins >= 60) {
      final int hours = mins ~/ 60;
      final int remMins = mins % 60;
      return remMins > 0 ? '±${hours}j ${remMins}m' : '±$hours jam';
    }
    return '±$mins mnt';
  }

  String formattedCompactRouteBadge({double? techLat, double? techLng}) {
    final double? km = calculateRouteDistanceKm(
      techLat: techLat,
      techLng: techLng,
    );
    final int? mins = estimateEtaMinutes(
      techLat: techLat,
      techLng: techLng,
    );
    if (km == null) {
      return 'Cek Rute';
    }
    if (mins == null) {
      if (etaText.isNotEmpty) {
        return '${km.toStringAsFixed(1)} km ($etaText)';
      }
      return '${km.toStringAsFixed(1)} km';
    }
    final String etaCompact = mins >= 60
        ? '${mins ~/ 60}j${mins % 60 > 0 ? ' ${mins % 60}m' : ''}'
        : '$mins mnt';
    return '${km.toStringAsFixed(1)} km (±$etaCompact)';
  }

  OrderModel copyWith({
    String? status,
    double? rating,
    String? review,
    String? paymentMethod,
    String? statusPembayaran,
    String? transactionId,
  }) {
    return OrderModel(
      orderId: orderId,
      id: id,
      status: status ?? this.status,
      customerName: customerName,
      customerPhone: customerPhone,
      serviceTitle: serviceTitle,
      address: address,
      distance: distance,
      jarakKm: jarakKm,
      etaMenit: etaMenit,
      etaText: etaText,
      time: time,
      price: price,
      totalBiaya: totalBiaya,
      biayaUtama: biayaUtama,
      biayaTambahanTotal: biayaTambahanTotal,
      biayaFinal: biayaFinal,
      notes: notes,
      landmark: landmark,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      statusPembayaran: statusPembayaran ?? this.statusPembayaran,
      transactionId: transactionId ?? this.transactionId,
      unitCount: unitCount,
      acType: acType,
      merkAc: merkAc,
      tipeAc: tipeAc,
      kapasitasPk: kapasitasPk,
      rating: rating ?? this.rating,
      review: review ?? this.review,
      latitude: latitude,
      longitude: longitude,
      units: units,
      temuanList: temuanList,
      isAccepted: isAccepted,
    );
  }
}

class OrderState extends ChangeNotifier {
  static final OrderState _instance = OrderState._internal();
  factory OrderState() => _instance;
  OrderState._internal();

  final TechnicianAccount technician = TechnicianAccount();

  bool isOnline = false;
  int jumlahPesananMasuk = 0;
  int jumlahProses = 0;
  int jumlahSelesai = 0;

  List<OrderModel> pesananTersedia = <OrderModel>[];
  List<OrderModel> pesananAktif = <OrderModel>[];
  List<OrderModel> riwayatPesanan = <OrderModel>[];
  final Set<int> locallyRejectedOrderIds = <int>{};
  final Set<String> locallyRejectedOrderCodes = <String>{};

  OrderModel? selectedOrder;
  String? lastRejectReason;

  // Kredensial sementara untuk pengecekan status verifikasi di VerificationWaitingScreen
  int pendingVerificationId = 0;
  String pendingVerificationName = '';
  String pendingVerificationPhone = '';
  String pendingVerificationPin = '';
  String pendingVerificationToken = '';
  String pendingVerificationStatus = 'menunggu';
  String pendingVerificationNote = '';
  String pendingVerificationDomisili = '';
  String pendingVerificationKompetensi = '';

  void setPendingVerificationSession({
    int id = 0,
    String name = 'Teknisi',
    required String phone,
    required String pin,
    String token = '',
    String statusVerifikasi = 'menunggu',
    String catatanVerifikasi = '',
    String domisiliKota = '',
    String kompetensi = '',
  }) {
    pendingVerificationId = id;
    pendingVerificationName = name.trim().isNotEmpty ? name.trim() : 'Teknisi';
    pendingVerificationPhone = phone.trim();
    pendingVerificationPin = pin.trim();
    pendingVerificationToken = token.trim();
    pendingVerificationStatus = statusVerifikasi.trim().isNotEmpty
        ? statusVerifikasi.trim().toLowerCase()
        : 'menunggu';
    pendingVerificationNote = catatanVerifikasi.trim();
    if (domisiliKota.trim().isNotEmpty) {
      pendingVerificationDomisili = domisiliKota.trim();
    }
    if (kompetensi.trim().isNotEmpty) {
      pendingVerificationKompetensi = kompetensi.trim();
    }

    technician.id = id;
    technician.name = pendingVerificationName;
    technician.phone = pendingVerificationPhone;
    if (pendingVerificationDomisili.isNotEmpty) {
      technician.domisiliKota = pendingVerificationDomisili;
    }
    if (pendingVerificationKompetensi.isNotEmpty) {
      technician.kompetensi = pendingVerificationKompetensi;
    }
    technician.statusVerifikasi = pendingVerificationStatus;
    technician.catatanVerifikasi = pendingVerificationNote;
    technician.isApproved = pendingVerificationStatus == 'disetujui';
    notifyListeners();
  }

  void clearPendingVerificationSession() {
    pendingVerificationId = 0;
    pendingVerificationName = '';
    pendingVerificationPhone = '';
    pendingVerificationPin = '';
    pendingVerificationToken = '';
    pendingVerificationStatus = 'menunggu';
    pendingVerificationNote = '';
    pendingVerificationDomisili = '';
    pendingVerificationKompetensi = '';
    notifyListeners();
  }

  bool get hasIncomingOrder => pesananTersedia.isNotEmpty;
  bool get hasActiveOrder => pesananAktif.any((o) => o.belongsInActiveTab);
  bool get hasUnpaidOrder => pesananAktif.any((o) => o.isUnpaidCompleted);
  bool get isDeactivated => technician.isDeactivated;
  int get completedCount => jumlahSelesai;
  int get inProgressCount => jumlahProses;
  int get totalOrdersToday => jumlahPesananMasuk;

  OrderModel get incomingOrder {
    if (selectedOrder != null) return selectedOrder!;
    if (pesananAktif.isNotEmpty) return pesananAktif.first;
    if (pesananTersedia.isNotEmpty) return pesananTersedia.first;
    return OrderModel.empty();
  }

  void toggleOnline(bool value) {
    if (technician.isDeactivated) {
      isOnline = false;
      notifyListeners();
      return;
    }
    isOnline = value;
    technician.isOnline = value;
    notifyListeners();
  }

  void updateTechnicianSession({
    required int id,
    required String name,
    required String phone,
    required String statusKetersediaan,
    String? statusVerifikasi,
    String? domisiliKota,
    String? kompetensi,
    double? ratingRata,
    double? latitude,
    double? longitude,
  }) {
    technician.id = id;
    if (name.trim().isNotEmpty) {
      technician.name = name.trim();
    }
    if (phone.trim().isNotEmpty) {
      technician.phone = phone.trim();
    }
    if (statusVerifikasi != null && statusVerifikasi.trim().isNotEmpty) {
      technician.statusVerifikasi = statusVerifikasi.trim().toLowerCase();
      technician.isApproved = technician.statusVerifikasi == 'disetujui';
    }
    if (domisiliKota != null) {
      technician.domisiliKota = domisiliKota.trim();
    }
    if (kompetensi != null) {
      technician.kompetensi = kompetensi.trim();
    }
    if (ratingRata != null) {
      technician.rating = ratingRata;
    }
    if (latitude != null && latitude.abs() > 0.0001) {
      technician.latitude = latitude;
    }
    if (longitude != null && longitude.abs() > 0.0001) {
      technician.longitude = longitude;
    }
    technician.statusKetersediaan = statusKetersediaan.trim().isNotEmpty
        ? statusKetersediaan.trim()
        : 'offline';
    isOnline = technician.isOnline;
    notifyListeners();
  }

  void updateTechnicianCoordinates({
    required double latitude,
    required double longitude,
  }) {
    if (latitude.isNaN ||
        longitude.isNaN ||
        latitude.abs() <= 0.0001 ||
        longitude.abs() <= 0.0001) {
      return;
    }
    final bool changed = technician.latitude != latitude ||
        technician.longitude != longitude;
    technician.latitude = latitude;
    technician.longitude = longitude;
    if (changed) {
      notifyListeners();
    }
  }

  void applyDashboardData(Map<String, dynamic> data) {
    final dynamic rawId = data['id'];
    if (rawId != null) {
      final int parsedId =
          rawId is int ? rawId : int.tryParse(rawId.toString()) ?? 0;
      if (parsedId > 0) technician.id = parsedId;
    }

    final String nama = (data['nama'] ?? '').toString().trim();
    if (nama.isNotEmpty) technician.name = nama;

    final String phone = (data['no_telepon'] ?? '').toString().trim();
    if (phone.isNotEmpty) technician.phone = phone;

    if (data.containsKey('domisili_kota')) {
      technician.domisiliKota = (data['domisili_kota'] ?? '').toString().trim();
    }

    if (data.containsKey('kompetensi')) {
      technician.kompetensi = (data['kompetensi'] ?? '').toString().trim();
    }

    if (data.containsKey('rating_rata')) {
      final dynamic rawRating = data['rating_rata'];
      technician.rating = rawRating is num
          ? rawRating.toDouble()
          : double.tryParse(rawRating?.toString() ?? '') ?? 0.0;
    }

    if (data.containsKey('jumlah_ulasan')) {
      final dynamic rawReviews = data['jumlah_ulasan'];
      technician.reviewsCount = rawReviews is int
          ? rawReviews
          : int.tryParse(rawReviews?.toString() ?? '') ?? 0;
    }

    final String status =
        (data['status_ketersediaan'] ?? technician.statusKetersediaan)
            .toString()
            .trim();
    if (status.isNotEmpty) {
      technician.statusKetersediaan = status;
      isOnline = technician.isOnline;
    }

    if (data.containsKey('status_verifikasi')) {
      final String verif =
          (data['status_verifikasi'] ?? '').toString().trim().toLowerCase();
      if (verif.isNotEmpty) {
        technician.statusVerifikasi = verif;
        technician.isApproved = verif == 'disetujui';
      }
    }

    final dynamic rawTechLat = OrderModel._firstNonEmpty([
      data['lat_terakhir'],
      data['lokasi_lat'],
      data['latitude'],
      data['lat'],
    ]);
    final dynamic rawTechLng = OrderModel._firstNonEmpty([
      data['lng_terakhir'],
      data['lokasi_lng'],
      data['longitude'],
      data['lng'],
    ]);
    if (rawTechLat != null) {
      technician.latitude = OrderModel._parseDouble(rawTechLat);
    }
    if (rawTechLng != null) {
      technician.longitude = OrderModel._parseDouble(rawTechLng);
    }

    final List<OrderModel> parsedTersedia = (isOnline && technician.isApproved)
        ? _parseOrderList(
            data['pesanan_tersedia'],
          ).where((o) => !isOrderRejectedLocally(o)).toList()
        : <OrderModel>[];
    final List<OrderModel> parsedAktif = _parseOrderList(
      data['pesanan_aktif'],
    );
    final List<OrderModel> parsedRiwayat = _parseOrderList(
      data['riwayat_pesanan'],
    );

    final List<OrderModel> activeRunning = <OrderModel>[];
    final List<OrderModel> mergedHistory = <OrderModel>[];

    bool containsOrder(List<OrderModel> list, OrderModel target) {
      return list.any(
        (item) =>
            (target.orderId > 0 && item.orderId == target.orderId) ||
            (target.orderId == 0 && item.id == target.id),
      );
    }

    for (final order in parsedAktif) {
      if (order.belongsInActiveTab) {
        if (!containsOrder(activeRunning, order)) {
          activeRunning.add(order);
        }
      } else if (order.isFinishedForHistory) {
        if (!containsOrder(mergedHistory, order)) {
          mergedHistory.add(order);
        }
      }
    }

    for (final order in parsedRiwayat) {
      if (order.isUnpaidCompleted || order.isActiveRunning) {
        if (!containsOrder(activeRunning, order)) {
          activeRunning.add(order);
        }
      } else if (order.isFinishedForHistory) {
        if (!containsOrder(mergedHistory, order)) {
          mergedHistory.add(order);
        }
      }
    }

    pesananTersedia = parsedTersedia;
    pesananAktif = activeRunning;
    riwayatPesanan = mergedHistory;

    jumlahPesananMasuk = parsedTersedia.length;
    jumlahProses = activeRunning.length;
    jumlahSelesai =
        mergedHistory.where((o) => o.isCompleted && o.isPaid).length;

    notifyListeners();
  }

  /// Memperbarui daftar pesanan masuk (`pesananTersedia`) secara langsung
  /// dari respons endpoint `GET /api/orders/available`.
  void applyAvailableOrders(List<dynamic> rawOrders) {
    final List<OrderModel> parsedTersedia = (isOnline && technician.isApproved)
        ? _parseOrderList(
            rawOrders,
          ).where((o) => !isOrderRejectedLocally(o)).toList()
        : <OrderModel>[];
    pesananTersedia = parsedTersedia;
    jumlahPesananMasuk = parsedTersedia.length;
    notifyListeners();
  }

  void applyHistoryAndRatingData({
    List<dynamic>? ordersRaw,
    Map<String, dynamic>? ratingData,
  }) {
    final Map<int, Map<String, dynamic>> reviewByOrderId =
        <int, Map<String, dynamic>>{};

    if (ratingData != null) {
      if (ratingData.containsKey('rating_rata')) {
        technician.rating = OrderModel._parseDouble(ratingData['rating_rata']);
      }
      if (ratingData.containsKey('jumlah_ulasan')) {
        technician.reviewsCount =
            OrderModel._parseInt(ratingData['jumlah_ulasan']);
      }

      final dynamic rawReviews = ratingData['reviews'];
      if (rawReviews is List) {
        for (final r in rawReviews) {
          if (r is Map) {
            final map = Map<String, dynamic>.from(r);
            final int oid =
                OrderModel._parseInt(map['order_id'] ?? map['id_order']);
            if (oid > 0) {
              reviewByOrderId[oid] = map;
            }
          }
        }
      }
    }

    if (ordersRaw != null) {
      final List<OrderModel> parsedOrders = _parseOrderList(ordersRaw);
      final List<OrderModel> filteredHistory = parsedOrders
          .where((o) => o.isFinishedForHistory)
          .map((o) {
        final Map<String, dynamic>? rev = reviewByOrderId[o.orderId];
        if (rev == null) return o;
        final double rScore = OrderModel._parseDouble(
          rev['rating'] ?? rev['skor'] ?? rev['nilai'],
        );
        final String rText = (OrderModel._firstNonEmpty([
                  rev['komentar'],
                  rev['ulasan'],
                  rev['review'],
                ]) ??
                '')
            .toString()
            .trim();
        return o.copyWith(
          rating: (o.rating != null && o.rating! > 0)
              ? o.rating
              : (rScore > 0 ? rScore : null),
          review: o.review.isNotEmpty ? o.review : rText,
        );
      }).toList();

      final List<OrderModel> unpaidOrRunning =
          parsedOrders.where((o) => o.belongsInActiveTab).toList();
      if (unpaidOrRunning.isNotEmpty) {
        final List<OrderModel> updatedActive =
            List<OrderModel>.from(pesananAktif);
        for (final activeOrder in unpaidOrRunning) {
          final int idx = updatedActive.indexWhere(
            (existing) =>
                (activeOrder.orderId > 0 &&
                    existing.orderId == activeOrder.orderId) ||
                (activeOrder.orderId == 0 && existing.id == activeOrder.id),
          );
          if (idx >= 0) {
            updatedActive[idx] = activeOrder;
          } else {
            updatedActive.add(activeOrder);
          }
        }
        updatedActive.removeWhere((o) => o.isFinishedForHistory);
        pesananAktif = updatedActive;
        jumlahProses = updatedActive.length;
      }

      riwayatPesanan = filteredHistory;
      jumlahSelesai =
          filteredHistory.where((o) => o.isCompleted && o.isPaid).length;
    } else if (reviewByOrderId.isNotEmpty) {
      riwayatPesanan = riwayatPesanan.map((o) {
        final Map<String, dynamic>? rev = reviewByOrderId[o.orderId];
        if (rev == null) return o;
        final double rScore = OrderModel._parseDouble(
          rev['rating'] ?? rev['skor'] ?? rev['nilai'],
        );
        final String rText = (OrderModel._firstNonEmpty([
                  rev['komentar'],
                  rev['ulasan'],
                  rev['review'],
                ]) ??
                '')
            .toString()
            .trim();
        return o.copyWith(
          rating: (o.rating != null && o.rating! > 0)
              ? o.rating
              : (rScore > 0 ? rScore : null),
          review: o.review.isNotEmpty ? o.review : rText,
        );
      }).toList();
    }

    notifyListeners();
  }

  List<OrderModel> _parseOrderList(dynamic rawList) {
    if (rawList is! List) return <OrderModel>[];
    final List<OrderModel> result = <OrderModel>[];
    for (final item in rawList) {
      if (item is Map<String, dynamic>) {
        result.add(OrderModel.fromJson(item));
      } else if (item is Map) {
        result.add(OrderModel.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return result;
  }

  void clearTechnicianSession() {
    technician.id = 0;
    technician.name = 'Teknisi';
    technician.phone = '';
    technician.domisiliKota = '';
    technician.kompetensi = '';
    technician.rating = 0.0;
    technician.reviewsCount = 0;
    technician.statusKetersediaan = 'offline';
    technician.latitude = null;
    technician.longitude = null;
    isOnline = false;
    jumlahPesananMasuk = 0;
    jumlahProses = 0;
    jumlahSelesai = 0;
    pesananTersedia = <OrderModel>[];
    pesananAktif = <OrderModel>[];
    riwayatPesanan = <OrderModel>[];
    locallyRejectedOrderIds.clear();
    locallyRejectedOrderCodes.clear();
    pendingVerificationId = 0;
    pendingVerificationName = '';
    pendingVerificationPhone = '';
    pendingVerificationPin = '';
    pendingVerificationToken = '';
    pendingVerificationStatus = 'menunggu';
    pendingVerificationNote = '';
    pendingVerificationDomisili = '';
    pendingVerificationKompetensi = '';
    selectedOrder = null;
    lastRejectReason = null;
    notifyListeners();
  }

  bool isOrderRejectedLocally(OrderModel order) {
    if (order.orderId > 0 && locallyRejectedOrderIds.contains(order.orderId)) {
      return true;
    }
    if (order.id.isNotEmpty && locallyRejectedOrderCodes.contains(order.id)) {
      return true;
    }
    return false;
  }

  /// Menyembunyikan pesanan masuk secara lokal untuk teknisi ini
  /// tanpa menghapus data pesanan di database.
  void rejectOrderLocally(OrderModel order, {String reason = ''}) {
    if (order.orderId > 0) {
      locallyRejectedOrderIds.add(order.orderId);
    }
    if (order.id.isNotEmpty) {
      locallyRejectedOrderCodes.add(order.id);
    }
    pesananTersedia.removeWhere(
      (o) =>
          (order.orderId > 0 && o.orderId == order.orderId) ||
          (order.id.isNotEmpty && o.id == order.id),
    );
    jumlahPesananMasuk = pesananTersedia.length;
    if (reason.isNotEmpty) {
      lastRejectReason = reason;
    }
    notifyListeners();
  }

  // Kompatibilitas layar detail sekunder
  void acceptOrder([OrderModel? target]) {
    if (target != null) {
      pesananTersedia.removeWhere(
        (o) =>
            (target.orderId > 0 && o.orderId == target.orderId) ||
            (target.id.isNotEmpty && o.id == target.id),
      );
      final accepted = target.copyWith(status: 'menuju_lokasi');
      accepted.isAccepted = true;
      pesananAktif.removeWhere(
        (o) =>
            (accepted.orderId > 0 && o.orderId == accepted.orderId) ||
            (accepted.id.isNotEmpty && o.id == accepted.id),
      );
      pesananAktif.insert(0, accepted);
      selectedOrder = accepted;
      jumlahPesananMasuk = pesananTersedia.length;
      jumlahProses = pesananAktif.length;
      notifyListeners();
      return;
    }
    if (pesananTersedia.isNotEmpty) {
      final order = pesananTersedia.removeAt(0);
      order.isAccepted = true;
      pesananAktif.insert(0, order);
      selectedOrder = order;
      jumlahPesananMasuk = pesananTersedia.length;
      jumlahProses = pesananAktif.length;
      notifyListeners();
    }
  }

  void rejectOrder({String reason = ''}) {
    if (selectedOrder != null) {
      rejectOrderLocally(selectedOrder!, reason: reason);
      return;
    }
    if (pesananTersedia.isNotEmpty) {
      rejectOrderLocally(pesananTersedia.first, reason: reason);
      return;
    }
    lastRejectReason = reason;
    notifyListeners();
  }

  void completeOrder() {
    if (pesananAktif.isNotEmpty) {
      pesananAktif.removeAt(0);
      jumlahProses = pesananAktif.length;
      jumlahSelesai++;
      notifyListeners();
    }
  }
}
