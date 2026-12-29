import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../main.dart';
import '../models/order_data.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../widgets/dashed_container.dart';
import 'login_screen.dart';
import 'technician_home_screen.dart';
import 'work_activity_screen.dart';

class TechnicianProfileScreen extends StatefulWidget {
  const TechnicianProfileScreen({super.key});

  @override
  State<TechnicianProfileScreen> createState() =>
      _TechnicianProfileScreenState();
}

class _TechnicianProfileScreenState extends State<TechnicianProfileScreen> {
  final OrderState _orderState = OrderState();
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _isScrolled = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _initAndFetchProfile();
  }

  void _handleScroll() {
    if (!mounted || !_scrollController.hasClients) return;
    final bool scrolledNow = _scrollController.offset > 6;
    if (scrolledNow != _isScrolled) {
      setState(() {
        _isScrolled = scrolledNow;
      });
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initAndFetchProfile() async {
    final session = await ApiService.getSavedSession();
    if (mounted && session != null) {
      final dynamic rawRating = session['rating_rata'];
      final double ratingRata = rawRating is num
          ? rawRating.toDouble()
          : double.tryParse('${rawRating ?? 0}') ?? 0.0;

      _orderState.updateTechnicianSession(
        id: (session['id'] is int)
            ? session['id'] as int
            : int.tryParse('${session['id'] ?? 0}') ?? 0,
        name: (session['nama'] ?? 'Teknisi').toString(),
        phone: (session['no_telepon'] ?? '').toString(),
        statusVerifikasi:
            (session['status_verifikasi'] ?? 'disetujui').toString(),
        statusKetersediaan:
            (session['status_ketersediaan'] ?? 'offline').toString(),
        domisiliKota: (session['domisili_kota'] ?? '').toString(),
        kompetensi: (session['kompetensi'] ?? '').toString(),
        ratingRata: ratingRata,
      );
    }

    await _fetchProfileData(showLoading: true);
  }

  Future<void> _fetchProfileData({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final int? teknisiId =
        _orderState.technician.id > 0 ? _orderState.technician.id : null;
    final results = await Future.wait([
      ApiService.getTechnicianProfile(teknisiId: teknisiId),
      ApiService.getDashboard(teknisiId: teknisiId),
      ApiService.getTechnicianRating(teknisiId: teknisiId),
    ]);

    if (!mounted) return;

    final profileRes = results[0];
    final dashRes = results[1];
    final ratingRes = results[2];

    if (profileRes.success && profileRes.data != null) {
      final p = profileRes.data!;
      _orderState.updateTechnicianSession(
        id: (p['id'] is int)
            ? p['id'] as int
            : int.tryParse('${p['id'] ?? 0}') ?? _orderState.technician.id,
        name: (p['nama'] ?? _orderState.technician.name).toString(),
        phone: (p['no_telepon'] ?? _orderState.technician.phone).toString(),
        statusVerifikasi:
            (p['status_verifikasi'] ?? _orderState.technician.statusVerifikasi)
                .toString(),
        statusKetersediaan: (p['status_ketersediaan'] ??
                _orderState.technician.statusKetersediaan)
            .toString(),
        domisiliKota: (p['domisili_kota'] ?? '').toString(),
        kompetensi: (p['kompetensi'] ?? '').toString(),
        ratingRata: (p['rating_rata'] is num)
            ? (p['rating_rata'] as num).toDouble()
            : double.tryParse('${p['rating_rata'] ?? ''}'),
      );
    }
    if (dashRes.success && dashRes.data != null) {
      _orderState.applyDashboardData(dashRes.data!);
    }
    if (ratingRes.success && ratingRes.data != null) {
      _orderState.applyHistoryAndRatingData(ratingData: ratingRes.data);
    }

    if (profileRes.success || dashRes.success || ratingRes.success) {
      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = dashRes.message;
      });
    }
  }

  void _showLogoutDialog(BuildContext context) {
    HapticFeedback.lightImpact();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFFECACA),
                  width: 1.5,
                ),
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: Color(0xFFDC2626),
                size: 26,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Keluar dari Akun?',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Anda harus login kembali untuk menerima dan memproses pesanan servis pelanggan.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF64748B),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF475569),
                        side: const BorderSide(
                          color: Color(0xFFCBD5E1),
                          width: 1.2,
                        ),
                        backgroundColor: const Color(0xFFF8FAFC),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'Batal',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.pop(ctx);

                        final session = await ApiService.getSavedSession();
                        final int resolvedId = _orderState.technician.id > 0
                            ? _orderState.technician.id
                            : ((session?['id'] is int)
                                ? session!['id'] as int
                                : int.tryParse('${session?['id'] ?? 0}') ?? 0);

                        try {
                          await ApiService.logout(
                            teknisiId: resolvedId > 0 ? resolvedId : null,
                          );
                        } finally {
                          if (context.mounted) {
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(
                                builder: (_) => const LoginScreen(),
                              ),
                              (route) => false,
                            );
                          } else {
                            appNavigatorKey.currentState?.pushAndRemoveUntil(
                              MaterialPageRoute(
                                builder: (_) => const LoginScreen(),
                              ),
                              (route) => false,
                            );
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.error,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'Ya, Keluar',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _orderState,
      builder: (context, _) {
        final bool isOnline = _orderState.technician.isOnline;

        return Scaffold(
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
              bottom: false,
              child: Column(
                children: [
                  // 1. Sticky Top Bar Mengikuti Scroll
                  _buildStickyTopBar(isOnline: isOnline),

                  // 2. Scrollable Content
                  Expanded(
                    child: RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _fetchProfileData(showLoading: false),
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Column(
                              children: [
                                if (_isLoading) ...[
                                  Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const LinearProgressIndicator(
                                      color: AppColors.primary,
                                      backgroundColor: Color(0xFFDCEEFF),
                                      minHeight: 4,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                ] else if (_errorMessage != null) ...[
                                  _buildErrorBanner(_errorMessage!),
                                  const SizedBox(height: 14),
                                ],

                                // Profile Header Card (Data Asli API)
                                _buildProfileHeaderCard(),

                                const SizedBox(height: 14),

                                // Stats Row (Rating, Dalam Proses, Selesai)
                                _buildStatsRow(),

                                const SizedBox(height: 18),

                                // Card 1: Kompetensi Layanan (Data Asli API)
                                _buildCompetenciesCard(),

                                const SizedBox(height: 18),

                                // Card 2: Informasi Pribadi & Akun (Data Asli API)
                                _buildPersonalInformationCard(),

                                const SizedBox(height: 18),

                                // Card 3: Pengaturan & Bantuan Mitra
                                _buildAccountMenuCard(),

                                const SizedBox(height: 24),

                                // Button: Keluar dari Akun
                                SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _showLogoutDialog(context),
                                    icon: const Icon(
                                      Icons.logout_rounded,
                                      size: 19,
                                      color: Color(0xFFDC2626),
                                    ),
                                    label: Text(
                                      'Keluar dari Akun',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFFDC2626),
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(
                                        color: Color(0xFFFCA5A5),
                                        width: 1.3,
                                      ),
                                      backgroundColor:
                                          const Color(0xFFFEF2F2),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(16),
                                      ),
                                    ),
                                  ),
                                ),

                                const SizedBox(height: 18),

                                // Version & Credits
                                Center(
                                  child: Column(
                                    children: [
                                      Text(
                                        'AcPair Mitra • Versi 1.0.0',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF94A3B8),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '© 2026 AcPair',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 10,
                                          color: const Color(0xFFCBD5E1),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 24),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: _buildBottomNav(context),
        );
      },
    );
  }

  Widget _buildStickyTopBar({required bool isOnline}) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(
              alpha: _isScrolled ? 0.08 : 0.03,
            ),
            blurRadius: _isScrolled ? 18 : 8,
            offset: Offset(0, _isScrolled ? 6 : 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F7FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFFDCEEFF),
                          width: 1.2,
                        ),
                      ),
                      child: Image.asset(
                        'assets/images/acpair_teknisi.png',
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.ac_unit_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AcPair Teknisi',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            'Profil Teknisi',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isOnline
                            ? const Color(0xFFDCFCE7)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isOnline
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isOnline
                                  ? AppColors.success
                                  : const Color(0xFF94A3B8),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isOnline ? 'Online' : 'Offline',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isOnline
                                  ? AppColors.badgeGreenText
                                  : const Color(0xFF64748B),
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
          Container(
            height: 3,
            width: double.infinity,
            color: isOnline ? const Color(0xFF10B981) : AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF991B1B),
              ),
            ),
          ),
          TextButton(
            onPressed: () => _fetchProfileData(showLoading: true),
            child: const Text('Muat Ulang'),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileHeaderCard() {
    final tech = _orderState.technician;
    final bool isOnline = tech.isOnline;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // 1. Avatar with Initials & Status Badge
          Stack(
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF0B63B8),
                  border: Border.all(
                    color: const Color(0xFF0B63B8),
                    width: 2.5,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x260B63B8),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    tech.initials,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(4.5),
                  decoration: BoxDecoration(
                    color: isOnline
                        ? AppColors.success
                        : const Color(0xFF64748B),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Icon(
                    isOnline ? Icons.check_rounded : Icons.pause_rounded,
                    size: 11,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(width: 14),

          // 2. Technician Name, ID/City, Status & Edit Pill
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        tech.name,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => _showEditProfileSheet(context),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFDBEAFE),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.edit_rounded,
                              size: 12,
                              color: Color(0xFF0077C8),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Edit',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0077C8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  tech.domisiliKota.isNotEmpty
                      ? 'ID #${tech.id}  •  ${tech.domisiliKota}'
                      : 'ID Teknisi: #${tech.id}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isOnline
                        ? AppColors.badgeGreenBg
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isOnline
                          ? const Color(0xFF86EFAC)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        size: 13,
                        color: isOnline
                            ? AppColors.badgeGreenText
                            : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isOnline
                            ? 'Status: Aktif (Online)'
                            : 'Status: Istirahat (Offline)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: isOnline
                              ? AppColors.badgeGreenText
                              : const Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow() {
    final tech = _orderState.technician;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildMetricTile(
              icon: Icons.star_rounded,
              iconColor: const Color(0xFFD97706),
              iconBgColor: const Color(0xFFFEF3C7),
              title: tech.formattedRating,
              subtitle: 'Rating Rata',
            ),
          ),
          Container(width: 1, height: 36, color: const Color(0xFFE2E8F0)),
          Expanded(
            child: _buildMetricTile(
              icon: Icons.sync_rounded,
              iconColor: const Color(0xFF0077C8),
              iconBgColor: const Color(0xFFEFF6FF),
              title: '${_orderState.jumlahProses}',
              subtitle: 'Dalam Proses',
            ),
          ),
          Container(width: 1, height: 36, color: const Color(0xFFE2E8F0)),
          Expanded(
            child: _buildMetricTile(
              icon: Icons.task_alt_rounded,
              iconColor: const Color(0xFF16A34A),
              iconBgColor: const Color(0xFFDCFCE7),
              title: '${_orderState.jumlahSelesai}',
              subtitle: 'Selesai',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconBgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 16),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompetenciesCard() {
    final List<String> skills = _orderState.technician.kompetensiList;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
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
                  color: const Color(0xFFE3F0FF),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.military_tech_outlined,
                  size: 20,
                  color: Color(0xFF0066B2),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  'Kompetensi Layanan',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (skills.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F0FF),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${skills.length}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF005BB5),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (skills.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Text(
                'Belum ada data kompetensi terdaftar.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF64748B),
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: skills
                  .map(
                    (skill) => _buildSkillChip(
                      skill,
                      Icons.ac_unit_rounded,
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildSkillChip(String label, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBAE6FD)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: const Color(0xFF0066B2)),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0369A1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalInformationCard() {
    final tech = _orderState.technician;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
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
                  color: const Color(0xFFE3F0FF),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.contact_mail_outlined,
                  size: 19,
                  color: Color(0xFF0066B2),
                ),
              ),
              const SizedBox(width: 11),
              Text(
                'Informasi Pribadi & Akun',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildInfoRow(
            icon: Icons.person_outline_rounded,
            label: 'Nama Lengkap',
            value: tech.name.isNotEmpty ? tech.name : '-',
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          _buildInfoRow(
            icon: Icons.verified_user_outlined,
            label: 'Status Verifikasi Akun',
            value: tech.verificationStatusLabel,
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          _buildInfoRow(
            icon: Icons.phone_outlined,
            label: 'Nomor Telepon / WhatsApp',
            value: tech.phone.isNotEmpty ? tech.phone : '-',
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          _buildInfoRow(
            icon: Icons.home_work_outlined,
            label: 'Alamat Domisili (Sesuai KTP)',
            value: tech.domisiliKota.isNotEmpty ? tech.domisiliKota : '-',
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          _buildInfoRow(
            icon: Icons.star_outline_rounded,
            label: 'Rating & Ulasan Pelanggan',
            value: tech.reviewsCount > 0
                ? '${tech.formattedRating} / 5.0 (${tech.reviewsCount} ulasan)'
                : '${tech.formattedRating} / 5.0',
          ),
        ],
      ),
    );
  }

  void _showFeatureInfoSnackBar(String message, {bool isError = false, bool isSuccess = false}) {
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : (isSuccess
                      ? Icons.check_circle_outline_rounded
                      : Icons.info_outline_rounded),
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: isError
            ? AppColors.error
            : (isSuccess ? AppColors.success : AppColors.primary),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showEditProfileSheet(BuildContext context) async {
    HapticFeedback.selectionClick();
    final savedDocs = await ApiService.getSavedProfileDocuments(
      teknisiId: _orderState.technician.id > 0
          ? _orderState.technician.id
          : null,
    );
    if (!context.mounted) return;

    final String? successMessage = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditProfileBottomSheet(
        orderState: _orderState,
        initialKtpName: savedDocs['ktp_name'] ?? '',
        initialKtpPath: savedDocs['ktp_path'] ?? '',
        initialCertName: savedDocs['cert_name'] ?? '',
        initialCertPath: savedDocs['cert_path'] ?? '',
      ),
    );

    if (successMessage != null && mounted) {
      setState(() {});
      _showFeatureInfoSnackBar(successMessage, isSuccess: true);
      await _fetchProfileData(showLoading: false);
    }
  }

  Future<void> _showChangePinSheet(BuildContext context) async {
    HapticFeedback.selectionClick();
    final String? successMessage = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChangePinBottomSheet(
        teknisiId: _orderState.technician.id,
      ),
    );

    if (successMessage != null && mounted) {
      _showFeatureInfoSnackBar(successMessage, isSuccess: true);
    }
  }

  Widget _buildAccountMenuCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'PENGATURAN & BANTUAN MITRA',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF64748B),
              letterSpacing: 0.8,
            ),
          ),
        ),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x060F172A),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              _buildMenuActionRow(
                icon: Icons.edit_note_rounded,
                iconColor: const Color(0xFF0077C8),
                iconBgColor: const Color(0xFFEFF6FF),
                title: 'Perbarui Data & Dokumen Profil',
                subtitle:
                    'Perbarui identitas, kota domisili, keahlian & dokumen e-KTP',
                onTap: () => _showEditProfileSheet(context),
              ),
              const Divider(
                height: 1,
                thickness: 1,
                color: Color(0xFFF1F5F9),
                indent: 58,
                endIndent: 14,
              ),
              _buildMenuActionRow(
                icon: Icons.lock_reset_rounded,
                iconColor: const Color(0xFF475569),
                iconBgColor: const Color(0xFFF1F5F9),
                title: 'Ubah PIN Keamanan',
                subtitle:
                    'Perbarui 6 digit PIN keamanan untuk login akun teknisi',
                onTap: () => _showChangePinSheet(context),
              ),
              const Divider(
                height: 1,
                thickness: 1,
                color: Color(0xFFF1F5F9),
                indent: 58,
                endIndent: 14,
              ),
              _buildMenuActionRow(
                icon: Icons.support_agent_rounded,
                iconColor: const Color(0xFF25D366),
                iconBgColor: const Color(0xFFDCFCE7),
                title: 'Pusat Bantuan & Dispatcher AcPair',
                subtitle: 'Bantuan kendala pesanan atau verifikasi akun',
                onTap: () => _showFeatureInfoSnackBar(
                  'Pusat Bantuan Mitra AcPair siap melayani melalui WhatsApp Koordinator Operasional.',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMenuActionRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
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
                      fontSize: 11,
                      color: const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF94A3B8),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Icon(icon, size: 18, color: const Color(0xFF0066B2)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBottomNav(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildNavItem(
                    icon: Icons.home_outlined,
                    label: 'Beranda',
                    isSelected: false,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TechnicianHomeScreen(),
                        ),
                      );
                    },
                  ),
                  _buildNavItem(
                    icon: Icons.assignment_outlined,
                    label: 'Aktivitas',
                    isSelected: false,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WorkActivityScreen(),
                        ),
                      );
                    },
                  ),
                  _buildNavItem(
                    icon: Icons.person_rounded,
                    label: 'Profil',
                    isSelected: true,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE3F0FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: isSelected
                  ? const Color(0xFF0066B2)
                  : const Color(0xFF64748B),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? const Color(0xFF0066B2)
                    : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// MODAL SHEET 1: PERBARUI DATA & DOKUMEN PROFIL (UI/UX PRO MAX)
// ============================================================================
class _EditProfileBottomSheet extends StatefulWidget {
  final OrderState orderState;
  final String initialKtpName;
  final String initialKtpPath;
  final String initialCertName;
  final String initialCertPath;

  const _EditProfileBottomSheet({
    required this.orderState,
    required this.initialKtpName,
    required this.initialKtpPath,
    required this.initialCertName,
    required this.initialCertPath,
  });

  @override
  State<_EditProfileBottomSheet> createState() =>
      _EditProfileBottomSheetState();
}

class _EditProfileBottomSheetState extends State<_EditProfileBottomSheet> {
  final ImagePicker _picker = ImagePicker();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _domisiliController;
  final FocusNode _nameFocusNode = FocusNode();
  final FocusNode _phoneFocusNode = FocusNode();
  final FocusNode _domisiliFocusNode = FocusNode();

  bool _isNameFocused = false;
  bool _isPhoneFocused = false;
  bool _isDomisiliFocused = false;
  bool _isSaving = false;
  String? _errorText;

  static const List<String> _defaultSkillOptions = <String>[
    'Cuci & Pembersihan AC',
    'Tambah / Isi Freon',
    'Bongkar Pasang Unit AC',
    'Perbaikan & Ganti Sparepart',
  ];

  late final List<String> _allSkillOptions;
  late final Set<String> _selectedSkills;

  String _ktpName = '';
  String _ktpPath = '';
  String _certName = '';
  String _certPath = '';

  @override
  void initState() {
    super.initState();
    final tech = widget.orderState.technician;
    _nameController = TextEditingController(text: tech.name);
    _phoneController = TextEditingController(text: tech.phone);
    _domisiliController = TextEditingController(text: tech.domisiliKota);

    final List<String> existingSkills = tech.kompetensiList;
    _selectedSkills = <String>{...existingSkills};
    final Set<String> mergedOptions = <String>{
      ..._defaultSkillOptions,
      ...existingSkills,
    };
    _allSkillOptions = mergedOptions.toList();

    _ktpName = widget.initialKtpName;
    _ktpPath = widget.initialKtpPath;
    _certName = widget.initialCertName;
    _certPath = widget.initialCertPath;

    _nameFocusNode.addListener(_onFocusChange);
    _phoneFocusNode.addListener(_onFocusChange);
    _domisiliFocusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (!mounted) return;
    setState(() {
      _isNameFocused = _nameFocusNode.hasFocus;
      _isPhoneFocused = _phoneFocusNode.hasFocus;
      _isDomisiliFocused = _domisiliFocusNode.hasFocus;
    });
  }

  @override
  void dispose() {
    _nameFocusNode.removeListener(_onFocusChange);
    _phoneFocusNode.removeListener(_onFocusChange);
    _domisiliFocusNode.removeListener(_onFocusChange);
    _nameFocusNode.dispose();
    _phoneFocusNode.dispose();
    _domisiliFocusNode.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _domisiliController.dispose();
    super.dispose();
  }

  Future<void> _pickDocument({required bool isKtp}) async {
    HapticFeedback.selectionClick();
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isKtp
                    ? 'Pilih Sumber Foto e-KTP'
                    : 'Pilih Sumber Dokumen Sertifikat',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                tileColor: const Color(0xFFF8FAFC),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F0FF),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.camera_alt_outlined,
                    color: Color(0xFF0066B2),
                  ),
                ),
                title: Text(
                  'Ambil Foto dari Kamera',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              const SizedBox(height: 8),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                tileColor: const Color(0xFFF8FAFC),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F0FF),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.photo_library_outlined,
                    color: Color(0xFF0066B2),
                  ),
                ),
                title: Text(
                  'Pilih dari Galeri Perangkat',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return;
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null || !mounted) return;
      setState(() {
        if (isKtp) {
          _ktpName = file.name.isNotEmpty ? file.name : 'ektp_teknisi.jpg';
          _ktpPath = file.path;
        } else {
          _certName =
              file.name.isNotEmpty ? file.name : 'sertifikat_teknisi.jpg';
          _certPath = file.path;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorText = 'Gagal memuat gambar dari perangkat.';
      });
    }
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    HapticFeedback.lightImpact();

    final String name = _nameController.text.trim();
    final String phone = _phoneController.text.trim();
    final String domisili = _domisiliController.text.trim();

    if (name.isEmpty) {
      setState(() => _errorText = 'Nama lengkap tidak boleh kosong.');
      return;
    }
    if (ApiService.normalizePhone(phone).length < 10) {
      setState(
        () => _errorText = 'Nomor telepon / WhatsApp minimal 10 digit angka.',
      );
      return;
    }
    if (domisili.isEmpty) {
      setState(() => _errorText = 'Alamat domisili tidak boleh kosong.');
      return;
    }
    if (_selectedSkills.isEmpty) {
      setState(
        () => _errorText = 'Pilih minimal 1 kompetensi layanan teknisi.',
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final String kompetensiStr = _selectedSkills.join(', ');
      final result = await ApiService.updateTechnicianProfile(
        teknisiId: widget.orderState.technician.id > 0
            ? widget.orderState.technician.id
            : null,
        nama: name,
        noTelepon: phone,
        domisiliKota: domisili,
        kompetensi: kompetensiStr,
        dokumenVerifikasiPath: _ktpPath.isNotEmpty ? _ktpPath : null,
        dokumenVerifikasiName: _ktpName.isNotEmpty ? _ktpName : null,
        dokumenPendukungPath: _certPath.isNotEmpty ? _certPath : null,
        dokumenPendukungName: _certName.isNotEmpty ? _certName : null,
      );

      if (!mounted) return;
      if (result.success) {
        Navigator.pop(context, result.message);
      } else {
        setState(() {
          _errorText = result.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bool isNameFilled = _nameController.text.trim().length >= 3;
    final bool isPhoneFilled =
        ApiService.normalizePhone(_phoneController.text).length >= 10;
    final bool isDomisiliFilled = _domisiliController.text.trim().length >= 3;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 480,
            maxHeight: MediaQuery.of(context).size.height * 0.90,
          ),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag Handle + Sticky Modal Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 14),
                  child: Column(
                    children: [
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE3F0FF),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(
                              Icons.edit_note_rounded,
                              color: Color(0xFF0066B2),
                              size: 23,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Perbarui Data & Dokumen Profil',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF0F172A),
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                Text(
                                  'Perbarui identitas, keahlian & dokumen mitra',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 2,
                  width: double.infinity,
                  color: const Color(0xFFE2E8F0),
                ),

                // Scrollable Body
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_errorText != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: const Color(0xFFFECACA)),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: AppColors.error,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorText!,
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
                          const SizedBox(height: 16),
                        ],

                        // Section 1: Data Identitas & Kontak
                        Text(
                          '1. DATA IDENTITAS & KONTAK',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0066B2),
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 12),

                        _buildInputField(
                          label: 'Nama Lengkap (Sesuai e-KTP)',
                          controller: _nameController,
                          focusNode: _nameFocusNode,
                          isFocused: _isNameFocused,
                          isFilled: isNameFilled,
                          icon: Icons.badge_outlined,
                          hint: 'Masukkan nama lengkap Anda',
                          keyboardType: TextInputType.name,
                        ),
                        const SizedBox(height: 14),

                        _buildInputField(
                          label: 'Nomor Telepon / WhatsApp',
                          controller: _phoneController,
                          focusNode: _phoneFocusNode,
                          isFocused: _isPhoneFocused,
                          isFilled: isPhoneFilled,
                          icon: Icons.phone_outlined,
                          hint: '0812xxxxxxxx',
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9+\-\s]'),
                            ),
                            LengthLimitingTextInputFormatter(16),
                          ],
                        ),
                        const SizedBox(height: 14),

                        _buildInputField(
                          label: 'Alamat Domisili (Sesuai KTP)',
                          controller: _domisiliController,
                          focusNode: _domisiliFocusNode,
                          isFocused: _isDomisiliFocused,
                          isFilled: isDomisiliFilled,
                          icon: Icons.home_work_outlined,
                          hint: 'Contoh: Bandung',
                          keyboardType: TextInputType.streetAddress,
                        ),

                        const SizedBox(height: 20),

                        // Section 2: Kompetensi Layanan
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '2. KOMPETENSI LAYANAN',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0066B2),
                                letterSpacing: 0.6,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE3F0FF),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${_selectedSkills.length} Dipilih',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF005BB5),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _allSkillOptions.map((skill) {
                            final bool selected =
                                _selectedSkills.contains(skill);
                            return InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  if (selected) {
                                    _selectedSkills.remove(skill);
                                  } else {
                                    _selectedSkills.add(skill);
                                  }
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? const Color(0xFFE3F0FF)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected
                                        ? const Color(0xFF0066B2)
                                        : const Color(0xFFE2E8F0),
                                    width: selected ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      selected
                                          ? Icons.check_circle_rounded
                                          : Icons.circle_outlined,
                                      size: 16,
                                      color: selected
                                          ? const Color(0xFF0066B2)
                                          : const Color(0xFF94A3B8),
                                    ),
                                    const SizedBox(width: 7),
                                    Flexible(
                                      child: Text(
                                        skill,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12,
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: selected
                                              ? const Color(0xFF005BB5)
                                              : const Color(0xFF475569),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: 20),

                        // Section 3: Dokumen Verifikasi & Sertifikat
                        Text(
                          '3. DOKUMEN VERIFIKASI & SERTIFIKAT',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0066B2),
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 10),

                        _buildDocumentPickerTile(
                          icon: Icons.badge_outlined,
                          title: 'Foto e-KTP Asli',
                          fileName: _ktpName,
                          defaultStatus: 'Terverifikasi oleh Admin AcPair',
                          onTap: () => _pickDocument(isKtp: true),
                        ),
                        const SizedBox(height: 10),
                        _buildDocumentPickerTile(
                          icon: Icons.workspace_premium_outlined,
                          title: 'Sertifikat Keahlian / Portofolio',
                          fileName: _certName,
                          defaultStatus:
                              'Ketuk untuk unggah atau perbarui dokumen',
                          onTap: () => _pickDocument(isKtp: false),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom Action Buttons
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: _isSaving
                                ? null
                                : () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF475569),
                              side: const BorderSide(
                                color: Color(0xFFCBD5E1),
                                width: 1.2,
                              ),
                              backgroundColor: const Color(0xFFF8FAFC),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              'Batal',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: _isSaving ? null : _handleSave,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_outlined, size: 18),
                            label: Text(
                              _isSaving ? 'Menyimpan...' : 'Simpan Perubahan',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0066B2),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInputField({
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    required bool isFocused,
    required bool isFilled,
    required IconData icon,
    required String hint,
    required TextInputType keyboardType,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 52,
          decoration: BoxDecoration(
            color: isFocused ? Colors.white : const Color(0xFFEEF3F9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isFocused
                  ? const Color(0xFF0066B2)
                  : (isFilled
                      ? const Color(0xFFCBD5E1)
                      : const Color(0xFFE2E8F0)),
              width: isFocused ? 1.8 : 1.2,
            ),
          ),
          child: Row(
            children: [
              const SizedBox(width: 12),
              Icon(
                icon,
                size: 20,
                color: isFocused
                    ? const Color(0xFF0066B2)
                    : const Color(0xFF475569),
              ),
              const SizedBox(width: 10),
              Container(
                width: 1,
                height: 22,
                color: const Color(0xFFCBD5E1),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  keyboardType: keyboardType,
                  inputFormatters: inputFormatters,
                  onChanged: (_) => setState(() {}),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    hintText: hint,
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ),
              if (isFilled)
                const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF10B981),
                    size: 18,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDocumentPickerTile({
    required IconData icon,
    required String title,
    required String fileName,
    required String defaultStatus,
    required VoidCallback onTap,
  }) {
    final bool hasFile = fileName.trim().isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: DashedContainer(
          color: hasFile ? const Color(0xFF86EFAC) : const Color(0xFFCBD5E1),
          strokeWidth: 1.2,
          dash: 5.0,
          gap: 4.0,
          borderRadius: 14,
          backgroundColor:
              hasFile ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: hasFile
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFE3F0FF),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  hasFile ? Icons.check_circle_outline_rounded : icon,
                  size: 20,
                  color: hasFile
                      ? const Color(0xFF059669)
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
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasFile ? 'File: $fileName' : defaultStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: hasFile
                            ? const Color(0xFF047857)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Text(
                  hasFile ? 'Ganti' : 'Unggah',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0066B2),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// MODAL SHEET 2: UBAH PIN KEAMANAN (UI/UX PRO MAX)
// ============================================================================
class _ChangePinBottomSheet extends StatefulWidget {
  final int teknisiId;

  const _ChangePinBottomSheet({required this.teknisiId});

  @override
  State<_ChangePinBottomSheet> createState() => _ChangePinBottomSheetState();
}

class _ChangePinBottomSheetState extends State<_ChangePinBottomSheet> {
  final TextEditingController _currentPinController = TextEditingController();
  final TextEditingController _newPinController = TextEditingController();
  final TextEditingController _confirmPinController = TextEditingController();

  final FocusNode _currentPinFocus = FocusNode();
  final FocusNode _newPinFocus = FocusNode();
  final FocusNode _confirmPinFocus = FocusNode();

  bool _isCurrentFocused = false;
  bool _isNewFocused = false;
  bool _isConfirmFocused = false;

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _currentPinFocus.addListener(_onFocusChange);
    _newPinFocus.addListener(_onFocusChange);
    _confirmPinFocus.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (!mounted) return;
    setState(() {
      _isCurrentFocused = _currentPinFocus.hasFocus;
      _isNewFocused = _newPinFocus.hasFocus;
      _isConfirmFocused = _confirmPinFocus.hasFocus;
    });
  }

  @override
  void dispose() {
    _currentPinFocus.removeListener(_onFocusChange);
    _newPinFocus.removeListener(_onFocusChange);
    _confirmPinFocus.removeListener(_onFocusChange);
    _currentPinFocus.dispose();
    _newPinFocus.dispose();
    _confirmPinFocus.dispose();
    _currentPinController.dispose();
    _newPinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  Future<void> _handleUpdatePin() async {
    if (_isSaving) return;
    HapticFeedback.lightImpact();

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final result = await ApiService.changeTechnicianPin(
        teknisiId: widget.teknisiId > 0 ? widget.teknisiId : null,
        currentPin: _currentPinController.text,
        newPin: _newPinController.text,
        confirmPin: _confirmPinController.text,
      );

      if (!mounted) return;
      if (result.success) {
        Navigator.pop(context, result.message);
      } else {
        setState(() {
          _errorText = result.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final int currentLen = _currentPinController.text.trim().length;
    final int newLen = _newPinController.text.trim().length;
    final int confirmLen = _confirmPinController.text.trim().length;
    final bool isMatch = newLen == 6 &&
        confirmLen == 6 &&
        _newPinController.text.trim() == _confirmPinController.text.trim();

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 480,
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag Handle + Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 14),
                  child: Column(
                    children: [
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE3F0FF),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(
                              Icons.lock_reset_rounded,
                              color: Color(0xFF0066B2),
                              size: 23,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ubah PIN Keamanan',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF0F172A),
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                Text(
                                  'Perbarui 6 digit PIN akses akun teknisi',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 2,
                  width: double.infinity,
                  color: const Color(0xFFE2E8F0),
                ),

                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_errorText != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: const Color(0xFFFECACA)),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: AppColors.error,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorText!,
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
                          const SizedBox(height: 16),
                        ],

                        _buildPinInputField(
                          label: 'PIN Saat Ini (6 Digit)',
                          controller: _currentPinController,
                          focusNode: _currentPinFocus,
                          isFocused: _isCurrentFocused,
                          obscureText: _obscureCurrent,
                          onToggleObscure: () => setState(
                            () => _obscureCurrent = !_obscureCurrent,
                          ),
                          icon: Icons.lock_outline_rounded,
                          pinLength: currentLen,
                        ),
                        const SizedBox(height: 14),

                        _buildPinInputField(
                          label: 'PIN Baru (6 Digit Angka)',
                          controller: _newPinController,
                          focusNode: _newPinFocus,
                          isFocused: _isNewFocused,
                          obscureText: _obscureNew,
                          onToggleObscure: () => setState(
                            () => _obscureNew = !_obscureNew,
                          ),
                          icon: Icons.vpn_key_outlined,
                          pinLength: newLen,
                        ),
                        const SizedBox(height: 14),

                        _buildPinInputField(
                          label: 'Konfirmasi PIN Baru',
                          controller: _confirmPinController,
                          focusNode: _confirmPinFocus,
                          isFocused: _isConfirmFocused,
                          obscureText: _obscureConfirm,
                          onToggleObscure: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                          icon: Icons.verified_user_outlined,
                          pinLength: confirmLen,
                          matchBadge: confirmLen > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isMatch
                                        ? const Color(0xFFDCFCE7)
                                        : const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    isMatch ? 'PIN Cocok' : 'Belum Cocok',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: isMatch
                                          ? const Color(0xFF047857)
                                          : const Color(0xFFB45309),
                                    ),
                                  ),
                                )
                              : null,
                        ),

                        const SizedBox(height: 16),

                        // Security Shield Callout Box
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.shield_outlined,
                                color: Color(0xFF16A34A),
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Gunakan kombinasi 6 angka yang tidak mudah ditebak dan jangan bagikan PIN kepada siapa pun termasuk pihak yang mengaku Admin.',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF166534),
                                    height: 1.4,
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

                // Bottom Action Buttons
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: _isSaving
                                ? null
                                : () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF475569),
                              side: const BorderSide(
                                color: Color(0xFFCBD5E1),
                                width: 1.2,
                              ),
                              backgroundColor: const Color(0xFFF8FAFC),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              'Batal',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: _isSaving ? null : _handleUpdatePin,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 18,
                                  ),
                            label: Text(
                              _isSaving ? 'Memproses...' : 'Perbarui PIN',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0066B2),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPinInputField({
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    required bool isFocused,
    required bool obscureText,
    required VoidCallback onToggleObscure,
    required IconData icon,
    required int pinLength,
    Widget? matchBadge,
  }) {
    final bool isComplete = pinLength == 6;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1E293B),
              ),
            ),
            if (matchBadge != null)
              matchBadge
            else
              Row(
                children: List.generate(6, (idx) {
                  final bool active = idx < pinLength;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.only(left: 4),
                    width: active ? 8 : 6,
                    height: active ? 8 : 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active
                          ? (isComplete
                              ? const Color(0xFF10B981)
                              : const Color(0xFF0066B2))
                          : const Color(0xFFCBD5E1),
                    ),
                  );
                }),
              ),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 52,
          decoration: BoxDecoration(
            color: isFocused ? Colors.white : const Color(0xFFEEF3F9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isFocused
                  ? const Color(0xFF0066B2)
                  : (isComplete
                      ? const Color(0xFF86EFAC)
                      : const Color(0xFFE2E8F0)),
              width: isFocused ? 1.8 : 1.2,
            ),
          ),
          child: Row(
            children: [
              const SizedBox(width: 12),
              Icon(
                icon,
                size: 20,
                color: isComplete
                    ? const Color(0xFF10B981)
                    : (isFocused
                        ? const Color(0xFF0066B2)
                        : const Color(0xFF475569)),
              ),
              const SizedBox(width: 10),
              Container(
                width: 1,
                height: 22,
                color: const Color(0xFFCBD5E1),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  obscureText: obscureText,
                  obscuringCharacter: '•',
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  onChanged: (_) => setState(() {}),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: obscureText ? 5.0 : 2.0,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    hintText: '6 digit PIN angka',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF94A3B8),
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: onToggleObscure,
                icon: Icon(
                  obscureText
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 19,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
