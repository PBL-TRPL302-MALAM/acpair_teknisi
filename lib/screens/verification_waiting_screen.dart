import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/order_data.dart';
import '../models/technician_state.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'login_screen.dart';
import 'register_step1_screen.dart';
import 'technician_home_screen.dart';

class VerificationWaitingScreen extends StatefulWidget {
  final int? teknisiId;
  final String? nama;
  final String? noTelepon;
  final String? pin;
  final String? token;
  final String? domisiliKota;
  final String? kompetensi;
  final String initialStatus;
  final String? initialNote;

  const VerificationWaitingScreen({
    super.key,
    this.teknisiId,
    this.nama,
    this.noTelepon,
    this.pin,
    this.token,
    this.domisiliKota,
    this.kompetensi,
    this.initialStatus = 'menunggu',
    this.initialNote,
  });

  @override
  State<VerificationWaitingScreen> createState() =>
      _VerificationWaitingScreenState();
}

class _VerificationWaitingScreenState extends State<VerificationWaitingScreen> {
  final OrderState _orderState = OrderState();
  bool _isChecking = false;
  late String _statusVerifikasi;
  late String _catatanVerifikasi;

  int get _resolvedId =>
      widget.teknisiId ?? _orderState.pendingVerificationId;

  String get _resolvedName {
    final String wName = (widget.nama ?? '').trim();
    if (wName.isNotEmpty) return wName;
    if (_orderState.pendingVerificationName.isNotEmpty) {
      return _orderState.pendingVerificationName;
    }
    return _orderState.technician.name;
  }

  String get _resolvedPhone {
    final String wPhone = (widget.noTelepon ?? '').trim();
    if (wPhone.isNotEmpty) return wPhone;
    if (_orderState.pendingVerificationPhone.isNotEmpty) {
      return _orderState.pendingVerificationPhone;
    }
    return _orderState.technician.phone;
  }

  String get _resolvedPin {
    final String wPin = (widget.pin ?? '').trim();
    if (wPin.isNotEmpty) return wPin;
    return _orderState.pendingVerificationPin;
  }

  String get _resolvedToken {
    final String wToken = (widget.token ?? '').trim();
    if (wToken.isNotEmpty) return wToken;
    return _orderState.pendingVerificationToken;
  }

  String get _resolvedDomisili {
    final String wDom = (widget.domisiliKota ?? '').trim();
    if (wDom.isNotEmpty) return wDom;
    if (_orderState.pendingVerificationDomisili.isNotEmpty) {
      return _orderState.pendingVerificationDomisili;
    }
    return _orderState.technician.domisiliKota;
  }

  String get _resolvedKompetensi {
    final String wKomp = (widget.kompetensi ?? '').trim();
    if (wKomp.isNotEmpty) return wKomp;
    if (_orderState.pendingVerificationKompetensi.isNotEmpty) {
      return _orderState.pendingVerificationKompetensi;
    }
    return _orderState.technician.kompetensi;
  }

  @override
  void initState() {
    super.initState();
    _statusVerifikasi = widget.initialStatus.trim().isNotEmpty
        ? widget.initialStatus.trim().toLowerCase()
        : (_orderState.pendingVerificationStatus.isNotEmpty
            ? _orderState.pendingVerificationStatus
            : 'menunggu');
    _catatanVerifikasi =
        (widget.initialNote ?? _orderState.pendingVerificationNote).trim();
  }

  void _showSnackBar(
    String message, {
    required Color backgroundColor,
    IconData? icon,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              icon ?? Icons.info_outline_rounded,
              color: Colors.white,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleCheckStatus() async {
    if (_isChecking) return;

    setState(() {
      _isChecking = true;
    });

    try {
      final result = await ApiService.checkTechnicianVerificationStatus(
        teknisiId: _resolvedId,
        noTelepon: _resolvedPhone,
        pin: _resolvedPin,
        token: _resolvedToken,
      );

      if (!mounted) return;

      final Map<String, dynamic> data = result.data ?? <String, dynamic>{};
      final String status =
          (data['status_verifikasi'] ?? '').toString().trim().toLowerCase();
      final String availStatus =
          (data['status_ketersediaan'] ?? '').toString().trim().toLowerCase();
      final bool isNonaktif =
          ApiService.isDeactivatedAvailability(availStatus, rawMessage: result.message);
      final String catatan =
          (data['catatan_verifikasi'] ?? '').toString().trim();

      if (isNonaktif && status != 'menunggu' && status != 'ditolak') {
        final String domisili =
            (data['domisili_kota'] ?? _resolvedDomisili).toString().trim();
        final String komp =
            (data['kompetensi'] ?? _resolvedKompetensi).toString().trim();

        setState(() {
          _statusVerifikasi = 'nonaktif';
          if (catatan.isNotEmpty) {
            _catatanVerifikasi = catatan;
          } else if (result.message.isNotEmpty) {
            _catatanVerifikasi = result.message;
          }
        });
        _orderState.setPendingVerificationSession(
          id: _resolvedId,
          name: _resolvedName,
          phone: _resolvedPhone,
          pin: _resolvedPin,
          token: _resolvedToken,
          statusVerifikasi: 'nonaktif',
          catatanVerifikasi: _catatanVerifikasi,
          domisiliKota: domisili,
          kompetensi: komp,
        );
        _showSnackBar(
          'Akun mitra teknisi Anda masih berstatus Nonaktif oleh Admin. Silakan hubungi Admin AcPair.',
          backgroundColor: const Color(0xFF475569),
          icon: Icons.block_rounded,
        );
        return;
      }

      if (status == 'disetujui') {
        final int id = (data['id'] is int)
            ? data['id'] as int
            : int.tryParse('${data['id'] ?? _resolvedId}') ?? _resolvedId;
        final String nama = (data['nama'] ?? _resolvedName).toString();
        final String phone = (data['no_telepon'] ?? _resolvedPhone).toString();
        final String token =
            (data['token'] ?? _resolvedToken).toString().trim();
        final String statusKetersediaan =
            (data['status_ketersediaan'] ?? 'offline').toString();
        final String domisiliKota =
            (data['domisili_kota'] ?? _resolvedDomisili).toString();
        final String kompetensi =
            (data['kompetensi'] ?? _resolvedKompetensi).toString();
        final dynamic rawRating = data['rating_rata'];
        final double ratingRata = rawRating is num
            ? rawRating.toDouble()
            : double.tryParse('${rawRating ?? 0}') ?? 0.0;

        await ApiService.saveApprovedSession(
          token: token,
          id: id,
          nama: nama,
          noTelepon: phone,
          statusKetersediaan: statusKetersediaan,
          domisiliKota: domisiliKota,
          kompetensi: kompetensi,
          ratingRata: ratingRata,
        );

        _orderState.clearPendingVerificationSession();
        _orderState.updateTechnicianSession(
          id: id,
          name: nama,
          phone: phone,
          statusKetersediaan: statusKetersediaan,
          domisiliKota: domisiliKota,
          kompetensi: kompetensi,
          ratingRata: ratingRata,
        );

        if (!mounted) return;
        _showSnackBar(
          'Verifikasi disetujui! Selamat datang di Beranda Teknisi, $nama.',
          backgroundColor: AppColors.success,
          icon: Icons.check_circle_outline_rounded,
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const TechnicianHomeScreen()),
        );
        return;
      }

      if (status == 'ditolak') {
        final String domisili =
            (data['domisili_kota'] ?? _resolvedDomisili).toString().trim();
        final String komp =
            (data['kompetensi'] ?? _resolvedKompetensi).toString().trim();

        setState(() {
          _statusVerifikasi = 'ditolak';
          if (catatan.isNotEmpty) {
            _catatanVerifikasi = catatan;
          } else if (result.message.isNotEmpty) {
            _catatanVerifikasi = result.message;
          }
        });
        _orderState.setPendingVerificationSession(
          id: _resolvedId,
          name: _resolvedName,
          phone: _resolvedPhone,
          pin: _resolvedPin,
          token: _resolvedToken,
          statusVerifikasi: 'ditolak',
          catatanVerifikasi: _catatanVerifikasi,
          domisiliKota: domisili,
          kompetensi: komp,
        );
        _showSnackBar(
          _catatanVerifikasi.isNotEmpty
              ? 'Verifikasi ditolak: $_catatanVerifikasi'
              : 'Verifikasi akun teknisi Anda ditolak oleh Admin. Silakan perbaiki data & dokumen Anda.',
          backgroundColor: AppColors.error,
          icon: Icons.cancel_outlined,
        );
        return;
      }

      if (status == 'menunggu' || result.success) {
        setState(() {
          _statusVerifikasi = 'menunggu';
          if (catatan.isNotEmpty) {
            _catatanVerifikasi = catatan;
          }
        });
        _showSnackBar(
          'Akun Anda masih dalam antrean verifikasi Admin. Silakan cek kembali beberapa saat lagi.',
          backgroundColor: const Color(0xFFD97706),
          icon: Icons.hourglass_top_rounded,
        );
        return;
      }

      _showSnackBar(
        result.message.isNotEmpty
            ? result.message
            : 'Status masih menunggu verifikasi Admin.',
        backgroundColor: const Color(0xFFD97706),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isChecking = false;
        });
      }
    }
  }

  void _handleEditAndResubmit() {
    TechnicianState().prefillForResubmission(
      teknisiId: _resolvedId > 0 ? _resolvedId : null,
      fullName: _resolvedName,
      phone: _resolvedPhone,
      pin: _resolvedPin,
      domisiliKota: _resolvedDomisili,
      kompetensi: _resolvedKompetensi,
      rejectionNote: _catatanVerifikasi,
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const RegisterStep1Screen(),
      ),
    );
  }

  Future<void> _handleBackToLogin() async {
    _orderState.clearPendingVerificationSession();
    await ApiService.clearSession();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isRejected = _statusVerifikasi == 'ditolak';
    final bool isDeactivated = _statusVerifikasi == 'nonaktif';
    final String displayPhone = _resolvedPhone.isNotEmpty ? _resolvedPhone : '-';
    final String rejectionReasonText = _catatanVerifikasi.isNotEmpty
        ? _catatanVerifikasi
        : 'Dokumen identitas (e-KTP) atau data pendaftaran belum memenuhi standar verifikasi Admin AcPair. Silakan periksa kembali kelengkapan data dan unggah foto dokumen yang jelas.';

    return Scaffold(
      backgroundColor: const Color(0xFFF3F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: const Color(0xFFE2E8F0),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(5),
              child: Image.asset(
                'assets/images/acpair_teknisi.png',
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.ac_unit_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isDeactivated
                    ? 'Status Akun Mitra'
                    : 'Status Verifikasi Mitra',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.3,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: isRejected
                    ? const Color(0xFFFEF2F2)
                    : (isDeactivated
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFFFEF3C7)),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isRejected
                      ? const Color(0xFFFECACA)
                      : (isDeactivated
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFFFDE68A)),
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isRejected
                        ? Icons.cancel_rounded
                        : (isDeactivated
                            ? Icons.block_rounded
                            : Icons.hourglass_top_rounded),
                    size: 13.5,
                    color: isRejected
                        ? AppColors.error
                        : (isDeactivated
                            ? const Color(0xFF475569)
                            : const Color(0xFFD97706)),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    isRejected
                        ? 'Ditolak'
                        : (isDeactivated ? 'Nonaktif' : 'Menunggu'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: isRejected
                          ? AppColors.error
                          : (isDeactivated
                              ? const Color(0xFF334155)
                              : const Color(0xFFB45309)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: Container(
            color: isRejected
                ? const Color(0xFFF87171)
                : (isDeactivated
                    ? const Color(0xFF64748B)
                    : const Color(0xFFF59E0B)),
            height: 3,
          ),
        ),
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFEAF2FA),
              Color(0xFFF3F7FB),
              Color(0xFFF6F9FC),
            ],
            stops: [0.0, 0.45, 1.0],
          ),
        ),
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _handleCheckStatus,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 185),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  children: [
                    // 1. Hero Status Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(
                          color: isRejected
                              ? const Color(0xFFFECACA)
                              : Colors.white,
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0F172A)
                                .withValues(alpha: 0.05),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                          BoxShadow(
                            color: (isRejected
                                    ? AppColors.error
                                    : AppColors.primary)
                                .withValues(alpha: 0.04),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          // Concentric Double-Ring Status Badge
                          Container(
                            width: 92,
                            height: 92,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isRejected
                                  ? const Color(0xFFFEF2F2)
                                  : (isDeactivated
                                      ? const Color(0xFFF1F5F9)
                                      : const Color(0xFFEAF3FF)),
                            ),
                            child: Center(
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  border: Border.all(
                                    color: isRejected
                                        ? const Color(0xFFFCA5A5)
                                        : (isDeactivated
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFFBAE6FD)),
                                    width: 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: (isRejected
                                              ? AppColors.error
                                              : (isDeactivated
                                                  ? const Color(0xFF475569)
                                                  : AppColors.primary))
                                          .withValues(alpha: 0.12),
                                      blurRadius: 14,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  isRejected
                                      ? Icons.gpp_bad_rounded
                                      : (isDeactivated
                                          ? Icons.block_rounded
                                          : Icons.verified_user_outlined),
                                  size: 36,
                                  color: isRejected
                                      ? AppColors.error
                                      : (isDeactivated
                                          ? const Color(0xFF475569)
                                          : const Color(0xFF0066B2)),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // 3-Node Visual Pipeline Indicator (Vector Icons Only)
                          if (!isDeactivated) ...[
                            _buildVisualStatusPipeline(isRejected: isRejected),
                            const SizedBox(height: 18),
                          ],

                          Text(
                            isRejected
                                ? 'Verifikasi Akun Ditolak'
                                : (isDeactivated
                                    ? 'Akun Mitra Dinonaktifkan'
                                    : 'Menunggu Verifikasi Admin'),
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              color: isRejected
                                  ? const Color(0xFF991B1B)
                                  : const Color(0xFF0F172A),
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isRejected
                                ? 'Pengajuan pendaftaran akun teknisi Anda memerlukan perbaikan data atau dokumen sebelum dapat disetujui Admin.'
                                : (isDeactivated
                                    ? 'Halo $_resolvedName, akun mitra teknisi Anda saat ini sedang dinonaktifkan oleh Admin AcPair sehingga belum dapat mengaktifkan status Online maupun menerima pesanan.'
                                    : 'Halo $_resolvedName, berkas KTP dan kompetensi Anda sedang ditinjau oleh tim Admin AcPair.'),
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF64748B),
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Identitas Akun Pill
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF3F9),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFFDCE6F2),
                                width: 1.1,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.phone_android_rounded,
                                    size: 16,
                                    color: Color(0xFF0066B2),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    '$_resolvedName • $displayPhone',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Kartu Alasan / Catatan Penolakan Admin (Selalu tampil saat ditolak)
                          if (isRejected) ...[
                            const SizedBox(height: 18),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFFCA5A5),
                                  width: 1.2,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.report_problem_rounded,
                                        size: 18,
                                        color: AppColors.error,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Alasan / Catatan Penolakan dari Admin',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: const Color(0xFF991B1B),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    rejectionReasonText,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF7F1D1D),
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 2. Panduan Tindak Lanjut (Disesuaikan antara Ditolak, Nonaktif, vs Menunggu)
                    if (isRejected)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0F172A)
                                  .withValues(alpha: 0.05),
                              blurRadius: 28,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.edit_document,
                                    size: 19,
                                    color: AppColors.error,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Langkah Perbaikan & Pengajuan Ulang',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF0F172A),
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _buildInfoRow(
                              icon: Icons.fact_check_outlined,
                              title: '1. Periksa Catatan Penolakan Admin',
                              subtitle:
                                  'Pastikan nama lengkap, alamat domisili sesuai KTP, dan pilihan keahlian sudah sesuai.',
                              isRejected: true,
                            ),
                            const SizedBox(height: 10),
                            _buildInfoRow(
                              icon: Icons.camera_alt_outlined,
                              title:
                                  '2. Unggah Ulang Foto KTP / Sertifikat Jelas',
                              subtitle:
                                  'Gunakan foto e-KTP asli yang terang, tidak buram, dan seluruh tulisan terbaca dengan jelas.',
                              isRejected: true,
                            ),
                            const SizedBox(height: 10),
                            _buildInfoRow(
                              icon: Icons.send_rounded,
                              title: '3. Kirim Pengajuan Ulang',
                              subtitle:
                                  'Tekan tombol "Perbaiki & Ajukan Ulang" di bawah. Setelah dikirim, status akan kembali menjadi Menunggu Verifikasi Admin.',
                              isRejected: true,
                            ),
                          ],
                        ),
                      )
                    else if (isDeactivated)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0F172A)
                                  .withValues(alpha: 0.05),
                              blurRadius: 28,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.power_off_rounded,
                                    size: 19,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Informasi Penonaktifan Akun Mitra',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF0F172A),
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _buildInfoRow(
                              icon: Icons.power_settings_new_rounded,
                              title: 'Status Online & Penerimaan Order Dikunci',
                              subtitle:
                                  'Selama status ketersediaan akun Anda "nonaktif", sakelar Online dan daftar pesanan masuk tidak dapat diakses.',
                            ),
                            const SizedBox(height: 10),
                            _buildInfoRow(
                              icon: Icons.support_agent_rounded,
                              title: 'Hubungi Admin / Dispatcher AcPair',
                              subtitle:
                                  'Silakan hubungi Admin Operasional AcPair untuk mengaktifkan kembali status kemitraan akun Anda.',
                            ),
                            const SizedBox(height: 10),
                            _buildInfoRow(
                              icon: Icons.sync_rounded,
                              title: 'Periksa Kembali dengan Tombol Cek Status',
                              subtitle:
                                  'Setelah Admin mengaktifkan kembali akun Anda, tekan tombol "Cek Status" di bawah untuk masuk ke Beranda.',
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0F172A)
                                  .withValues(alpha: 0.05),
                              blurRadius: 28,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.lock_clock_rounded,
                                    size: 19,
                                    color: Color(0xFFD97706),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Akses Akun Selama Menunggu Verifikasi',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF0F172A),
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _buildInfoRow(
                              icon: Icons.power_settings_new_rounded,
                              title: 'Sakelar Online Belum Aktif',
                              subtitle:
                                  'Anda belum dapat mengaktifkan status Online sebelum akun disetujui oleh Admin.',
                            ),
                            const SizedBox(height: 10),
                            _buildInfoRow(
                              icon: Icons.assignment_late_outlined,
                              title: 'Penerimaan Pesanan Dikunci Sementara',
                              subtitle:
                                  'Pesanan servis AC baru akan masuk ke Beranda Anda segera setelah status berubah menjadi Disetujui.',
                            ),
                            const SizedBox(height: 10),
                            _buildInfoRow(
                              icon: Icons.refresh_rounded,
                              title: 'Cek Status Secara Berkala',
                              subtitle:
                                  'Tekan tombol "Cek Status" di bawah untuk memeriksa apakah Admin sudah menyetujui akun Anda.',
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomSheet: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(
            top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isRejected) ...[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFF0066B2).withValues(alpha: 0.24),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton.icon(
                          onPressed: _isChecking
                              ? null
                              : () {
                                  HapticFeedback.lightImpact();
                                  _handleEditAndResubmit();
                                },
                          icon: const Icon(Icons.edit_note_rounded, size: 21),
                          label: Text(
                            'Perbaiki & Ajukan Ulang',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0066B2),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: OutlinedButton.icon(
                              onPressed: _isChecking
                                  ? null
                                  : () {
                                      HapticFeedback.selectionClick();
                                      _handleCheckStatus();
                                    },
                              icon: _isChecking
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.primary,
                                      ),
                                    )
                                  : const Icon(Icons.sync_rounded, size: 17),
                              label: Text(
                                _isChecking ? 'Memeriksa...' : 'Cek Status',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: const Color(0xFFF5F9FF),
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: Color(0xFFBFDBFE),
                                  width: 1.3,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: OutlinedButton.icon(
                              onPressed: _isChecking
                                  ? null
                                  : () {
                                      HapticFeedback.selectionClick();
                                      _handleBackToLogin();
                                    },
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 17,
                              ),
                              label: Text(
                                'Kembali ke Login',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: const Color(0xFFF8FAFC),
                                foregroundColor: const Color(0xFF0F172A),
                                side: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                  width: 1.3,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFF0066B2).withValues(alpha: 0.24),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton.icon(
                          onPressed: _isChecking
                              ? null
                              : () {
                                  HapticFeedback.lightImpact();
                                  _handleCheckStatus();
                                },
                          icon: _isChecking
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.sync_rounded, size: 19),
                          label: Text(
                            _isChecking ? 'Memeriksa Status...' : 'Cek Status',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0066B2),
                            disabledBackgroundColor: const Color(0xFF0066B2)
                                .withValues(alpha: 0.65),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _isChecking
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                _handleBackToLogin();
                              },
                        icon: const Icon(Icons.arrow_back_rounded, size: 17),
                        label: Text(
                          'Kembali ke Login',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFFF8FAFC),
                          foregroundColor: const Color(0xFF0F172A),
                          side: const BorderSide(
                            color: Color(0xFFE2E8F0),
                            width: 1.3,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVisualStatusPipeline({required bool isRejected}) {
    final Color activeColor =
        isRejected ? AppColors.error : const Color(0xFFD97706);
    final Color activeBg =
        isRejected ? const Color(0xFFFEF2F2) : const Color(0xFFFEF3C7);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Step 1: Data Submitted (Completed Green)
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: Color(0xFFDCFCE7),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check_rounded,
            size: 16,
            color: Color(0xFF10B981),
          ),
        ),
        Container(
          width: 34,
          height: 2.5,
          decoration: BoxDecoration(
            color: activeColor.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        // Step 2: Admin Verification (Current Active Node)
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: activeBg,
            shape: BoxShape.circle,
            border: Border.all(
              color: activeColor,
              width: 1.6,
            ),
          ),
          child: Icon(
            isRejected
                ? Icons.priority_high_rounded
                : Icons.hourglass_top_rounded,
            size: 16,
            color: activeColor,
          ),
        ),
        Container(
          width: 34,
          height: 2.5,
          decoration: BoxDecoration(
            color: const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        // Step 3: Home Activation (Pending Grey)
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: Color(0xFFF1F5F9),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.home_work_outlined,
            size: 15,
            color: Color(0xFF94A3B8),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String subtitle,
    bool isRejected = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE2E8F0),
          width: 1.1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isRejected
                  ? const Color(0xFFFEF2F2)
                  : const Color(0xFFE3F0FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              size: 18,
              color: isRejected
                  ? AppColors.error
                  : const Color(0xFF0066B2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
