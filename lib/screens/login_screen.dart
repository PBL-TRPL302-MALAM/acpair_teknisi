import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import '../models/order_data.dart';
import '../models/technician_state.dart';
import '../services/api_service.dart';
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
        OrderState().setPendingVerificationSession(
          id: techId,
          name: techName,
          phone: techPhone,
          pin: pin,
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
  Widget build(BuildContext context) {
    final int pinLength = _pinController.text.trim().length;
    final bool isPhoneFilled = _phoneController.text.trim().length >= 8;
    final bool isPinComplete = pinLength == 6;
    final bool isFormReady = isPhoneFilled && isPinComplete;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F7FB),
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
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20.0,
                  vertical: 24.0,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // App Brand Squircle Logo
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white,
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.10),
                              blurRadius: 24,
                              spreadRadius: 0,
                              offset: const Offset(0, 8),
                            ),
                            BoxShadow(
                              color:
                                  const Color(0xFF0F172A).withValues(alpha: 0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(11),
                        child: Image.asset(
                          'assets/images/acpair_teknisi.png',
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                            Icons.ac_unit_rounded,
                            color: AppColors.primary,
                            size: 32,
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Brand Name
                      Text(
                        'AcPair Teknisi',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0B2D5C),
                          letterSpacing: -0.5,
                        ),
                      ),

                      const SizedBox(height: 22),

                      // Main Login White Card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: Colors.white,
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  const Color(0xFF0F172A).withValues(alpha: 0.06),
                              blurRadius: 32,
                              spreadRadius: 0,
                              offset: const Offset(0, 14),
                            ),
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.04),
                              blurRadius: 12,
                              spreadRadius: 0,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Title Section
                            Text(
                              'Masuk Mitra Teknisi',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0F172A),
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Kelola pesanan servis AC dan pantau komisi harian Anda dengan cepat.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF64748B),
                                height: 1.45,
                              ),
                            ),

                            const SizedBox(height: 22),

                            // Form: Phone Input Label + Live Check Indicator
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Nomor HP / WhatsApp Terdaftar',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF1E293B),
                                    ),
                                  ),
                                ),
                                if (isPhoneFilled)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    size: 17,
                                    color: Color(0xFF10B981),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOut,
                              decoration: BoxDecoration(
                                color: _isPhoneFocused
                                    ? Colors.white
                                    : const Color(0xFFEEF3F9),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _isPhoneFocused
                                      ? AppColors.primary
                                      : isPhoneFilled
                                          ? const Color(0xFF10B981)
                                              .withValues(alpha: 0.45)
                                          : const Color(0xFFE2E8F0)
                                              .withValues(alpha: 0.8),
                                  width: _isPhoneFocused ? 1.8 : 1.2,
                                ),
                                boxShadow: _isPhoneFocused
                                    ? [
                                        BoxShadow(
                                          color: AppColors.primary
                                              .withValues(alpha: 0.12),
                                          blurRadius: 14,
                                          offset: const Offset(0, 4),
                                        ),
                                      ]
                                    : const [],
                              ),
                              child: Row(
                                children: [
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _phoneFocusNode.requestFocus(),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 16,
                                            right: 12,
                                            top: 14,
                                            bottom: 14,
                                          ),
                                          child: _WhatsAppPhoneBubbleIcon(
                                            color: isPhoneFilled &&
                                                    !_isPhoneFocused
                                                ? const Color(0xFF10B981)
                                                : _isPhoneFocused
                                                    ? AppColors.primary
                                                    : const Color(0xFF1E293B),
                                            size: 21,
                                          ),
                                        ),
                                        Container(
                                          width: 1.2,
                                          height: 22,
                                          color: const Color(0xFFCBD5E1),
                                        ),
                                        const SizedBox(width: 12),
                                        Text(
                                          _selectedCountryCode,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF0F172A),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: _phoneController,
                                      focusNode: _phoneFocusNode,
                                      keyboardType: TextInputType.phone,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [
                                        AutofillHints.telephoneNumberNational,
                                      ],
                                      onSubmitted: (_) {
                                        FocusScope.of(context)
                                            .requestFocus(_pinFocusNode);
                                      },
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF0F172A),
                                        letterSpacing: 0.2,
                                      ),
                                      decoration: InputDecoration(
                                        hintText:
                                            'Masukkan nomor HP / WhatsApp',
                                        hintStyle: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF94A3B8),
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 16,
                                        ),
                                        border: InputBorder.none,
                                        suffixIcon:
                                            _phoneController.text.isNotEmpty
                                                ? IconButton(
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 48,
                                                      minHeight: 48,
                                                    ),
                                                    icon: const Icon(
                                                      Icons.cancel_rounded,
                                                      size: 19,
                                                      color: AppColors.textLight,
                                                    ),
                                                    onPressed: () {
                                                      HapticFeedback
                                                          .selectionClick();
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

                            const SizedBox(height: 18),

                            // Form: PIN Input Label + 6-Dot Visual Progress + Lupa PIN Pill
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'PIN Keamanan / Sandi 6 Digit',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF1E293B),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                // 6-Dot Visual PIN Progress for Lay Users
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: List.generate(6, (index) {
                                    final bool isFilled = index < pinLength;
                                    return AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                      ),
                                      width: isFilled ? 7.5 : 6,
                                      height: isFilled ? 7.5 : 6,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isPinComplete
                                            ? const Color(0xFF10B981)
                                            : isFilled
                                                ? AppColors.primary
                                                : const Color(0xFFCBD5E1),
                                      ),
                                    );
                                  }),
                                ),
                                const SizedBox(width: 8),
                                Material(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(999),
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      ScaffoldMessenger.of(context)
                                          .hideCurrentSnackBar();
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Silakan hubungi Admin AcPair untuk bantuan reset PIN Anda.',
                                          ),
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: const Color(0xFFBFDBFE),
                                          width: 1,
                                        ),
                                      ),
                                      child: Text(
                                        'Lupa PIN?',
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
                            const SizedBox(height: 8),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOut,
                              decoration: BoxDecoration(
                                color: _isPinFocused
                                    ? Colors.white
                                    : const Color(0xFFEEF3F9),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _isPinFocused
                                      ? AppColors.primary
                                      : isPinComplete
                                          ? const Color(0xFF10B981)
                                              .withValues(alpha: 0.5)
                                          : const Color(0xFFE2E8F0)
                                              .withValues(alpha: 0.8),
                                  width: _isPinFocused ? 1.8 : 1.2,
                                ),
                                boxShadow: _isPinFocused
                                    ? [
                                        BoxShadow(
                                          color: AppColors.primary
                                              .withValues(alpha: 0.12),
                                          blurRadius: 14,
                                          offset: const Offset(0, 4),
                                        ),
                                      ]
                                    : const [],
                              ),
                              child: Row(
                                children: [
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _pinFocusNode.requestFocus(),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 16,
                                            right: 12,
                                            top: 14,
                                            bottom: 14,
                                          ),
                                          child: Icon(
                                            isPinComplete
                                                ? Icons.lock_rounded
                                                : Icons.lock_outline_rounded,
                                            size: 21,
                                            color: isPinComplete
                                                ? const Color(0xFF10B981)
                                                : _isPinFocused
                                                    ? AppColors.primary
                                                    : const Color(0xFF1E293B),
                                          ),
                                        ),
                                        Container(
                                          width: 1.2,
                                          height: 22,
                                          color: const Color(0xFFCBD5E1),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: _pinController,
                                      focusNode: _pinFocusNode,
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
                                        letterSpacing: _obscurePin ? 5.0 : 2.0,
                                        color: const Color(0xFF0F172A),
                                      ),
                                      decoration: InputDecoration(
                                        counterText: '',
                                        hintText: 'Masukkan 6 angka PIN',
                                        hintStyle: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF94A3B8),
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0,
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 16,
                                        ),
                                        suffixIcon: IconButton(
                                          constraints: const BoxConstraints(
                                            minWidth: 48,
                                            minHeight: 48,
                                          ),
                                          icon: Icon(
                                            _obscurePin
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            size: 21,
                                            color: _obscurePin
                                                ? const Color(0xFF64748B)
                                                : AppColors.primary,
                                          ),
                                          onPressed: () {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              _obscurePin = !_obscurePin;
                                            });
                                          },
                                        ),
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 14),

                            // Security / Operational Helper Note (with green shield checkmark in soft callout)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFDCFCE7),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 1),
                                    child: Icon(
                                      Icons.verified_user_outlined,
                                      size: 17,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Gunakan nomor ponsel yang didaftarkan ke koordinator operasional',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: const Color(0xFF334155),
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 20),

                            // Login Button with dynamic readiness elevation
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0066B2).withValues(
                                      alpha: isFormReady ? 0.32 : 0.18,
                                    ),
                                    blurRadius: isFormReady ? 20 : 12,
                                    offset: Offset(0, isFormReady ? 8 : 5),
                                  ),
                                ],
                              ),
                              child: SizedBox(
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
                                    backgroundColor: isFormReady
                                        ? const Color(0xFF005CA3)
                                        : const Color(0xFF0066B2),
                                    disabledBackgroundColor:
                                        const Color(0xFF0066B2)
                                            .withValues(alpha: 0.7),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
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
                                      : Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                'Masuk ke Aplikasi Teknisi',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                  fontSize: 15.5,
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

                            const SizedBox(height: 18),

                            // Register CTA Footer inside Soft Separated Container (Prevents Mis-tap)
                            Material(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  TechnicianState().reset();
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const RegisterStep1Screen(),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: const Color(0xFFE2E8F0),
                                      width: 1,
                                    ),
                                  ),
                                  child: Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 4,
                                    runSpacing: 3,
                                    children: [
                                      Text(
                                        'Belum terdaftar sebagai mitra teknisi?',
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF64748B),
                                        ),
                                      ),
                                      Text(
                                        'Daftar Sekarang & Mulai Terima Job',
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF0066B2),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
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
