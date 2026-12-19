import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import '../models/technician_state.dart';
import 'register_step2_screen.dart';

class RegisterStep1Screen extends StatefulWidget {
  const RegisterStep1Screen({super.key});

  @override
  State<RegisterStep1Screen> createState() => _RegisterStep1ScreenState();
}

class _RegisterStep1ScreenState extends State<RegisterStep1Screen> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _domisiliController;
  late final TextEditingController _pinController;
  final FocusNode _nameFocusNode = FocusNode();
  final FocusNode _phoneFocusNode = FocusNode();
  final FocusNode _emailFocusNode = FocusNode();
  final FocusNode _domisiliFocusNode = FocusNode();
  final FocusNode _pinFocusNode = FocusNode();
  bool _obscurePin = true;
  bool _isNameFocused = false;
  bool _isPhoneFocused = false;
  bool _isEmailFocused = false;
  bool _isDomisiliFocused = false;
  bool _isPinFocused = false;
  final TechnicianState _state = TechnicianState();

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _state.data.fullName);
    _phoneController = TextEditingController(text: _state.data.phone);
    _emailController = TextEditingController(text: _state.data.email);
    _domisiliController = TextEditingController(text: _state.data.domisiliKota);
    _pinController = TextEditingController(text: _state.data.pin);
    _nameFocusNode.addListener(_handleFocusChange);
    _phoneFocusNode.addListener(_handleFocusChange);
    _emailFocusNode.addListener(_handleFocusChange);
    _domisiliFocusNode.addListener(_handleFocusChange);
    _pinFocusNode.addListener(_handleFocusChange);
    _restoreDraftIfNeeded();
  }

  Future<void> _restoreDraftIfNeeded() async {
    await _state.restoreDraftFromPrefs();
    if (!mounted) return;
    setState(() {
      if (_nameController.text.trim().isEmpty &&
          _state.data.fullName.trim().isNotEmpty) {
        _nameController.text = _state.data.fullName;
      }
      if (_phoneController.text.trim().isEmpty &&
          _state.data.phone.trim().isNotEmpty) {
        _phoneController.text = _state.data.phone;
      }
      if (_emailController.text.trim().isEmpty &&
          _state.data.email.trim().isNotEmpty) {
        _emailController.text = _state.data.email;
      }
      if (_domisiliController.text.trim().isEmpty &&
          _state.data.domisiliKota.trim().isNotEmpty) {
        _domisiliController.text = _state.data.domisiliKota;
      }
    });
  }

  void _handleFocusChange() {
    if (!mounted) return;
    setState(() {
      _isNameFocused = _nameFocusNode.hasFocus;
      _isPhoneFocused = _phoneFocusNode.hasFocus;
      _isEmailFocused = _emailFocusNode.hasFocus;
      _isDomisiliFocused = _domisiliFocusNode.hasFocus;
      _isPinFocused = _pinFocusNode.hasFocus;
    });
  }

  @override
  void dispose() {
    _nameFocusNode.removeListener(_handleFocusChange);
    _phoneFocusNode.removeListener(_handleFocusChange);
    _emailFocusNode.removeListener(_handleFocusChange);
    _domisiliFocusNode.removeListener(_handleFocusChange);
    _pinFocusNode.removeListener(_handleFocusChange);
    _nameFocusNode.dispose();
    _phoneFocusNode.dispose();
    _emailFocusNode.dispose();
    _domisiliFocusNode.dispose();
    _pinFocusNode.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _domisiliController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _onNext() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan masukkan nama lengkap Anda'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (_phoneController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan masukkan nomor WhatsApp aktif Anda'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final String email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty || !_emailRegex.hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan masukkan alamat email aktif yang valid'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (_domisiliController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan masukkan alamat domisili lengkap sesuai KTP Anda'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final String pin = _pinController.text.trim();
    if (pin.length != 6 || !RegExp(r'^[0-9]{6}$').hasMatch(pin)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PIN keamanan harus terdiri dari 6 digit angka'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (_state.data.skills.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan pilih minimal 1 keahlian teknis'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    _state.updateName(_nameController.text.trim());
    _state.updatePhone(_phoneController.text.trim());
    _state.updateEmail(email);
    _state.updateDomisiliKota(_domisiliController.text.trim());
    _state.updatePin(pin);
    await _state.saveDraftToPrefs();

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RegisterStep2Screen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isNameFilled = _nameController.text.trim().length >= 3;
    final bool isPhoneFilled = _phoneController.text.trim().length >= 8;
    final bool isEmailFilled =
        _emailRegex.hasMatch(_emailController.text.trim().toLowerCase());
    final bool isDomisiliFilled = _domisiliController.text.trim().length >= 4;
    final int pinLength = _pinController.text.trim().length;
    final bool isPinComplete = pinLength == 6;
    final bool isStep1Ready = isNameFilled &&
        isPhoneFilled &&
        isEmailFilled &&
        isDomisiliFilled &&
        isPinComplete &&
        _state.data.skills.isNotEmpty;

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
                      'Langkah 1 dari 3: Data Diri & Keahlian',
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
                  child: Container(
                    height: 3,
                    color: AppColors.primary,
                  ),
                ),
                Expanded(
                  child: Container(
                    height: 3,
                    color: const Color(0xFFE2E8F0),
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
                    if (_state.data.isResubmission) ...[
                      _buildResubmissionNoticeBanner(),
                      const SizedBox(height: 16),
                    ],
                    // Banner Hero Card
                    _buildProgramBanner(),

                    const SizedBox(height: 16),

                    // Section 1: Data Identitas & Kontak
                    _buildIdentitySection(
                      isNameFilled: isNameFilled,
                      isPhoneFilled: isPhoneFilled,
                      isEmailFilled: isEmailFilled,
                      isDomisiliFilled: isDomisiliFilled,
                      pinLength: pinLength,
                      isPinComplete: isPinComplete,
                    ),

                    const SizedBox(height: 16),

                    // Section 2: Spesialisasi & Pengalaman HVAC
                    _buildSpecializationSection(),

                    const SizedBox(height: 100), // Space for sticky bottom button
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
                          alpha: isStep1Ready ? 0.30 : 0.16,
                        ),
                        blurRadius: isStep1Ready ? 18 : 10,
                        offset: Offset(0, isStep1Ready ? 6 : 4),
                      ),
                    ],
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        _onNext();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isStep1Ready
                            ? const Color(0xFF005CA3)
                            : const Color(0xFF0066B2),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              'Lanjut: Verifikasi OTP Email',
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
                          const Icon(Icons.arrow_forward_rounded, size: 19),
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

  Widget _buildResubmissionNoticeBanner() {
    final String note = _state.data.rejectionNote.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFCA5A5), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.edit_note_rounded,
                size: 20,
                color: AppColors.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Perbaikan Data & Pengajuan Ulang Verifikasi',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF991B1B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            note.isNotEmpty
                ? 'Catatan Admin: "$note"\nPerbarui data di bawah dan unggah ulang foto dokumen pada langkah berikutnya.'
                : 'Silakan periksa kembali data diri, alamat domisili sesuai KTP, keahlian, serta unggah ulang foto dokumen verifikasi pada langkah berikutnya.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF7F1D1D),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgramBanner() {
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
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFFE3F0FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.handyman_rounded,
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
                  'PROGRAM RESMI MITRA',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Gabung Mitra Teknisi AcPair',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Dapatkan akses langsung pesanan cuci & perbaikan AC perumahan hingga komersial dengan bagi hasil terbaik.',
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

  Widget _buildIdentitySection({
    required bool isNameFilled,
    required bool isPhoneFilled,
    required bool isEmailFilled,
    required bool isDomisiliFilled,
    required int pinLength,
    required bool isPinComplete,
  }) {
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
          // Section Header
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: Color(0xFFE3F0FF),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '1',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0066B2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Data Identitas & Kontak',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.badgeRedBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Wajib Diisi',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.badgeRedText,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Nama Lengkap
          Row(
            children: [
              Expanded(
                child: Text(
                  'Nama Lengkap',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
              if (isNameFilled)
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
              color: _isNameFocused ? Colors.white : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isNameFocused
                    ? AppColors.primary
                    : isNameFilled
                        ? const Color(0xFF10B981).withValues(alpha: 0.45)
                        : const Color(0xFFE2E8F0).withValues(alpha: 0.8),
                width: _isNameFocused ? 1.8 : 1.2,
              ),
              boxShadow: _isNameFocused
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.12),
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
                  onTap: () => _nameFocusNode.requestFocus(),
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
                          Icons.person_outline_rounded,
                          size: 21,
                          color: isNameFilled && !_isNameFocused
                              ? const Color(0xFF10B981)
                              : _isNameFocused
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
                    controller: _nameController,
                    focusNode: _nameFocusNode,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    onSubmitted: (_) {
                      FocusScope.of(context).requestFocus(_phoneFocusNode);
                    },
                    onChanged: (_) => setState(() {}),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Masukkan nama lengkap Anda',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF94A3B8),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 15,
                      ),
                      border: InputBorder.none,
                      suffixIcon: _nameController.text.isNotEmpty
                          ? IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(
                                Icons.cancel_rounded,
                                size: 18,
                                color: AppColors.textLight,
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _nameController.clear();
                                });
                              },
                            )
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Nama ini akan tercantum di profil kartu kerja dan sertifikat garansi servis.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF64748B),
            ),
          ),

          const SizedBox(height: 18),

          // Nomor WhatsApp Aktif
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Nomor WhatsApp Aktif',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFFBBF7D0),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Verifikasi Cepat',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.badgeGreenText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: _isPhoneFocused ? Colors.white : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isPhoneFocused
                    ? AppColors.primary
                    : isPhoneFilled
                        ? const Color(0xFF10B981).withValues(alpha: 0.45)
                        : const Color(0xFFE2E8F0).withValues(alpha: 0.8),
                width: _isPhoneFocused ? 1.8 : 1.2,
              ),
              boxShadow: _isPhoneFocused
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.12),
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
                        child: _RegisterPhoneBubbleIcon(
                          color: isPhoneFilled && !_isPhoneFocused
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
                        '+62',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15.5,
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
                    onSubmitted: (_) {
                      FocusScope.of(context).requestFocus(_emailFocusNode);
                    },
                    onChanged: (_) => setState(() {}),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Masukkan nomor WhatsApp aktif',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF94A3B8),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 15,
                      ),
                      border: InputBorder.none,
                      suffixIcon: _phoneController.text.isNotEmpty
                          ? IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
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
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 13.5,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Nomor WhatsApp ini digunakan untuk komunikasi order & login aplikasi.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Email Aktif (OTP Verification)
          Row(
            children: [
              Expanded(
                child: Text(
                  'Email Aktif',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
              if (isEmailFilled)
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
              color: _isEmailFocused ? Colors.white : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isEmailFocused
                    ? AppColors.primary
                    : isEmailFilled
                        ? const Color(0xFF10B981).withValues(alpha: 0.45)
                        : const Color(0xFFE2E8F0).withValues(alpha: 0.8),
                width: _isEmailFocused ? 1.8 : 1.2,
              ),
              boxShadow: _isEmailFocused
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.12),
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
                  onTap: () => _emailFocusNode.requestFocus(),
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: 16,
                      right: 12,
                      top: 14,
                      bottom: 14,
                    ),
                    child: Icon(
                      Icons.email_outlined,
                      size: 21,
                      color: isEmailFilled && !_isEmailFocused
                          ? const Color(0xFF10B981)
                          : _isEmailFocused
                              ? AppColors.primary
                              : const Color(0xFF1E293B),
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _emailController,
                    focusNode: _emailFocusNode,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) {
                      FocusScope.of(context).requestFocus(_domisiliFocusNode);
                    },
                    onChanged: (_) => setState(() {}),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText: 'contoh@email.com',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF94A3B8),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 15,
                      ),
                      border: InputBorder.none,
                      suffixIcon: _emailController.text.isNotEmpty
                          ? IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(
                                Icons.cancel_rounded,
                                size: 18,
                                color: AppColors.textLight,
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _emailController.clear();
                                });
                              },
                            )
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.mark_email_read_outlined,
                  size: 13.5,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Kode OTP 6-digit akan dikirimkan ke email ini pada langkah berikutnya.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Alamat Domisili (Sesuai KTP) - Input Manual
          Row(
            children: [
              Expanded(
                child: Text(
                  'Alamat Domisili (Sesuai KTP)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
              if (isDomisiliFilled)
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
              color:
                  _isDomisiliFocused ? Colors.white : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isDomisiliFocused
                    ? AppColors.primary
                    : isDomisiliFilled
                        ? const Color(0xFF10B981).withValues(alpha: 0.45)
                        : const Color(0xFFE2E8F0).withValues(alpha: 0.8),
                width: _isDomisiliFocused ? 1.8 : 1.2,
              ),
              boxShadow: _isDomisiliFocused
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _domisiliFocusNode.requestFocus(),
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
                          Icons.home_work_outlined,
                          size: 21,
                          color: isDomisiliFilled && !_isDomisiliFocused
                              ? const Color(0xFF10B981)
                              : _isDomisiliFocused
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
                    controller: _domisiliController,
                    focusNode: _domisiliFocusNode,
                    enabled: true,
                    readOnly: false,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    minLines: 1,
                    maxLines: 3,
                    onSubmitted: (_) {
                      FocusScope.of(context).requestFocus(_pinFocusNode);
                    },
                    onChanged: (value) {
                      _state.updateDomisiliKota(value.trim());
                      setState(() {});
                    },
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Masukkan alamat domisili lengkap sesuai KTP',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF94A3B8),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 15,
                      ),
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tuliskan alamat domisili beserta kota/kabupaten sesuai yang tertera pada KTP Anda.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF64748B),
            ),
          ),

          const SizedBox(height: 18),

          // PIN Keamanan 6 Digit + 6-Dot Visual Progress Indicator
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'PIN Keamanan (6 Digit)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(6, (index) {
                  final bool isFilled = index < pinLength;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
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
            ],
          ),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: _isPinFocused ? Colors.white : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isPinFocused
                    ? AppColors.primary
                    : isPinComplete
                        ? const Color(0xFF10B981).withValues(alpha: 0.5)
                        : const Color(0xFFE2E8F0).withValues(alpha: 0.8),
                width: _isPinFocused ? 1.8 : 1.2,
              ),
              boxShadow: _isPinFocused
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.12),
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
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (val) {
                      if (val.trim().length == 6) {
                        HapticFeedback.lightImpact();
                      }
                      setState(() {});
                    },
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: _obscurePin ? 5.0 : 2.0,
                      color: const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: 'Buat 6 angka PIN keamanan',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF94A3B8),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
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
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 15,
                      ),
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'PIN 6 digit digunakan untuk masuk ke aplikasi AcPair Teknisi.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecializationSection() {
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
          // Section Header
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: Color(0xFFE3F0FF),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '2',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0066B2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Spesialisasi & Pengalaman HVAC',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Keahlian Teknis Dikuasai
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Keahlian Teknis Dikuasai',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Bisa pilih lebih dari 1',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          _buildSkillTile(
            title: 'Cuci AC Inverter',
            icon: Icons.wind_power_rounded,
          ),
          const SizedBox(height: 10),
          _buildSkillTile(
            title: 'Flaring & Las Pipa',
            icon: Icons.plumbing_rounded,
          ),
          const SizedBox(height: 10),
          _buildSkillTile(
            title: 'Isi Freon R32 / R410A',
            icon: Icons.propane_tank_rounded,
          ),
          const SizedBox(height: 10),
          _buildSkillTile(
            title: 'Bongkar Pasang Split / Cassette',
            icon: Icons.home_repair_service_rounded,
          ),

          const SizedBox(height: 22),

          // Pengalaman Kerja Servis AC
          Text(
            'Pengalaman Kerja Servis AC',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 10),

          // 2x2 Grid of experience choices
          Row(
            children: [
              Expanded(child: _buildExperienceOption('< 1 Tahun')),
              const SizedBox(width: 10),
              Expanded(child: _buildExperienceOption('1 - 3 Tahun')),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _buildExperienceOption('3 - 5 Tahun')),
              const SizedBox(width: 10),
              Expanded(child: _buildExperienceOption('> 5 Thn (Senior)')),
            ],
          ),

          const SizedBox(height: 22),

          // Kepemilikan Alat Mandiri
          Text(
            'Kepemilikan Alat Mandiri',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 10),

          _buildToolTile(
            title: 'Manifold Gauge & Pompa Vakum',
            subtitle: 'Standar instalasi pipa AC inverter',
            showCheckIcon: true,
          ),
          const SizedBox(height: 10),
          _buildToolTile(
            title: 'Jet Cleaner AC & Terpal Plastik',
            subtitle: 'Unit pencucian indoor & outdoor',
            showCheckIcon: true,
          ),
          const SizedBox(height: 10),
          _buildToolTile(
            title: 'Tang Ampere & Las Torch Portable',
            subtitle: 'Pengukuran beban arus & perbaikan kebocoran',
            optionalBadge: 'Opsional',
          ),
        ],
      ),
    );
  }

  Widget _buildSkillTile({required String title, required IconData icon}) {
    final bool isSelected = _state.data.skills.contains(title);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _state.toggleSkill(title);
          });
        },
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFF0F7FF)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? AppColors.primary
                  : const Color(0xFFE2E8F0),
              width: isSelected ? 1.6 : 1.1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFFDCEEFF)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: isSelected
                      ? AppColors.primary
                      : const Color(0xFF475569),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? const Color(0xFF0B2D5C)
                        : const Color(0xFF0F172A),
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primary
                        : const Color(0xFFCBD5E1),
                    width: 1.5,
                  ),
                ),
                child: isSelected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExperienceOption(String label) {
    final bool isSelected = _state.data.experience == label;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _state.setExperience(label);
          });
        },
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFF0F7FF)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? AppColors.primary
                  : const Color(0xFFE2E8F0),
              width: isSelected ? 1.6 : 1.1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected
                        ? const Color(0xFF005BB5)
                        : const Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primary
                        : const Color(0xFFCBD5E1),
                    width: 2,
                  ),
                ),
                child: isSelected
                    ? Center(
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToolTile({
    required String title,
    required String subtitle,
    bool showCheckIcon = false,
    String? optionalBadge,
  }) {
    final bool isSelected = _state.data.tools.contains(title);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _state.toggleTool(title);
          });
        },
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFF5F9FF)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.65)
                  : const Color(0xFFE2E8F0),
              width: isSelected ? 1.4 : 1.1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primary
                        : const Color(0xFFCBD5E1),
                    width: 1.5,
                  ),
                ),
                child: isSelected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              if (showCheckIcon && isSelected) ...[
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 20,
                ),
              ] else if (optionalBadge != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    optionalBadge,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.badgeGrayText,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RegisterPhoneBubbleIcon extends StatelessWidget {
  final Color color;
  final double size;

  const _RegisterPhoneBubbleIcon({
    required this.color,
    this.size = 21,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RegisterPhoneBubblePainter(color: color),
      ),
    );
  }
}

class _RegisterPhoneBubblePainter extends CustomPainter {
  final Color color;

  const _RegisterPhoneBubblePainter({required this.color});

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

    final Path bubblePath = Path();
    final Rect circleRect = Rect.fromCircle(
      center: Offset(w * 0.52, h * 0.48),
      radius: w * 0.41,
    );
    bubblePath.addArc(circleRect, 2.55, 5.38);
    bubblePath.lineTo(w * 0.13, h * 0.87);
    bubblePath.lineTo(w * 0.30, h * 0.81);
    canvas.drawPath(bubblePath, strokePaint);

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
  bool shouldRepaint(covariant _RegisterPhoneBubblePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
