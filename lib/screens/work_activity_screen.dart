import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/order_data.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'order_detail_active_screen.dart';
import 'order_detail_incoming_screen.dart';
import 'service_execution_screen.dart';
import 'service_settlement_screen.dart';
import 'technician_home_screen.dart';
import 'technician_profile_screen.dart';

class WorkActivityScreen extends StatefulWidget {
  final int initialTab;
  const WorkActivityScreen({super.key, this.initialTab = 0});

  @override
  State<WorkActivityScreen> createState() => _WorkActivityScreenState();
}

class _WorkActivityScreenState extends State<WorkActivityScreen> {
  final OrderState _orderState = OrderState();
  final ScrollController _ordersScrollController = ScrollController();
  final ScrollController _historyScrollController = ScrollController();
  late int _selectedTab;
  int _historyFilterIndex = 0; // 0: Semua, 1: Selesai, 2: Dibatalkan
  bool _isLoading = false;
  bool _isScrolled = false;
  String? _errorMessage;
  final Set<int> _processingOrderIds = <int>{};

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _ordersScrollController.addListener(_handleScroll);
    _historyScrollController.addListener(_handleScroll);
    if (_selectedTab == 1) {
      _fetchHistoryAndRating(showLoading: true);
    } else {
      _fetchDashboard(showLoading: true);
    }
  }

  void _handleScroll() {
    if (!mounted) return;
    final ScrollController activeCtrl = _selectedTab == 0
        ? _ordersScrollController
        : _historyScrollController;
    final bool scrolledNow = activeCtrl.hasClients && activeCtrl.offset > 6;
    if (scrolledNow != _isScrolled) {
      setState(() {
        _isScrolled = scrolledNow;
      });
    }
  }

  @override
  void dispose() {
    _ordersScrollController.removeListener(_handleScroll);
    _historyScrollController.removeListener(_handleScroll);
    _ordersScrollController.dispose();
    _historyScrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchDashboard({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final int? teknisiId =
        _orderState.technician.id > 0 ? _orderState.technician.id : null;
    final results = await Future.wait([
      ApiService.getDashboard(teknisiId: teknisiId),
      ApiService.getAvailableOrders(teknisiId: teknisiId),
    ]);

    if (!mounted) return;

    final result = results[0];
    final availableRes = results[1];

    if (result.success && result.data != null) {
      _orderState.applyDashboardData(result.data!);
      if (availableRes.success && availableRes.data != null) {
        final dynamic rawOrders = availableRes.data!['orders'];
        if (rawOrders is List) {
          _orderState.applyAvailableOrders(rawOrders);
        }
      }
      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });
    } else if (availableRes.success && availableRes.data != null) {
      final dynamic rawOrders = availableRes.data!['orders'];
      if (rawOrders is List) {
        _orderState.applyAvailableOrders(rawOrders);
      }
      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = result.message;
      });
    }
  }

  Future<void> _fetchHistoryAndRating({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final int? teknisiId =
        _orderState.technician.id > 0 ? _orderState.technician.id : null;
    final results = await Future.wait([
      ApiService.getTechnicianOrders(teknisiId: teknisiId),
      ApiService.getTechnicianRating(teknisiId: teknisiId),
    ]);

    if (!mounted) return;

    final ordersRes = results[0];
    final ratingRes = results[1];

    if (ordersRes.success || ratingRes.success) {
      _orderState.applyHistoryAndRatingData(
        ordersRaw: ordersRes.success
            ? (ordersRes.data?['orders'] as List<dynamic>?)
            : null,
        ratingData: ratingRes.success ? ratingRes.data : null,
      );
      setState(() {
        _isLoading = false;
        _errorMessage = ordersRes.success ? null : ordersRes.message;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = ordersRes.message;
      });
    }
  }

  Future<void> _handleAdvanceOrderStatus(OrderModel order) async {
    final String? nextStatus = order.nextStatusValue;
    if (order.orderId <= 0 ||
        nextStatus == null ||
        _processingOrderIds.contains(order.orderId)) {
      return;
    }

    setState(() {
      _processingOrderIds.add(order.orderId);
    });

    try {
      final result = await ApiService.updateOrderStatus(
        orderId: order.orderId,
        status: nextStatus,
      );
      if (!mounted) return;

      if (result.success) {
        _showSnackBar(result.message, isError: false);
        await _fetchDashboard(showLoading: false);
        if (nextStatus == 'selesai' && mounted) {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ServiceSettlementScreen(order: order),
            ),
          );
          if (mounted) {
            await _fetchDashboard(showLoading: false);
          }
        }
      } else {
        _showSnackBar(result.message, isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _processingOrderIds.remove(order.orderId);
        });
      }
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _orderState,
      builder: (context, _) {
        final bool isOnline = _orderState.isOnline;
        final List<OrderModel> activeOrders = _orderState.pesananAktif
            .where((o) => o.belongsInActiveTab)
            .toList();
        final List<OrderModel> finishedHistory = _orderState.riwayatPesanan
            .where((o) => o.isFinishedForHistory)
            .toList();
        final int activeBadgeCount =
            (isOnline ? _orderState.pesananTersedia.length : 0) +
                activeOrders.length;
        final int historyBadgeCount = finishedHistory.length;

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
                  // 1. Sticky Top Bar with Tactile Segmented Tab Switcher
                  _buildStickyTopBar(
                    activeBadgeCount: activeBadgeCount,
                    historyBadgeCount: historyBadgeCount,
                  ),

                  // 2. Scrollable Tab Content
                  Expanded(
                    child: RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _selectedTab == 1
                          ? _fetchHistoryAndRating(showLoading: false)
                          : _fetchDashboard(showLoading: false),
                      child: _selectedTab == 0
                          ? _buildOrdersTab()
                          : _buildHistoryTab(),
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

  Widget _buildStickyTopBar({
    required int activeBadgeCount,
    required int historyBadgeCount,
  }) {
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
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0066B2),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFDCEEFF),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.14),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              _orderState.technician.initials,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Aktivitas Pekerjaan',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Tactile Segmented Tab Switcher
                    Container(
                      height: 46,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF3F9),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFE2E8F0).withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        children: [
                          // Tab 0: Pesanan
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _selectedTab = 0;
                                  _isScrolled =
                                      _ordersScrollController.hasClients &&
                                          _ordersScrollController.offset > 6;
                                });
                                _fetchDashboard(showLoading: false);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                decoration: BoxDecoration(
                                  color: _selectedTab == 0
                                      ? Colors.white
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(11),
                                  boxShadow: _selectedTab == 0
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF0F172A)
                                                .withValues(alpha: 0.06),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : const [],
                                ),
                                alignment: Alignment.center,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'Pesanan',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        fontWeight: _selectedTab == 0
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: _selectedTab == 0
                                            ? const Color(0xFF0066B2)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _selectedTab == 0
                                            ? const Color(0xFFE3F0FF)
                                            : const Color(0xFFE2E8F0),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '$activeBadgeCount',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: _selectedTab == 0
                                              ? const Color(0xFF005BB5)
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Tab 1: Riwayat
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _selectedTab = 1;
                                  _isScrolled =
                                      _historyScrollController.hasClients &&
                                          _historyScrollController.offset > 6;
                                });
                                _fetchHistoryAndRating(showLoading: true);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                decoration: BoxDecoration(
                                  color: _selectedTab == 1
                                      ? Colors.white
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(11),
                                  boxShadow: _selectedTab == 1
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF0F172A)
                                                .withValues(alpha: 0.06),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : const [],
                                ),
                                alignment: Alignment.center,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.history_rounded,
                                      size: 16,
                                      color: _selectedTab == 1
                                          ? const Color(0xFF0066B2)
                                          : const Color(0xFF64748B),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Riwayat',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        fontWeight: _selectedTab == 1
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: _selectedTab == 1
                                            ? const Color(0xFF0066B2)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _selectedTab == 1
                                            ? const Color(0xFFE3F0FF)
                                            : const Color(0xFFE2E8F0),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '$historyBadgeCount',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: _selectedTab == 1
                                              ? const Color(0xFF005BB5)
                                              : const Color(0xFF64748B),
                                        ),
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
          Container(
            height: 3,
            width: double.infinity,
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }

  // ===================== TAB 0: PESANAN =====================
  Widget _buildOrdersTab() {
    final bool isOnline = _orderState.isOnline;
    final bool isDeactivated = _orderState.isDeactivated;
    final List<OrderModel> availableOrders =
        (isOnline && !isDeactivated) ? _orderState.pesananTersedia : const <OrderModel>[];
    final List<OrderModel> activeOrders = _orderState.pesananAktif
        .where((o) => o.belongsInActiveTab)
        .toList();

    return ListView(
      controller: _ordersScrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isLoading) ...[
                  _buildLoadingCard(),
                  const SizedBox(height: 16),
                ] else if (_errorMessage != null) ...[
                  _buildErrorCard(_errorMessage!),
                  const SizedBox(height: 16),
                ],

                // Section 1: Pesanan Masuk (menunggu_teknisi)
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: isOnline
                            ? AppColors.primary
                            : const Color(0xFF94A3B8),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Pesanan Masuk',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isDeactivated
                            ? const Color(0xFFFEF2F2)
                            : (isOnline
                                ? const Color(0xFFE3F0FF)
                                : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isDeactivated
                            ? 'Akun Nonaktif'
                            : (isOnline
                                ? '${availableOrders.length} Baru'
                                : 'Mode Istirahat'),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: isDeactivated
                              ? AppColors.error
                              : (isOnline
                                  ? const Color(0xFF005BB5)
                                  : const Color(0xFF64748B)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (!isOnline) ...[
                  _buildOfflineIncomingCard(),
                  const SizedBox(height: 20),
                ] else if (availableOrders.isEmpty && !_isLoading) ...[
                  _buildEmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Belum ada pesanan masuk',
                    subtitle:
                        'Tarik layar ke bawah untuk memuat ulang daftar pesanan yang tersedia.',
                  ),
                  const SizedBox(height: 20),
                ] else ...[
                  ...availableOrders.map(
                    (order) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _buildIncomingOrderCard(order),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // Section 2: Pesanan Aktif Berjalan
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF10B981),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Pesanan Aktif Berjalan',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFDCE6F2)),
                      ),
                      child: Text(
                        '${activeOrders.length} Tiket',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (activeOrders.isEmpty)
                  _buildEmptyState(
                    icon: Icons.build_circle_outlined,
                    title: 'Belum ada pesanan berjalan',
                    subtitle: isOnline
                        ? 'Terima pesanan masuk di atas untuk memulai pengerjaan servis.'
                        : 'Aktifkan status Online dari Beranda untuk melihat dan menerima pesanan baru.',
                  )
                else
                  ...activeOrders.map(
                    (order) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _buildActiveOrderCard(order),
                    ),
                  ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOfflineIncomingCard() {
    final bool isDeactivated = _orderState.isDeactivated;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDeactivated ? const Color(0xFFFECACA) : Colors.white,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 22,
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
              color: isDeactivated
                  ? const Color(0xFFFEF2F2)
                  : const Color(0xFFEEF3F9),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isDeactivated
                  ? Icons.block_rounded
                  : Icons.power_settings_new_rounded,
              color: isDeactivated ? AppColors.error : const Color(0xFF475569),
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isDeactivated
                      ? 'Akun Mitra Sedang Dinonaktifkan'
                      : 'Anda Sedang dalam Mode Istirahat (Offline)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isDeactivated
                      ? 'Akun Anda sedang berstatus nonaktif oleh Admin sehingga daftar pesanan masuk disembunyikan dan Anda belum dapat menerima pesanan.'
                      : 'Daftar pesanan masuk disembunyikan saat status Offline. Aktifkan tombol power (Online) di Beranda untuk melihat dan menerima pesanan baru.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      Navigator.pushReplacement(
                        context,
                        PageRouteBuilder(
                          pageBuilder: (_, _, _) =>
                              const TechnicianHomeScreen(),
                          transitionDuration: Duration.zero,
                        ),
                      );
                    },
                    icon: const Icon(Icons.home_outlined, size: 17),
                    label: Text(
                      'Ke Beranda & Aktifkan Online',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFF0F7FF),
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(
                        color: Color(0xFF93C5FD),
                        width: 1.3,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openIncomingOrderDetail(OrderModel order) async {
    _orderState.selectedOrder = order;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPesananMasukScreen(order: order),
      ),
    );
    if (mounted) {
      await _fetchDashboard(showLoading: false);
    }
  }

  Widget _buildIncomingOrderCard(OrderModel order) {
    final String routeBadgeText = order.formattedCompactRouteBadge(
      techLat: _orderState.technician.latitude,
      techLng: _orderState.technician.longitude,
    );

    return Container(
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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.selectionClick();
            _openIncomingOrderDetail(order);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 5,
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Color(0xFF0066B2),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(21),
                    topRight: Radius.circular(21),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: order.isScheduledOrder
                                ? const Color(0xFFFEF3C7)
                                : const Color(0xFFE3F0FF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: order.isScheduledOrder
                                      ? const Color(0xFFD97706)
                                      : AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                order.incomingStatusBadgeText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: order.isScheduledOrder
                                      ? const Color(0xFFB45309)
                                      : const Color(0xFF005BB5),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.badgeGreenBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            routeBadgeText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.badgeGreenText,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            order.id,
                            maxLines: 1,
                            softWrap: false,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF334155),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            order.customerName,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Estimasi Biaya',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            Text(
                              order.price,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0066B2),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 13.5,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            order.time,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (order.releaseEstimate.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_send_rounded,
                            size: 13.5,
                            color: Color(0xFFB45309),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Estimasi rilis: ${order.releaseEstimate}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFB45309),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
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
                              const Icon(
                                Icons.ac_unit_rounded,
                                size: 15,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  order.serviceTitle,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 15,
                                color: Color(0xFF64748B),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  order.address,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: const Color(0xFF475569),
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFF0066B2).withValues(alpha: 0.20),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            _openIncomingOrderDetail(order);
                          },
                          icon: const Icon(
                            Icons.route_rounded,
                            size: 17,
                          ),
                          label: Text(
                            'Lihat Detail & Rute',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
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
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openActiveOrderDetail(OrderModel order) async {
    _orderState.selectedOrder = order;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OrderDetailActiveScreen(order: order),
      ),
    );
    if (mounted) {
      await _fetchDashboard(showLoading: false);
    }
  }

  Widget _buildActiveOrderCard(OrderModel order) {
    final bool isBusy = _processingOrderIds.contains(order.orderId);
    final String? actionLabel = order.nextActionLabel;
    final String? nextStatus = order.nextStatusValue;

    Color actionColor = const Color(0xFF0066B2);
    IconData actionIcon = Icons.navigation_rounded;
    if (nextStatus == 'dikerjakan') {
      actionColor = const Color(0xFFD97706);
      actionIcon = Icons.build_rounded;
    } else if (nextStatus == 'selesai') {
      actionColor = AppColors.success;
      actionIcon = Icons.check_circle_rounded;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.35),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: isBusy
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  _openActiveOrderDetail(order);
                },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Container(
            height: 5,
            width: double.infinity,
            decoration: BoxDecoration(
              color: actionColor,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(22),
                topRight: Radius.circular(22),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        order.id,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF334155),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: order.isCompleted
                                ? AppColors.badgeGreenBg
                                : const Color(0xFFE3F0FF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6.5,
                                height: 6.5,
                                decoration: BoxDecoration(
                                  color: order.isCompleted
                                      ? AppColors.success
                                      : AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                order.statusLabel,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: order.isCompleted
                                      ? AppColors.badgeGreenText
                                      : const Color(0xFF005BB5),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (order.isUnpaidCompleted) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFFFDE68A),
                              ),
                            ),
                            child: Text(
                              order.paymentStatusLabel,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFFB45309),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  order.customerName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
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
                          const Icon(
                            Icons.ac_unit_rounded,
                            size: 15,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              order.serviceTitle,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 15.5,
                            color: Color(0xFF047857),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              order.address,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF047857),
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Biaya Servis',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                        Text(
                          order.price,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    if (actionLabel != null)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: actionColor.withValues(alpha: 0.22),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: SizedBox(
                          height: 44,
                          child: ElevatedButton.icon(
                            onPressed: isBusy
                                ? null
                                : () {
                                    HapticFeedback.lightImpact();
                                    _handleAdvanceOrderStatus(order);
                                  },
                            icon: isBusy
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(actionIcon, size: 16),
                            label: Text(
                              isBusy ? 'Memproses...' : actionLabel,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: actionColor,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (order.isUnpaidCompleted) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        HapticFeedback.selectionClick();
                        _orderState.selectedOrder = order;
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ServiceSettlementScreen(order: order),
                          ),
                        );
                        if (mounted) {
                          await _fetchDashboard(showLoading: false);
                        }
                      },
                      icon: const Icon(
                        Icons.receipt_long_rounded,
                        size: 16,
                      ),
                      label: Text(
                        'Rincian Tagihan & Pembayaran',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: const Color(0xFFF5F9FF),
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(
                          color: Color(0xFFBFDBFE),
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
                if (order.isWorking) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        HapticFeedback.selectionClick();
                        _orderState.selectedOrder = order;
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ServiceExecutionScreen(order: order),
                          ),
                        );
                        if (mounted) {
                          await _fetchHistoryAndRating(showLoading: false);
                        }
                      },
                      icon: const Icon(Icons.search_rounded, size: 16),
                      label: Text(
                        'Detail Pengerjaan & Catat Temuan',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(
                          color: Color(0xFF93C5FD),
                          width: 1.3,
                        ),
                        backgroundColor: const Color(0xFFF0F7FF),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
        ),
      ),
    );
  }

  // ===================== TAB 1: RIWAYAT =====================
  Widget _buildHistoryTab() {
    final List<OrderModel> allHistory = _orderState.riwayatPesanan
        .where((o) => o.isFinishedForHistory)
        .toList();
    final List<OrderModel> completedList =
        allHistory.where((o) => o.isCompleted && o.isPaid).toList();
    final List<OrderModel> cancelledList =
        allHistory.where((o) => o.isCancelled).toList();

    final List<OrderModel> filteredHistory;
    if (_historyFilterIndex == 1) {
      filteredHistory = completedList;
    } else if (_historyFilterIndex == 2) {
      filteredHistory = cancelledList;
    } else {
      filteredHistory = allHistory;
    }

    final double totalEarnings = completedList.fold<double>(
      0.0,
      (sum, o) => sum + o.totalBiaya,
    );

    final int totalSelesai = completedList.length;

    return ListView(
      controller: _historyScrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isLoading) ...[
                  _buildLoadingCard(),
                  const SizedBox(height: 16),
                ] else if (_errorMessage != null) ...[
                  _buildErrorCard(_errorMessage!),
                  const SizedBox(height: 16),
                ],

                // 2 Summary Cards (Data Asli API)
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFFE2E8F0),
                            width: 1.2,
                          ),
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Total Servis',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDCFCE7),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.payments_outlined,
                                    size: 15,
                                    color: Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              OrderModel.formatRupiah(totalEarnings),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '$totalSelesai Order Selesai',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF047857),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFFE2E8F0),
                            width: 1.2,
                          ),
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Rata-rata Rating',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.star_rounded,
                                    size: 16,
                                    color: Color(0xFFD97706),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text(
                                  _orderState.technician.formattedRating,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  ' / 5.0',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _orderState.technician.reviewsCount > 0
                                  ? 'Dari ${_orderState.technician.reviewsCount} Ulasan'
                                  : 'Rating dari pelanggan',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Filter Chips Row (Tactile Pill Buttons)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(0, 'Semua (${allHistory.length})'),
                      const SizedBox(width: 8),
                      _buildFilterChip(1, 'Selesai (${completedList.length})'),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        2,
                        'Dibatalkan (${cancelledList.length})',
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                if (filteredHistory.isEmpty && !_isLoading)
                  _buildEmptyState(
                    icon: Icons.history_rounded,
                    title: 'Belum ada riwayat pesanan',
                    subtitle:
                        'Riwayat servis yang telah diselesaikan atau dibatalkan akan tampil di sini.',
                  )
                else
                  ...filteredHistory.map(
                    (order) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _buildHistoryCard(order),
                    ),
                  ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(int index, String label) {
    final bool isSelected = _historyFilterIndex == index;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _historyFilterIndex = index);
        },
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF0066B2) : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF0066B2)
                  : const Color(0xFFDCE6F2),
              width: 1.2,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF0066B2).withValues(alpha: 0.22),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : const [],
          ),
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: isSelected ? Colors.white : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryCard(OrderModel order) {
    final bool isCancelled = order.isCancelled;
    final Color accentColor =
        isCancelled ? AppColors.error : const Color(0xFF10B981);
    final Color badgeBg =
        isCancelled ? AppColors.badgeRedBg : const Color(0xFFDCFCE7);
    final Color badgeText =
        isCancelled ? AppColors.badgeRedText : const Color(0xFF047857);

    return Container(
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
          Container(
            height: 4.5,
            width: double.infinity,
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(21),
                topRight: Radius.circular(21),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${order.id}  •  ${order.time}',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 5.5,
                            height: 5.5,
                            decoration: BoxDecoration(
                              color: badgeText,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            order.statusLabel,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: badgeText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  order.customerName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 14.5,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        order.address,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE3F0FF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.ac_unit_rounded,
                                size: 17,
                                color: Color(0xFF0066B2),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    order.serviceTitle,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                  if (order.acType.isNotEmpty)
                                    Text(
                                      order.acType,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: const Color(0xFF64748B),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            order.price,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0066B2),
                            ),
                          ),
                          if (order.paymentMethod.isNotEmpty &&
                              order.paymentMethod != '-')
                            Text(
                              order.isCompleted
                                  ? '${order.paymentMethod} • ${order.paymentStatusLabel}'
                                  : order.paymentMethod,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: order.isPaid
                                    ? const Color(0xFF047857)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          if (order.isCompleted &&
                              order.transactionId.isNotEmpty)
                            Text(
                              'ID: ${order.transactionId}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (order.rating != null && order.rating! > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ...List.generate(5, (index) {
                              final bool filled = index <
                                  order.rating!.round().clamp(0, 5);
                              return Icon(
                                filled
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: 16,
                                color: const Color(0xFFD97706),
                              );
                            }),
                            const SizedBox(width: 6),
                            Text(
                              order.rating!.toStringAsFixed(1),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF92400E),
                              ),
                            ),
                          ],
                        ),
                        if (order.review.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '"${order.review}"',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ] else if (order.isCompleted) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.star_outline_rounded,
                          size: 15,
                          color: Color(0xFF94A3B8),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Belum ada ulasan dari pelanggan',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (order.isCompleted) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        HapticFeedback.selectionClick();
                        _orderState.selectedOrder = order;
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ServiceSettlementScreen(order: order),
                          ),
                        );
                        if (mounted) {
                          await _fetchHistoryAndRating(showLoading: false);
                        }
                      },
                      icon: const Icon(
                        Icons.receipt_long_rounded,
                        size: 16,
                      ),
                      label: Text(
                        'Rincian Tagihan & Pembayaran',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: const Color(0xFFF5F9FF),
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(
                          color: Color(0xFFBFDBFE),
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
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
      child: const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorCard(String message) {
    return Container(
      padding: const EdgeInsets.all(16),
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
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF991B1B),
              ),
            ),
          ),
          TextButton(
            onPressed: () => _selectedTab == 1
                ? _fetchHistoryAndRating(showLoading: true)
                : _fetchDashboard(showLoading: true),
            child: const Text('Coba Lagi'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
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
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: Color(0xFFEAF3FF),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: const Color(0xFF0066B2)),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF64748B),
              height: 1.4,
            ),
          ),
        ],
      ),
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
                    icon: Icons.assignment_rounded,
                    label: 'Aktivitas',
                    isSelected: true,
                    onTap: () {},
                  ),
                  _buildNavItem(
                    icon: Icons.person_outline_rounded,
                    label: 'Profil',
                    isSelected: false,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TechnicianProfileScreen(),
                        ),
                      );
                    },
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
