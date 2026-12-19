import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import '../models/technician_state.dart';
import '../services/api_service.dart';
import 'register_step3_screen.dart';

class RegisterStep2Screen extends StatefulWidget {
  final bool autoSendOnInit;

  const RegisterStep2Screen({
    super.key,
    this.autoSendOnInit = true,
  });

  @override
  State<RegisterStep2Screen> createState() => _RegisterStep2ScreenState();
}

class _RegisterStep2ScreenState extends State<RegisterStep2Screen>
    with WidgetsBindingObserver {
  final TechnicianState _state = TechnicianState();
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());

  int _countdownSeconds = 0;
  Timer? _timer;
  bool _isSendingOtp = false;
  bool _isVerifying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    for (final node in _focusNodes) {
      node.addListener(() {
        if (mounted) setState(() {});
      });
    }

    _restoreOtpDigits();
    _syncCooldownFromState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _state.restoreDraftFromPrefs();
      if (!mounted) return;
      _restoreOtpDigits();
      _syncCooldownFromState();
      if (widget.autoSendOnInit &&
          !_state.data.isEmailOtpVerified &&
          _state.data.email.trim().isNotEmpty &&
          _state.remainingCooldownSeconds() == 0 &&
          (_state.data.otpExpiresAt == null ||
              _state.data.otpExpiresAt!.isBefore(DateTime.now()))) {
        await _sendOtp(resend: false, silentIfReused: true);
      }
      if (mounted && !_state.data.isEmailOtpVerified) {
        _focusNodes[0].requestFocus();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncCooldownFromState();
    }
  }

  void _restoreOtpDigits() {
    final String savedOtp = _state.data.otp.trim();
    if (savedOtp.length == 6 && RegExp(r'^[0-9]{6}$').hasMatch(savedOtp)) {
      for (int i = 0; i < 6; i++) {
        if (_otpControllers[i].text.isEmpty) {
          _otpControllers[i].text = savedOtp[i];
        }
      }
    }
  }

  void _syncCooldownFromState() {
    final int remaining = _state.remainingCooldownSeconds();
    _timer?.cancel();
    setState(() {
      _countdownSeconds = remaining;
    });
    if (remaining > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        final int updated = _state.remainingCooldownSeconds();
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          _countdownSeconds = updated;
        });
        if (updated <= 0) {
          timer.cancel();
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String _formatCountdown(int seconds) {
    final int mins = seconds ~/ 60;
    final int secs = seconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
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

  Future<void> _sendOtp({
    required bool resend,
    bool silentIfReused = false,
  }) async {
    if (_isSendingOtp) return;
    final String email = _state.data.email.trim().toLowerCase();
    if (email.isEmpty) {
      _showSnackBar(
        'Alamat email tidak ditemukan. Silakan kembali ke Langkah 1.',
        backgroundColor: AppColors.error,
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    setState(() {
      _isSendingOtp = true;
    });

    try {
      final result = await ApiService.sendRegistrationOtp(
        email: email,
        resend: resend,
      );
      if (!mounted) return;

      final Map<String, dynamic> data = result.data ?? <String, dynamic>{};
      final String code = (data['code'] ?? '').toString().trim().toUpperCase();
      final int lockSec = int.tryParse('${data['lock_seconds'] ?? ''}') ?? 0;
      final int cooldownSec = lockSec > 0
          ? lockSec
          : (int.tryParse('${data['cooldown_seconds'] ?? ''}') ??
              (result.success ? 60 : 0));
      final int ttlSec =
          int.tryParse('${data['ttl_seconds'] ?? ''}') ?? 300;
      final int? attemptsRem = data['attempts_remaining'] != null
          ? int.tryParse('${data['attempts_remaining']}')
          : null;
      final bool isLocked = code == 'OTP_LOCKED' ||
          code == 'OTP_COOLDOWN_ACTIVE' ||
          code == 'OTP_MAX_ATTEMPTS' ||
          lockSec > 0;

      if (cooldownSec > 0 || ttlSec > 0 || attemptsRem != null) {
        _state.setOtpSentMetadata(
          email: email,
          cooldownSeconds: cooldownSec,
          ttlSeconds: ttlSec,
          isLocked: isLocked,
          attemptsRemaining: attemptsRem,
        );
        _syncCooldownFromState();
      }

      if (result.success) {
        final bool reused = data['reused'] == true;
        if (!silentIfReused || !reused) {
          _showSnackBar(
            result.message,
            backgroundColor: AppColors.success,
            icon: Icons.mark_email_read_outlined,
          );
        }
      } else {
        _showSnackBar(
          result.message,
          backgroundColor: AppColors.error,
          icon: Icons.error_outline_rounded,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSendingOtp = false;
        });
      }
    }
  }

  Future<void> _verifyAndContinue() async {
    if (_isVerifying) return;

    if (_state.data.isEmailOtpVerified) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const RegisterStep3Screen()),
      );
      return;
    }

    final String email = _state.data.email.trim().toLowerCase();
    if (email.isEmpty) {
      _showSnackBar(
        'Alamat email belum diisi. Silakan kembali ke Langkah 1.',
        backgroundColor: AppColors.error,
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    final String otp = _otpControllers.map((c) => c.text.trim()).join();
    if (otp.length != 6 || !RegExp(r'^[0-9]{6}$').hasMatch(otp)) {
      _showSnackBar(
        'Masukkan 6-digit kode OTP yang dikirim ke email Anda.',
        backgroundColor: AppColors.error,
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    _state.updateOtp(otp);
    await _state.saveDraftToPrefs();

    setState(() {
      _isVerifying = true;
    });

    try {
      final result = await ApiService.verifyRegistrationOtp(
        email: email,
        otp: otp,
      );
      if (!mounted) return;

      final Map<String, dynamic> data = result.data ?? <String, dynamic>{};
      if (result.success) {
        final String token =
            (data['otp_verified_token'] ?? '').toString().trim();
        if (token.isEmpty) {
          _showSnackBar(
            'Token verifikasi OTP tidak diterima dari server.',
            backgroundColor: AppColors.error,
            icon: Icons.error_outline_rounded,
          );
          return;
        }

        _state.setOtpVerified(email: email, token: token);
        _showSnackBar(
          result.message,
          backgroundColor: AppColors.success,
          icon: Icons.verified_rounded,
        );

        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RegisterStep3Screen()),
        );
      } else {
        final String code = (data['code'] ?? '').toString().trim().toUpperCase();
        final int lockSec = int.tryParse('${data['lock_seconds'] ?? ''}') ?? 0;
        final int cooldownSec = lockSec > 0
            ? lockSec
            : (int.tryParse('${data['cooldown_seconds'] ?? ''}') ?? 0);
        final int ttlSec =
            int.tryParse('${data['ttl_seconds'] ?? ''}') ?? 0;
        final int? attemptsRem = data['attempts_remaining'] != null
            ? int.tryParse('${data['attempts_remaining']}')
            : null;
        final bool isLocked = code == 'OTP_LOCKED' ||
            code == 'OTP_COOLDOWN_ACTIVE' ||
            code == 'OTP_MAX_ATTEMPTS' ||
            lockSec > 0;

        if (cooldownSec > 0 || ttlSec > 0 || attemptsRem != null) {
          _state.setOtpSentMetadata(
            email: email,
            cooldownSeconds: cooldownSec,
            ttlSeconds: ttlSec,
            isLocked: isLocked,
            attemptsRemaining: attemptsRem,
          );
          _syncCooldownFromState();
        }
        _showSnackBar(
          result.message,
          backgroundColor: AppColors.error,
          icon: isLocked ? Icons.lock_clock_rounded : Icons.error_outline_rounded,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isVerifying = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final int filledOtpCount =
        _otpControllers.where((c) => c.text.trim().isNotEmpty).length;
    final bool isOtpComplete = filledOtpCount == 6;
    final bool isVerified = _state.data.isEmailOtpVerified;
    final bool isReady = isOtpComplete || isVerified;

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
            onPressed: () {
              _state.saveDraftToPrefs();
              Navigator.pop(context);
            },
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
                      'Langkah 2 dari 3: Verifikasi OTP Email',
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
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Container(color: AppColors.primary, height: 3),
                ),
                Expanded(
                  flex: 1,
                  child: Container(color: const Color(0xFFE2E8F0), height: 3),
                ),
              ],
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
                    _buildEmailInfoBanner(),
                    const SizedBox(height: 16),
                    _buildOtpSection(
                      isOtpComplete: isOtpComplete,
                      isVerified: isVerified,
                    ),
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
                          alpha: isReady ? 0.30 : 0.16,
                        ),
                        blurRadius: isReady ? 18 : 10,
                        offset: Offset(0, isReady ? 6 : 4),
                      ),
                    ],
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isVerifying
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              _verifyAndContinue();
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isReady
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
                      child: _isVerifying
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
                                    isVerified
                                        ? 'Lanjut: Upload Dokumen'
                                        : 'Verifikasi OTP & Lanjut',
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

  Widget _buildEmailInfoBanner() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFE3F0FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.mark_email_unread_rounded,
              color: Color(0xFF0066B2),
              size: 23,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Verifikasi Email Sebelum Upload Dokumen',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Periksa kotak masuk atau folder spam email Anda. Draft pendaftaran dan waktu tunggu tetap tersimpan saat Anda membuka aplikasi email.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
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

  Widget _buildOtpSection({
    required bool isOtpComplete,
    required bool isVerified,
  }) {
    final String emailDisplay = _state.data.email.trim().isNotEmpty
        ? _state.data.email.trim()
        : '-';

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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LANGKAH 2',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Verifikasi OTP Email',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0F172A),
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
              if (isVerified || isOtpComplete)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: Color(0xFF10B981),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // Destination Email Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F9FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFBAE6FD), width: 1),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.email_outlined,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kode dikirim ke email:',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        emailDisplay,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                ),
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _state.saveDraftToPrefs();
                      Navigator.pop(context);
                    },
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFBAE6FD)),
                      ),
                      child: Text(
                        'Ubah Email',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (isVerified) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    size: 18,
                    color: Color(0xFF16A34A),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Email sudah terverifikasi. Anda dapat langsung melanjutkan ke upload dokumen.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF166534),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 20),

          Center(
            child: Text(
              'Masukkan 6-Digit Kode OTP Email',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1E293B),
              ),
            ),
          ),

          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              6,
              (index) => Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: index < 5 ? 7 : 0),
                  child: _buildOtpDigitBox(index, isOtpComplete: isOtpComplete),
                ),
              ),
            ),
          ),

          const SizedBox(height: 16),

          if (_state.data.isOtpLocked && _countdownSeconds > 0) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lock_clock_rounded,
                    size: 18,
                    color: Color(0xFFDC2626),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'OTP dikunci sementara karena terlalu banyak percobaan. Tunggu ${_formatCountdown(_countdownSeconds)}.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_state.data.otpAttemptsRemaining != null &&
              _state.data.otpAttemptsRemaining! < 5 &&
              !isVerified) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Center(
                child: Text(
                  'Sisa percobaan OTP: ${_state.data.otpAttemptsRemaining} kali',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFD97706),
                  ),
                ),
              ),
            ),
          ],

          Center(
            child: _countdownSeconds > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 15,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _state.data.isOtpLocked
                              ? 'Buka kunci dalam '
                              : 'Kirim ulang kode dalam ',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                        Text(
                          _formatCountdown(_countdownSeconds),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  )
                : TextButton.icon(
                    onPressed: _isSendingOtp
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            _sendOtp(resend: true);
                          },
                    icon: _isSendingOtp
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(
                      _isSendingOtp
                          ? 'Mengirim Kode...'
                          : 'Kirim Ulang Kode OTP',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildOtpDigitBox(int index, {required bool isOtpComplete}) {
    final bool hasFocus = _focusNodes[index].hasFocus;
    final bool hasValue = _otpControllers[index].text.trim().isNotEmpty;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 54,
      decoration: BoxDecoration(
        color: hasFocus || hasValue ? Colors.white : const Color(0xFFEEF3F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasFocus
              ? AppColors.primary
              : isOtpComplete
                  ? const Color(0xFF10B981)
                  : hasValue
                      ? AppColors.primary.withValues(alpha: 0.5)
                      : const Color(0xFFE2E8F0),
          width: hasFocus ? 2.0 : 1.3,
        ),
        boxShadow: hasFocus
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : const [],
      ),
      child: Center(
        child: TextField(
          controller: _otpControllers[index],
          focusNode: _focusNodes[index],
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: GoogleFonts.plusJakartaSans(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF0F172A),
          ),
          decoration: const InputDecoration(
            counterText: '',
            border: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          ),
          onChanged: (val) {
            HapticFeedback.selectionClick();
            if (val.length > 1) {
              final chars = val.split('');
              for (int i = 0; i < chars.length && (index + i) < 6; i++) {
                _otpControllers[index + i].text = chars[i];
              }
              final nextIdx = (index + chars.length).clamp(0, 5);
              _focusNodes[nextIdx].requestFocus();
              final String fullOtp =
                  _otpControllers.map((c) => c.text.trim()).join();
              _state.updateOtp(fullOtp);
              _state.saveDraftToPrefs();
              setState(() {});
              return;
            }
            if (val.isNotEmpty && index < 5) {
              _focusNodes[index + 1].requestFocus();
            } else if (val.isEmpty && index > 0) {
              _focusNodes[index - 1].requestFocus();
            }
            final String fullOtp =
                _otpControllers.map((c) => c.text.trim()).join();
            _state.updateOtp(fullOtp);
            _state.saveDraftToPrefs();
            setState(() {});
          },
        ),
      ),
    );
  }
}
