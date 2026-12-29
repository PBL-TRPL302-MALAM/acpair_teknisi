import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import '../models/order_data.dart';
import '../models/technician_state.dart';
import '../services/api_service.dart';
import '../utils/phone_number_formatter.dart';
import 'forgot_pin_screen.dart';
import 'register_step1_screen.dart';
import 'technician_home_screen.dart';
import 'verification_waiting_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final FocusNode _phoneFocusNode = FocusNode();
  final FocusNode _pinFocusNode = FocusNode();
  bool _obscurePin = true;
  bool _isLoading = false;
  bool _isPhoneFocused = false;
  bool _isPinFocused = false;
  final String _selectedCountryCode = '+62';

  @override
  void initState() {
    super.initState();
    _phoneFocusNode.addListener(_handleFocusChange);
    _pinFocusNode.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (!mounted) return;
    setState(() {
      _isPhoneFocused = _phoneFocusNode.hasFocus;
      _isPinFocused = _pinFocusNode.hasFocus;
    });
  }

  @override
  void dispose() {
    _phoneFocusNode.removeListener(_handleFocusChange);
    _pinFocusNode.removeListener(_handleFocusChange);
    _phoneFocusNode.dispose();
    _pinFocusNode.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isLoading) return;

    final String phone = _phoneController.text.trim();
    final String pin = _pinController.text.trim();

    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan masukkan nomor HP/WhatsApp'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (pin.length != 6 || !RegExp(r'^[0-9]{6}$').hasMatch(pin)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan masukkan 6 digit PIN keamanan'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final result = await ApiService.loginTeknisi(
        noTelepon: phone,
        pin: pin,
      );

      if (!mounted) return;

      final Map<String, dynamic> sessionData = result.data ?? <String, dynamic>{};
      final String statusVerifikasi =
          (sessionData['status_verifikasi'] ?? '').toString().trim().toLowerCase();
      final int techId = (sessionData['id'] is int)
          ? sessionData['id'] as int
          : int.tryParse('${sessionData['id'] ?? 0}') ?? 0;
      final String techName = (sessionData['nama'] ?? 'Teknisi').toString();
      final String techPhone =
          (sessionData['no_telepon'] ?? ApiService.normalizePhone(phone)).toString();
      final String catatanVerifikasi =
          (sessionData['catatan_verifikasi'] ?? '').toString().trim();
      final String domisiliKota =
          (sessionData['domisili_kota'] ?? '').toString().trim();
      final String kompetensi =
          (sessionData['kompetensi'] ?? '').toString().trim();
      final String statusKetersediaan =
          (sessionData['status_ketersediaan'] ?? '').toString().trim().toLowerCase();
      final bool isDeactivated = ApiService.isDeactivatedAvailability(
        statusKetersediaan,
        rawMessage: result.message,
      );

      // 0. Jika akun teknisi berstatus nonaktif (status_ketersediaan == 'nonaktif')
      if (isDeactivated &&
          statusVerifikasi != 'menunggu' &&
          statusVerifikasi != 'ditolak') {
        OrderState().setPendingVerificationSession(
          id: techId,
          name: techName,
          phone: techPhone,
          pin: pin,
          token: (sessionData['token'] ?? '').toString(),
          statusVerifikasi: 'nonaktif',
          catatanVerifikasi: catatanVerifikasi.isNotEmpty
              ? catatanVerifikasi
              : result.message,
          domisiliKota: domisiliKota,
          kompetensi: kompetensi,
        );

        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.block_rounded,
                  color: Colors.white,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    result.message.isNotEmpty
                        ? result.message
                        : 'Akun mitra teknisi Anda sedang dinonaktifkan oleh Admin.',
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF475569),
            behavior: SnackBarBehavior.floating,
          ),
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => VerificationWaitingScreen(
              teknisiId: techId,
              nama: techName,
              noTelepon: techPhone,
              pin: pin,
              token: (sessionData['token'] ?? '').toString(),
              domisiliKota: domisiliKota,
              kompetensi: kompetensi,
              initialStatus: 'nonaktif',
              initialNote: catatanVerifikasi.isNotEmpty
                  ? catatanVerifikasi
                  : result.message,
            ),
          ),
        );
        return;
      }

      // 1. Jika status verifikasi masih 'menunggu', simpan kredensial sementara & arahkan ke Waiting Room
      if (statusVerifikasi == 'menunggu') {
        OrderState().setPendingVerificationSession(
          id: techId,
          name: techName,
          phone: techPhone,
          pin: pin,
          token: (sessionData['token'] ?? '').toString(),
          statusVerifikasi: 'menunggu',
          catatanVerifikasi: catatanVerifikasi,
          domisiliKota: domisiliKota,
          kompetensi: kompetensi,
        );

        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.hourglass_top_rounded,
                  color: Colors.white,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(result.message)),
              ],
            ),
            backgroundColor: const Color(0xFFD97706),
            behavior: SnackBarBehavior.floating,
          ),
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => VerificationWaitingScreen(
              teknisiId: techId,
              nama: techName,
              noTelepon: techPhone,
              pin: pin,
              token: (sessionData['token'] ?? '').toString(),
              domisiliKota: domisiliKota,
              kompetensi: kompetensi,
              initialStatus: 'menunggu',
              initialNote: catatanVerifikasi,
            ),
          ),
        );
        return;
      }

      // 2. Jika status verifikasi 'ditolak', arahkan ke VerificationWaitingScreen (mode ditolak)
      if (statusVerifikasi == 'ditolak') {
        final String rejectedToken = (sessionData['token'] ?? '').toString();
        OrderState().setPendingVerificationSession(
          id: techId,
          name: techName,
          phone: techPhone,
          pin: pin,
          token: rejectedToken,
          statusVerifikasi: 'ditolak',
          catatanVerifikasi: catatanVerifikasi.isNotEmpty
              ? catatanVerifikasi
              : result.message,
          domisiliKota: domisiliKota,
          kompetensi: kompetensi,
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => VerificationWaitingScreen(
              teknisiId: techId,
              nama: techName,
              noTelepon: techPhone,
              pin: pin,
              token: rejectedToken,
              domisiliKota: domisiliKota,
              kompetensi: kompetensi,
              initialStatus: 'ditolak',
              initialNote: catatanVerifikasi.isNotEmpty
                  ? catatanVerifikasi
                  : result.message,
            ),
          ),
        );
        return;
      }

      if (result.success) {
        final dynamic rawRating = sessionData['rating_rata'];
        final double ratingRata = rawRating is num
            ? rawRating.toDouble()
            : double.tryParse('${rawRating ?? 0}') ?? 0.0;
        OrderState().clearPendingVerificationSession();
        OrderState().updateTechnicianSession(
          id: techId,
          name: techName,
          phone: techPhone,
          statusKetersediaan:
              (sessionData['status_ketersediaan'] ?? 'offline').toString(),
          domisiliKota: (sessionData['domisili_kota'] ?? '').toString(),
          kompetensi: (sessionData['kompetensi'] ?? '').toString(),
          ratingRata: ratingRata,
        );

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
                  child: Text(
                    result.message,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const TechnicianHomeScreen()),
        );
      } else {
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
                Expanded(
                  child: Text(result.message),
                ),
              ],
            ),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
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

  @override
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(height: 12),

                    // Logo tanpa background & tanpa card
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: Image.asset(
                        'assets/images/acpair_teknisi.png',
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) =>
                            const Icon(
                          Icons.ac_unit_rounded,
                          color: AppColors.primary,
                          size: 56,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Centered Headline
                    Text(
                      'Masuk Mitra Teknisi',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Centered Subtitle
                    Text(
                      'Kelola pesanan servis AC dan pantau komisi harian Anda dengan cepat.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 30),

                    // Phone Input Field (flat modern, konsisten dengan acpair_pelanggan)
                    Container(
                      height: 54,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _isPhoneFocused
                              ? AppColors.primary
                              : const Color(0xFFE2E8F0),
                          width: _isPhoneFocused ? 1.6 : 1.2,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _phoneFocusNode.requestFocus(),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _WhatsAppPhoneBubbleIcon(
                                  color: _isPhoneFocused
                                      ? AppColors.primary
                                      : const Color(0xFF0F172A),
                                  size: 21,
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  height: 22,
                                  width: 1.2,
                                  color: const Color(0xFFE2E8F0),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  _selectedCountryCode,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF0F172A),
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _phoneController,
                              focusNode: _phoneFocusNode,
                              enabled: !_isLoading,
                              keyboardType: TextInputType.phone,
                              inputFormatters: const [
                                IndonesianPhoneNumberFormatter(),
                              ],
                              textInputAction: TextInputAction.next,
                              autofillHints: const [
                                AutofillHints.telephoneNumberNational,
                              ],
                              onSubmitted: (_) {
                                FocusScope.of(context)
                                    .requestFocus(_pinFocusNode);
                              },
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F172A),
                                letterSpacing: 0.3,
                              ),
                              cursorColor: AppColors.primary,
                              decoration: InputDecoration(
                                hintText: '812-6616-7086',
                                hintStyle: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF94A3B8),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                suffixIcon: _phoneController.text.isNotEmpty
                                    ? IconButton(
                                        constraints: const BoxConstraints(
                                          minWidth: 36,
                                          minHeight: 36,
                                        ),
                                        icon: const Icon(
                                          Icons.cancel_rounded,
                                          size: 18,
                                          color: AppColors.textLight,
                                        ),
                                        onPressed: () {
                                          HapticFeedback.selectionClick();
                                          setState(() {
                                            _phoneController.clear();
                                          });
                                        },
                                      )
                                    : null,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // PIN Input Field (tanpa 6-dot progress & tanpa kartu info hijau)
                    Container(
                      height: 54,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _isPinFocused
                              ? AppColors.primary
                              : const Color(0xFFE2E8F0),
                          width: _isPinFocused ? 1.6 : 1.2,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _pinFocusNode.requestFocus(),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.lock_outline_rounded,
                                  color: Color(0xFF0F172A),
                                  size: 21,
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  height: 22,
                                  width: 1.2,
                                  color: const Color(0xFFE2E8F0),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _pinController,
                              focusNode: _pinFocusNode,
                              enabled: !_isLoading,
                              obscureText: _obscurePin,
                              obscuringCharacter: '•',
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _handleLogin(),
                              onChanged: (val) {
                                if (val.trim().length == 6) {
                                  HapticFeedback.lightImpact();
                                }
                                setState(() {});
                              },
                              maxLength: 6,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: _obscurePin ? 3.5 : 2.0,
                                color: const Color(0xFF0F172A),
                              ),
                              cursorColor: AppColors.primary,
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: 'Masukkan 6 digit PIN',
                                hintStyle: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF94A3B8),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              _obscurePin
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 20,
                              color: const Color(0xFF94A3B8),
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _obscurePin = !_obscurePin;
                              });
                            },
                            splashRadius: 20,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Lupa PIN? di kanan (tanpa 6 titik di kiri)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _isLoading
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const ForgotPinScreen(),
                                  ),
                                );
                              },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Lupa PIN?',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Primary Action Button (Solid #0073B7, tanpa shadow glow)
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _isLoading
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                _handleLogin();
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor:
                              AppColors.primary.withValues(alpha: 0.7),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white),
                                ),
                              )
                            : Text(
                                'Masuk ke Aplikasi Teknisi',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.2,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Footer Switcher to Register
                    InkWell(
                      onTap: _isLoading
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              TechnicianState().reset();
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const RegisterStep1Screen(),
                                ),
                              );
                            },
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 6,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: RichText(
                            text: TextSpan(
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13.5,
                                color: AppColors.textMuted,
                              ),
                              children: const [
                                TextSpan(
                                  text:
                                      'Belum terdaftar sebagai mitra teknisi? ',
                                ),
                                TextSpan(
                                  text: 'Daftar Sekarang & Mulai Terima Job',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                    decoration: TextDecoration.underline,
                                    decorationColor: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WhatsAppPhoneBubbleIcon extends StatelessWidget {
  final Color color;
  final double size;

  const _WhatsAppPhoneBubbleIcon({
    required this.color,
    this.size = 21,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _WhatsAppPhoneBubblePainter(color: color),
      ),
    );
  }
}

class _WhatsAppPhoneBubblePainter extends CustomPainter {
  final Color color;

  const _WhatsAppPhoneBubblePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final Paint strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Outer speech bubble circle with bottom-left tail
    final Path bubblePath = Path();
    final Rect circleRect = Rect.fromCircle(
      center: Offset(w * 0.52, h * 0.48),
      radius: w * 0.41,
    );
    // Start around bottom-left after tail and sweep almost full circle
    bubblePath.addArc(circleRect, 2.55, 5.38);
    // Tail at bottom-left
    bubblePath.lineTo(w * 0.13, h * 0.87);
    bubblePath.lineTo(w * 0.30, h * 0.81);
    canvas.drawPath(bubblePath, strokePaint);

    // Inner handset wave/arc inside the bubble
    final Paint phonePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.55
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Path handset = Path()
      ..moveTo(w * 0.41, h * 0.35)
      ..quadraticBezierTo(w * 0.36, h * 0.47, w * 0.48, h * 0.58)
      ..quadraticBezierTo(w * 0.58, h * 0.66, w * 0.67, h * 0.58);
    canvas.drawPath(handset, phonePaint);

    // Small handset ear & mouth tips
    canvas.drawLine(
      Offset(w * 0.41, h * 0.35),
      Offset(w * 0.46, h * 0.39),
      phonePaint,
    );
    canvas.drawLine(
      Offset(w * 0.62, h * 0.53),
      Offset(w * 0.67, h * 0.58),
      phonePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _WhatsAppPhoneBubblePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
