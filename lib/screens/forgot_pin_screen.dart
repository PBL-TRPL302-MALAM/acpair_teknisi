import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';

enum _ForgotPinStage {
  inputEmail,
  verifyOtp,
  setNewPin,
}

class ForgotPinScreen extends StatefulWidget {
  const ForgotPinScreen({super.key});

  @override
  State<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends State<ForgotPinScreen>
    with WidgetsBindingObserver {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _newPinController = TextEditingController();
  final TextEditingController _confirmPinController = TextEditingController();
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());

  final FocusNode _emailFocusNode = FocusNode();
  final FocusNode _newPinFocusNode = FocusNode();
  final FocusNode _confirmPinFocusNode = FocusNode();

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  _ForgotPinStage _stage = _ForgotPinStage.inputEmail;
  String _verifiedEmail = '';
  String _otpVerifiedToken = '';
  DateTime? _cooldownUntil;
  int _countdownSeconds = 0;
  bool _isOtpLocked = false;
  int? _attemptsRemaining;
  Timer? _timer;

  bool _isLoading = false;
  bool _obscureNewPin = true;
  bool _obscureConfirmPin = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (final node in _otpFocusNodes) {
      node.addListener(() {
        if (mounted) setState(() {});
      });
    }
    _emailFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
    _newPinFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
    _confirmPinFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncCooldownTimer();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _emailController.dispose();
    _newPinController.dispose();
    _confirmPinController.dispose();
    _emailFocusNode.dispose();
    _newPinFocusNode.dispose();
    _confirmPinFocusNode.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  int _remainingCooldown() {
    if (_cooldownUntil == null) return 0;
    final int diff = _cooldownUntil!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  void _startCooldown(int seconds) {
    _cooldownUntil =
        seconds > 0 ? DateTime.now().add(Duration(seconds: seconds)) : null;
    _syncCooldownTimer();
  }

  void _syncCooldownTimer() {
    _timer?.cancel();
    final int remaining = _remainingCooldown();
    if (!mounted) return;
    setState(() {
      _countdownSeconds = remaining;
    });
    if (remaining > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        final int updated = _remainingCooldown();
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

  Future<void> _sendOtp({required bool resend}) async {
    if (_isLoading) return;
    final String email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty || !_emailRegex.hasMatch(email)) {
      _showSnackBar(
        'Masukkan alamat email terdaftar yang valid.',
        backgroundColor: AppColors.error,
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final result = await ApiService.sendRegistrationOtp(
        email: email,
        purpose: 'reset_pin',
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
      final bool isLocked = code == 'OTP_LOCKED' ||
          code == 'OTP_COOLDOWN_ACTIVE' ||
          code == 'OTP_MAX_ATTEMPTS' ||
          lockSec > 0;

      if (result.success) {
        setState(() {
          _verifiedEmail = email;
          _isOtpLocked = false;
          _attemptsRemaining = int.tryParse('${data['attempts_remaining'] ?? ''}');
          _stage = _ForgotPinStage.verifyOtp;
        });
        _startCooldown(cooldownSec);
        _showSnackBar(
          result.message,
          backgroundColor: AppColors.success,
          icon: Icons.mark_email_read_outlined,
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _otpFocusNodes[0].requestFocus();
          }
        });
      } else {
        setState(() {
          _isOtpLocked = isLocked && cooldownSec > 0;
          if (data['attempts_remaining'] != null) {
            _attemptsRemaining = int.tryParse('${data['attempts_remaining']}');
          }
        });
        if (cooldownSec > 0) {
          _startCooldown(cooldownSec);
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
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    if (_isLoading) return;
    final String otp = _otpControllers.map((c) => c.text.trim()).join();
    if (otp.length != 6 || !RegExp(r'^[0-9]{6}$').hasMatch(otp)) {
      _showSnackBar(
        'Masukkan 6-digit kode OTP yang dikirim ke email Anda.',
        backgroundColor: AppColors.error,
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final result = await ApiService.verifyRegistrationOtp(
        email: _verifiedEmail,
        otp: otp,
        purpose: 'reset_pin',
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
        setState(() {
          _otpVerifiedToken = token;
          _stage = _ForgotPinStage.setNewPin;
        });
        _showSnackBar(
          result.message,
          backgroundColor: AppColors.success,
          icon: Icons.verified_rounded,
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _newPinFocusNode.requestFocus();
          }
        });
      } else {
        final String code = (data['code'] ?? '').toString().trim().toUpperCase();
        final int lockSec = int.tryParse('${data['lock_seconds'] ?? ''}') ?? 0;
        final int cooldownSec = lockSec > 0
            ? lockSec
            : (int.tryParse('${data['cooldown_seconds'] ?? ''}') ?? 0);
        final bool isLocked = code == 'OTP_LOCKED' ||
            code == 'OTP_COOLDOWN_ACTIVE' ||
            code == 'OTP_MAX_ATTEMPTS' ||
            lockSec > 0;
        setState(() {
          _isOtpLocked = isLocked && cooldownSec > 0;
          if (data['attempts_remaining'] != null) {
            _attemptsRemaining = int.tryParse('${data['attempts_remaining']}');
          }
        });
        if (cooldownSec > 0) {
          _startCooldown(cooldownSec);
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
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _submitNewPin() async {
    if (_isLoading) return;
    final String newPin = _newPinController.text.trim();
    final String confirmPin = _confirmPinController.text.trim();

    if (newPin.length != 6 || !RegExp(r'^[0-9]{6}$').hasMatch(newPin)) {
      _showSnackBar(
        'PIN baru harus terdiri dari 6 digit angka.',
        backgroundColor: AppColors.error,
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    if (newPin != confirmPin) {
      _showSnackBar(
        'Konfirmasi PIN baru tidak cocok.',
        backgroundColor: AppColors.error,
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final result = await ApiService.resetPinTeknisi(
        email: _verifiedEmail,
        otpVerifiedToken: _otpVerifiedToken,
        newPin: newPin,
      );
      if (!mounted) return;

      if (result.success) {
        _showSnackBar(
          result.message,
          backgroundColor: AppColors.success,
          icon: Icons.check_circle_outline_rounded,
        );
        Navigator.pop(context, true);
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
          _isLoading = false;
        });
      }
    }
  }

  int get _stepNumber {
    switch (_stage) {
      case _ForgotPinStage.inputEmail:
        return 1;
      case _ForgotPinStage.verifyOtp:
        return 2;
      case _ForgotPinStage.setNewPin:
        return 3;
    }
  }

  String get _stepSubtitle {
    switch (_stage) {
      case _ForgotPinStage.inputEmail:
        return 'Langkah 1 dari 3: Masukkan Email Terdaftar';
      case _ForgotPinStage.verifyOtp:
        return 'Langkah 2 dari 3: Verifikasi OTP Email';
      case _ForgotPinStage.setNewPin:
        return 'Langkah 3 dari 3: Buat PIN Baru 6 Digit';
    }
  }

  @override
  Widget build(BuildContext context) {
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
                'Lupa PIN Keamanan',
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
                      _stepSubtitle,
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
                  flex: _stepNumber,
                  child: Container(color: AppColors.primary, height: 3),
                ),
                if (3 - _stepNumber > 0)
                  Expanded(
                    flex: 3 - _stepNumber,
                    child: Container(
                      color: const Color(0xFFE2E8F0),
                      height: 3,
                    ),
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
                    _buildHeaderCard(),
                    const SizedBox(height: 16),
                    if (_stage == _ForgotPinStage.inputEmail)
                      _buildEmailStageCard(),
                    if (_stage == _ForgotPinStage.verifyOtp)
                      _buildOtpStageCard(),
                    if (_stage == _ForgotPinStage.setNewPin)
                      _buildNewPinStageCard(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard() {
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
              Icons.lock_reset_rounded,
              color: Color(0xFF0066B2),
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Atur Ulang PIN via OTP Email',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Setelah reset berhasil, Anda tetap login harian menggunakan nomor telepon dan PIN 6 digit yang baru.',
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

  Widget _buildEmailStageCard() {
    final bool isEmailValid =
        _emailRegex.hasMatch(_emailController.text.trim().toLowerCase());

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
            'Email Akun Teknisi',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: _emailFocusNode.hasFocus
                  ? Colors.white
                  : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _emailFocusNode.hasFocus
                    ? AppColors.primary
                    : isEmailValid
                        ? const Color(0xFF10B981).withValues(alpha: 0.45)
                        : const Color(0xFFE2E8F0),
                width: _emailFocusNode.hasFocus ? 1.8 : 1.2,
              ),
            ),
            child: Row(
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 16, right: 10),
                  child: Icon(
                    Icons.email_outlined,
                    size: 21,
                    color: Color(0xFF1E293B),
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _emailController,
                    focusNode: _emailFocusNode,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _sendOtp(resend: false),
                    onChanged: (_) => setState(() {}),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Masukkan email terdaftar',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF94A3B8),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      _sendOtp(resend: false);
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0066B2),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Kirim Kode OTP',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOtpStageCard() {
    final bool isOtpComplete =
        _otpControllers.every((c) => c.text.trim().isNotEmpty);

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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F9FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBAE6FD)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.email_outlined,
                  color: AppColors.primary,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _verifiedEmail,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _isLoading
                      ? null
                      : () {
                          setState(() {
                            _stage = _ForgotPinStage.inputEmail;
                          });
                        },
                  child: Text(
                    'Ubah',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Text(
              'Masukkan 6-Digit Kode OTP',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1E293B),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(
              6,
              (index) => Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: index < 5 ? 7 : 0),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 52,
                    decoration: BoxDecoration(
                      color: _otpFocusNodes[index].hasFocus ||
                              _otpControllers[index].text.isNotEmpty
                          ? Colors.white
                          : const Color(0xFFEEF3F9),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _otpFocusNodes[index].hasFocus
                            ? AppColors.primary
                            : isOtpComplete
                                ? const Color(0xFF10B981)
                                : const Color(0xFFE2E8F0),
                        width: _otpFocusNodes[index].hasFocus ? 2 : 1.2,
                      ),
                    ),
                    child: Center(
                      child: TextField(
                        controller: _otpControllers[index],
                        focusNode: _otpFocusNodes[index],
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        maxLength: 6,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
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
                          if (val.length > 1) {
                            final chars = val.split('');
                            for (int i = 0;
                                i < chars.length && (index + i) < 6;
                                i++) {
                              _otpControllers[index + i].text = chars[i];
                            }
                            final nextIdx =
                                (index + chars.length).clamp(0, 5);
                            _otpFocusNodes[nextIdx].requestFocus();
                            setState(() {});
                            return;
                          }
                          if (val.isNotEmpty && index < 5) {
                            _otpFocusNodes[index + 1].requestFocus();
                          } else if (val.isEmpty && index > 0) {
                            _otpFocusNodes[index - 1].requestFocus();
                          }
                          setState(() {});
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (_isOtpLocked && _countdownSeconds > 0) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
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
                      'OTP dikunci sementara. Tunggu ${_formatCountdown(_countdownSeconds)}.',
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
          ] else if (_attemptsRemaining != null && _attemptsRemaining! < 5) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Center(
                child: Text(
                  'Sisa percobaan OTP: $_attemptsRemaining kali',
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
                ? Text(
                    _isOtpLocked
                        ? 'Buka kunci dalam ${_formatCountdown(_countdownSeconds)}'
                        : 'Kirim ulang kode dalam ${_formatCountdown(_countdownSeconds)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF64748B),
                    ),
                  )
                : TextButton.icon(
                    onPressed:
                        _isLoading ? null : () => _sendOtp(resend: true),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(
                      'Kirim Ulang Kode OTP',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      _verifyOtp();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0066B2),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Verifikasi OTP',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewPinStageCard() {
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
            'PIN Baru (6 Digit Angka)',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: _newPinFocusNode.hasFocus
                  ? Colors.white
                  : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _newPinFocusNode.hasFocus
                    ? AppColors.primary
                    : const Color(0xFFE2E8F0),
                width: _newPinFocusNode.hasFocus ? 1.8 : 1.2,
              ),
            ),
            child: TextField(
              controller: _newPinController,
              focusNode: _newPinFocusNode,
              keyboardType: TextInputType.number,
              obscureText: _obscureNewPin,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _confirmPinFocusNode.requestFocus(),
              onChanged: (_) => setState(() {}),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
                color: const Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '••••••',
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureNewPin
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: () {
                    setState(() {
                      _obscureNewPin = !_obscureNewPin;
                    });
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Konfirmasi PIN Baru',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: _confirmPinFocusNode.hasFocus
                  ? Colors.white
                  : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _confirmPinFocusNode.hasFocus
                    ? AppColors.primary
                    : const Color(0xFFE2E8F0),
                width: _confirmPinFocusNode.hasFocus ? 1.8 : 1.2,
              ),
            ),
            child: TextField(
              controller: _confirmPinController,
              focusNode: _confirmPinFocusNode,
              keyboardType: TextInputType.number,
              obscureText: _obscureConfirmPin,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submitNewPin(),
              onChanged: (_) => setState(() {}),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
                color: const Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '••••••',
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureConfirmPin
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: () {
                    setState(() {
                      _obscureConfirmPin = !_obscureConfirmPin;
                    });
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      _submitNewPin();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0066B2),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Simpan PIN Baru',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
