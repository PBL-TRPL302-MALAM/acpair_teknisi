import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_colors.dart';
import '../models/order_data.dart';
import '../models/technician_state.dart';
import '../services/api_service.dart';
import '../widgets/dashed_container.dart';
import 'verification_waiting_screen.dart';

class RegisterStep3Screen extends StatefulWidget {
  const RegisterStep3Screen({super.key});

  @override
  State<RegisterStep3Screen> createState() => _RegisterStep3ScreenState();
}

class _RegisterStep3ScreenState extends State<RegisterStep3Screen> {
  final TechnicianState _state = TechnicianState();
  final ImagePicker _picker = ImagePicker();
  bool _isSubmitting = false;

  void _showValidationError(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.error_outline,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _submitRegistration() async {
    if (_isSubmitting) return;

    if (!_state.data.isEmailOtpVerified) {
      _showValidationError(
        'Verifikasi OTP email belum selesai. Silakan kembali ke langkah sebelumnya.',
      );
      return;
    }

    final String selfiePath = (_state.data.selfieFilePath ?? '').trim();
    if (selfiePath.isEmpty || !File(selfiePath).existsSync()) {
      _showValidationError(
        'Foto kamera depan wajib diambil terlebih dahulu sebelum mengirim pendaftaran.',
      );
      return;
    }

    final String ktpPath = (_state.data.ktpFilePath ?? '').trim();
    if (ktpPath.isEmpty || !File(ktpPath).existsSync()) {
      _showValidationError(
        'Foto e-KTP wajib diunggah terlebih dahulu sebelum mengirim pendaftaran.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final String submittedName = _state.data.fullName.trim();
      final String submittedPhone =
          ApiService.normalizePhone(_state.data.phone);
      final String submittedEmail = _state.data.email.trim().toLowerCase();
      final String submittedOtpToken = _state.data.otpVerifiedToken.trim();
      final String submittedPin = _state.data.pin.trim();
      final String submittedDomisili = _state.data.domisiliKota.trim();
      final String submittedKompetensi = _state.data.buildKompetensiSummary();
      final int? submittedId = _state.data.teknisiId;

      final result = await ApiService.registerTeknisi(
        nama: submittedName,
        noTelepon: submittedPhone,
        email: submittedEmail,
        otpVerifiedToken: submittedOtpToken,
        pin: submittedPin,
        domisiliKota: submittedDomisili,
        kompetensi: submittedKompetensi,
        teknisiId: submittedId,
        latitude: _state.data.latitude,
        longitude: _state.data.longitude,
        fotoKameraDepanPath: selfiePath,
        dokumenVerifikasiPath: ktpPath,
        dokumenPendukungPath: _state.data.certificateFilePath,
      );

      if (!mounted) return;

      if (result.success) {
        final Map<String, dynamic> respData =
            result.data ?? <String, dynamic>{};
        final Map<String, dynamic>? tekData =
            respData['teknisi'] is Map<String, dynamic>
                ? respData['teknisi'] as Map<String, dynamic>
                : null;
        final int resolvedId = int.tryParse(
              '${tekData?['id'] ?? respData['id'] ?? submittedId ?? 0}',
            ) ??
            (submittedId ?? 0);

        OrderState().setPendingVerificationSession(
          id: resolvedId,
          name: submittedName,
          phone: submittedPhone,
          pin: submittedPin,
          statusVerifikasi: 'menunggu',
          catatanVerifikasi: '',
          domisiliKota: submittedDomisili,
          kompetensi: submittedKompetensi,
        );

        _state.reset();
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(result.message),
                ),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => VerificationWaitingScreen(
              teknisiId: resolvedId,
              nama: submittedName,
              noTelepon: submittedPhone,
              pin: submittedPin,
              domisiliKota: submittedDomisili,
              kompetensi: submittedKompetensi,
              initialStatus: 'menunggu',
            ),
          ),
          (route) => false,
        );
      } else {
        _showValidationError(result.message);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasSelfie = (_state.data.selfieFilePath ?? '').trim().isNotEmpty;
    final bool hasKtp = (_state.data.ktpFilePath ?? '').trim().isNotEmpty;
    final bool isFormReady =
        _state.data.isEmailOtpVerified && hasSelfie && hasKtp;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F7FB),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: Color(0xFF0F172A),
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _state.data.isResubmission
                    ? 'Perbaikan & Pengajuan Ulang'
                    : 'Pendaftaran Mitra Baru',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Langkah 3 dari 3: Dokumen & Identitas',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(3),
            child: Container(
              color: AppColors.primary,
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
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  children: [
                    _buildVerifiedEmailBanner(),
                    const SizedBox(height: 16),
                    _buildDocumentsSection(),
                    const SizedBox(height: 100),
                  ],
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
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0066B2).withValues(
                          alpha: isFormReady ? 0.30 : 0.16,
                        ),
                        blurRadius: isFormReady ? 18 : 10,
                        offset: Offset(0, isFormReady ? 6 : 4),
                      ),
                    ],
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isSubmitting
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              _submitRegistration();
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isFormReady
                            ? const Color(0xFF005CA3)
                            : const Color(0xFF0066B2),
                        disabledBackgroundColor:
                            const Color(0xFF0066B2).withValues(alpha: 0.7),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Kirim Pendaftaran & Verifikasi',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.1,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 19,
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerifiedEmailBanner() {
    final bool verified = _state.data.isEmailOtpVerified;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: verified ? const Color(0xFFBBF7D0) : const Color(0xFFFDE68A),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: verified
                  ? const Color(0xFFDCFCE7)
                  : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              verified
                  ? Icons.verified_rounded
                  : Icons.warning_amber_rounded,
              color: verified
                  ? const Color(0xFF16A34A)
                  : const Color(0xFFD97706),
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  verified
                      ? 'Email Terverifikasi OTP'
                      : 'Verifikasi OTP Email Diperlukan',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _state.data.email.trim().isNotEmpty
                      ? _state.data.email.trim()
                      : '-',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentsSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'LANGKAH AKHIR',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Dokumen & Identitas Teknisi',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Lampirkan foto wajah kamera depan, e-KTP asli, dan sertifikat keahlian (opsional).',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 18),
          _buildSelfieDocumentCard(),
          const SizedBox(height: 14),
          _buildKtpDocumentCard(),
          const SizedBox(height: 14),
          _buildCertificateDocumentCard(),
        ],
      ),
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _captureFrontCameraSelfie() async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked == null || !mounted) return;

      final int fileBytes = await File(picked.path).length();
      final String formattedSize = _formatFileSize(fileBytes);
      final String fileName = picked.name.isNotEmpty
          ? picked.name
          : picked.path.split(Platform.pathSeparator).last;

      setState(() {
        _state.updateSelfieFile(
          path: picked.path,
          name: fileName,
          size: formattedSize,
        );
      });
    } catch (_) {
      if (!mounted) return;
      _showValidationError(
        'Gagal membuka kamera depan. Pastikan izin kamera tersedia.',
      );
    }
  }

  Widget _buildRequiredBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'Wajib',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: const Color(0xFFB91C1C),
        ),
      ),
    );
  }

  Widget _buildSelfieDocumentCard() {
    final String selfiePath = (_state.data.selfieFilePath ?? '').trim();
    final bool hasSelfieFile = selfiePath.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Foto Wajah (Kamera Depan)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _buildRequiredBadge(),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Ambil foto wajah secara langsung menggunakan kamera depan di tempat terang.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w400,
              color: AppColors.textSecondary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: _captureFrontCameraSelfie,
            borderRadius: BorderRadius.circular(12),
            child: DashedContainer(
              color: hasSelfieFile
                  ? const Color(0xFF86EFAC)
                  : const Color(0xFFCBD5E1),
              strokeWidth: 1.2,
              dash: 5.0,
              gap: 4.0,
              borderRadius: 12,
              backgroundColor: Colors.white,
              padding: const EdgeInsets.all(12),
              child: hasSelfieFile
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(selfiePath),
                            width: double.infinity,
                            height: 180,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: double.infinity,
                              height: 140,
                              color: const Color(0xFFE0F2FE),
                              child: const Icon(
                                Icons.camera_front_rounded,
                                color: AppColors.primary,
                                size: 40,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.success,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _state.data.selfieFileName.isNotEmpty
                                        ? _state.data.selfieFileName
                                        : 'Foto kamera depan tersimpan',
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  if (_state.data.selfieFileSize.isNotEmpty)
                                    Text(
                                      _state.data.selfieFileSize,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Hapus foto',
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                              onPressed: () {
                                setState(() {
                                  _state.clearSelfieFile();
                                });
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _captureFrontCameraSelfie,
                            icon: const Icon(
                              Icons.refresh_rounded,
                              size: 17,
                            ),
                            label: Text(
                              'Ambil Ulang Foto Kamera Depan',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(
                                color: AppColors.primary,
                                width: 1.2,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.camera_front_rounded,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ambil Foto Kamera Depan',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Langsung dari kamera depan (wajib)',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDocumentImage({
    required ImageSource source,
    required bool isKtp,
  }) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked == null || !mounted) return;

      final int fileBytes = await File(picked.path).length();
      final String formattedSize = _formatFileSize(fileBytes);
      final String fileName = picked.name.isNotEmpty
          ? picked.name
          : picked.path.split(Platform.pathSeparator).last;

      setState(() {
        if (isKtp) {
          _state.updateKtpFile(
            path: picked.path,
            name: fileName,
            size: formattedSize,
          );
        } else {
          _state.updateCertificateFile(
            path: picked.path,
            name: fileName,
            size: formattedSize,
          );
        }
      });
    } catch (_) {
      if (!mounted) return;
      _showValidationError(
        'Gagal memilih foto dokumen. Pastikan izin tersedia.',
      );
    }
  }

  void _showImageSourcePicker({required bool isKtp}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isKtp
                    ? 'Pilih Foto Dokumen (e-KTP)'
                    : 'Pilih Foto Sertifikat Keahlian',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE0F2FE),
                  child: Icon(
                    Icons.camera_alt_outlined,
                    color: AppColors.primary,
                  ),
                ),
                title: Text(
                  'Ambil Foto dari Kamera',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickDocumentImage(
                    source: ImageSource.camera,
                    isKtp: isKtp,
                  );
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE0F2FE),
                  child: Icon(
                    Icons.photo_library_outlined,
                    color: AppColors.primary,
                  ),
                ),
                title: Text(
                  'Pilih Foto dari Galeri',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickDocumentImage(
                    source: ImageSource.gallery,
                    isKtp: isKtp,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKtpDocumentCard() {
    final bool hasKtpFile = (_state.data.ktpFilePath ?? '').isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Foto Dokumen Verifikasi (e-KTP)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _buildRequiredBadge(),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Ketuk kotak di bawah untuk memilih foto e-KTP asli dari kamera atau galeri (wajib).',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w400,
              color: AppColors.textSecondary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => _showImageSourcePicker(isKtp: true),
            borderRadius: BorderRadius.circular(12),
            child: DashedContainer(
              color:
                  hasKtpFile ? const Color(0xFF86EFAC) : const Color(0xFFCBD5E1),
              strokeWidth: 1.2,
              dash: 5.0,
              gap: 4.0,
              borderRadius: 12,
              backgroundColor: Colors.white,
              padding: const EdgeInsets.all(12),
              child: hasKtpFile
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(_state.data.ktpFilePath!),
                            width: double.infinity,
                            height: 150,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: double.infinity,
                              height: 120,
                              color: const Color(0xFFE0F2FE),
                              child: const Icon(
                                Icons.badge_outlined,
                                color: AppColors.primary,
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.success,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _state.data.ktpFileName.isNotEmpty
                                        ? _state.data.ktpFileName
                                        : 'Foto KTP terpilih',
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    _state.data.ktpFileSize.isNotEmpty
                                        ? '${_state.data.ktpFileSize} • Ketuk untuk ganti foto'
                                        : 'Ketuk untuk ganti foto',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                              onPressed: () {
                                setState(() {
                                  _state.clearKtpFile();
                                });
                              },
                            ),
                          ],
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.add_a_photo_outlined,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pilih Foto KTP / Dokumen',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Kamera atau Galeri (wajib)',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCertificateDocumentCard() {
    final bool hasCertificateFile =
        (_state.data.certificateFilePath ?? '').isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Sertifikat Keahlian BNSP / HVAC',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.badgeGrayBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Opsional',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.badgeGrayText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => _showImageSourcePicker(isKtp: false),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: hasCertificateFile
                      ? const Color(0xFF86EFAC)
                      : AppColors.border,
                ),
              ),
              child: hasCertificateFile
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File(_state.data.certificateFilePath!),
                            width: double.infinity,
                            height: 150,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: double.infinity,
                              height: 120,
                              color: const Color(0xFFE0F2FE),
                              child: const Icon(
                                Icons.description_outlined,
                                color: AppColors.primary,
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.success,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _state.data.certificateFileName.isNotEmpty
                                        ? _state.data.certificateFileName
                                        : 'Foto Sertifikat terpilih',
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    _state.data.certificateFileSize.isNotEmpty
                                        ? '${_state.data.certificateFileSize} • Ketuk untuk ganti foto'
                                        : 'Ketuk untuk ganti foto',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                              onPressed: () {
                                setState(() {
                                  _state.clearCertificateFile();
                                });
                              },
                            ),
                          ],
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.add_photo_alternate_outlined,
                            color: AppColors.textSecondary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pilih Foto Sertifikat',
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Kamera atau Galeri (opsional)',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
