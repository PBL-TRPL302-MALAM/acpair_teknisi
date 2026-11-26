import 'package:flutter/foundation.dart';

class TechnicianAccount {
  int id;
  String name;
  String phone;
  String domisiliKota;
  String kompetensi;
  double rating;
  int reviewsCount;
  String statusKetersediaan;
  bool isApproved;

  TechnicianAccount({
    this.id = 0,
    this.name = 'Teknisi',
    this.phone = '',
    this.domisiliKota = '',
    this.kompetensi = '',
    this.rating = 0.0,
    this.reviewsCount = 0,
    this.statusKetersediaan = 'offline',
    this.isApproved = true,
  });

  bool get isOnline => statusKetersediaan.toLowerCase() == 'online';

  set isOnline(bool value) {
    statusKetersediaan = value ? 'online' : 'offline';
  }

  String get formattedRating => rating.toStringAsFixed(1);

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
              json['status'],
              json['status_persetujuan'],
              json['status_temuan'],
            ]) ??
            'menunggu')
        .toString()
        .trim()
        .toLowerCase();

    final String fotoUrl = (OrderModel._firstNonEmpty([
              json['foto_bukti'],
              json['foto_url'],
              json['foto'],
            ]) ??
            '')
        .toString()
        .trim();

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
  final String judul;
  final String pesan;
  final String waktu;
  final int? orderId;
  final bool isRead;
  final String tipe;

  const NotificationModel({
    this.id = 0,
    required this.judul,
    required this.pesan,
    required this.waktu,
    this.orderId,
    this.isRead = false,
    this.tipe = '',
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    final int id = OrderModel._parseInt(json['id'] ?? json['notification_id']);
    final String judul = (OrderModel._firstNonEmpty([
              json['judul'],
              json['title'],
              json['subject'],
            ]) ??
            'Notifikasi')
        .toString()
        .trim();
    final String pesan = (OrderModel._firstNonEmpty([
              json['pesan'],
              json['message'],
              json['body'],
              json['deskripsi'],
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
      ]),
    );
    final int parsedOrderId =
        OrderModel._parseInt(json['order_id'] ?? json['id_order']);
    final bool isRead = json['is_read'] == true ||
        json['is_read'] == 1 ||
        json['dibaca'] == true ||
        json['dibaca'] == 1 ||
        json['read_at'] != null;
    final String tipe = (OrderModel._firstNonEmpty([
              json['tipe'],
              json['type'],
            ]) ??
            '')
        .toString()
        .trim()
        .toLowerCase();

    return NotificationModel(
      id: id,
      judul: judul,
      pesan: pesan,
      waktu: waktu,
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
  final double? rating;
  final String review;
  final double? latitude;
  final double? longitude;
  final List<ACUnitItem> units;
  final List<TemuanModel> temuanList;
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
    this.rating,
    this.review = '',
    this.latitude,
    this.longitude,
    this.units = const [],
    this.temuanList = const [],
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

  bool get isWorking =>
      normalizedStatus == 'dikerjakan' ||
      normalizedStatus == 'sedang_dikerjakan' ||
      normalizedStatus == 'proses' ||
      normalizedStatus == 'in_progress';

  bool get isCompleted =>
      normalizedStatus == 'selesai' || normalizedStatus == 'completed';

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

  String get statusLabel {
    switch (normalizedStatus) {
      case 'menunggu_teknisi':
      case 'pending':
        return 'Menunggu Teknisi';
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

    final dynamic rawTime = json['jadwal_servis'] ??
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

    final String acType = [
      (json['merk_ac'] ?? '').toString().trim(),
      (json['tipe_ac'] ?? '').toString().trim(),
      (json['kapasitas_pk'] ?? '').toString().trim(),
    ].where((s) => s.isNotEmpty).join(' • ');

    final dynamic rawRating = ulasanMap?['rating'] ??
        ulasanMap?['skor'] ??
        json['rating'] ??
        json['skor'] ??
        json['nilai_rating'];
    final double? parsedRating =
        rawRating != null ? _parseDouble(rawRating, fallback: 0.0) : null;
    final double? rating =
        (parsedRating != null && parsedRating > 0) ? parsedRating : null;

    final String reviewText = (_firstNonEmpty([
              ulasanMap?['komentar'],
              ulasanMap?['ulasan'],
              ulasanMap?['review'],
              json['ulasan'] is String ? json['ulasan'] : null,
              json['komentar'],
              json['review'],
              json['catatan_ulasan'],
            ]) ??
            '')
        .toString()
        .trim();

    final dynamic rawLat = json['latitude'] ?? json['lat'];
    final dynamic rawLng = json['longitude'] ?? json['lng'];

    final List<ACUnitItem> units = <ACUnitItem>[
      ACUnitItem(
        title: acType.isNotEmpty ? acType : baseService,
        location: '$unitCount Unit',
        freonType: (json['jenis_freon'] ?? '-').toString(),
        serviceDescription: baseService,
      ),
    ];

    return OrderModel(
      orderId: parsedOrderId,
      id: displayId,
      status: status,
      customerName: customerName.isNotEmpty ? customerName : 'Pelanggan',
      customerPhone: customerPhone,
      serviceTitle: serviceTitle,
      address: address.isNotEmpty ? address : '-',
      distance: (json['jarak'] ?? json['distance'] ?? '').toString().trim(),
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
      rating: rating,
      review: reviewText,
      latitude: rawLat != null ? _parseDouble(rawLat) : null,
      longitude: rawLng != null ? _parseDouble(rawLng) : null,
      units: units,
      temuanList: parsedTemuan,
      isAccepted: status.toLowerCase() != 'menunggu_teknisi',
    );
  }

  OrderModel copyWith({
    double? rating,
    String? review,
  }) {
    return OrderModel(
      orderId: orderId,
      id: id,
      status: status,
      customerName: customerName,
      customerPhone: customerPhone,
      serviceTitle: serviceTitle,
      address: address,
      distance: distance,
      time: time,
      price: price,
      totalBiaya: totalBiaya,
      biayaUtama: biayaUtama,
      biayaTambahanTotal: biayaTambahanTotal,
      biayaFinal: biayaFinal,
      notes: notes,
      landmark: landmark,
      paymentMethod: paymentMethod,
      statusPembayaran: statusPembayaran,
      transactionId: transactionId,
      unitCount: unitCount,
      acType: acType,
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

  OrderModel? selectedOrder;
  String? lastRejectReason;

  bool get hasIncomingOrder => pesananTersedia.isNotEmpty;
  bool get hasActiveOrder => pesananAktif.isNotEmpty;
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
    isOnline = value;
    technician.isOnline = value;
    notifyListeners();
  }

  void updateTechnicianSession({
    required int id,
    required String name,
    required String phone,
    required String statusKetersediaan,
    String? domisiliKota,
    String? kompetensi,
    double? ratingRata,
  }) {
    technician.id = id;
    if (name.trim().isNotEmpty) {
      technician.name = name.trim();
    }
    if (phone.trim().isNotEmpty) {
      technician.phone = phone.trim();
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
    technician.statusKetersediaan = statusKetersediaan.trim().isNotEmpty
        ? statusKetersediaan.trim()
        : 'offline';
    isOnline = technician.isOnline;
    notifyListeners();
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

    final List<OrderModel> parsedTersedia = _parseOrderList(
      data['pesanan_tersedia'],
    );
    final List<OrderModel> parsedAktif = _parseOrderList(
      data['pesanan_aktif'],
    );
    final List<OrderModel> parsedRiwayat = _parseOrderList(
      data['riwayat_pesanan'],
    );

    final List<OrderModel> activeRunning = <OrderModel>[];
    final List<OrderModel> mergedHistory = List<OrderModel>.from(parsedRiwayat);

    for (final order in parsedAktif) {
      if (order.isActiveRunning) {
        activeRunning.add(order);
      } else if (order.isCompleted || order.isCancelled) {
        final bool alreadyInHistory = mergedHistory.any(
          (h) =>
              (order.orderId > 0 && h.orderId == order.orderId) ||
              (order.orderId == 0 && h.id == order.id),
        );
        if (!alreadyInHistory) {
          mergedHistory.add(order);
        }
      }
    }

    pesananTersedia = parsedTersedia;
    pesananAktif = activeRunning;
    riwayatPesanan = mergedHistory;

    jumlahPesananMasuk = OrderModel._parseInt(
      data['jumlah_pesanan_masuk'],
      fallback: parsedTersedia.length,
    );
    jumlahProses = activeRunning.length;
    final int completedInHistory =
        mergedHistory.where((o) => o.isCompleted).length;
    final int apiSelesai = OrderModel._parseInt(
      data['jumlah_selesai'],
      fallback: completedInHistory,
    );
    jumlahSelesai =
        apiSelesai > completedInHistory ? apiSelesai : completedInHistory;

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
          .where((o) => o.isCompleted || o.isCancelled)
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

      riwayatPesanan = filteredHistory;
      jumlahSelesai = filteredHistory.where((o) => o.isCompleted).length;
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
    isOnline = false;
    jumlahPesananMasuk = 0;
    jumlahProses = 0;
    jumlahSelesai = 0;
    pesananTersedia = <OrderModel>[];
    pesananAktif = <OrderModel>[];
    riwayatPesanan = <OrderModel>[];
    selectedOrder = null;
    lastRejectReason = null;
    notifyListeners();
  }

  // Kompatibilitas layar detail sekunder
  void acceptOrder() {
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
    if (pesananTersedia.isNotEmpty) {
      pesananTersedia.removeAt(0);
      jumlahPesananMasuk = pesananTersedia.length;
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
