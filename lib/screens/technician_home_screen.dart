import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/order_data.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../theme/app_colors.dart';
import 'notification_screen.dart';
import 'order_detail_active_screen.dart';
import 'order_detail_incoming_screen.dart';
import 'service_execution_screen.dart';
import 'service_settlement_screen.dart';
import 'technician_profile_screen.dart';
import 'work_activity_screen.dart';

class TechnicianHomeScreen extends StatefulWidget {
  const TechnicianHomeScreen({super.key});

  @override
  State<TechnicianHomeScreen> createState() => _TechnicianHomeScreenState();
}

class _TechnicianHomeScreenState extends State<TechnicianHomeScreen> {
  final OrderState _orderState = OrderState();
  final ScrollController _scrollController = ScrollController();
  bool _isLoadingDashboard = true;
  bool _isUpdatingStatus = false;
  bool _isScrolled = false;
  int _notificationCount = 0;
  String? _dashboardError;
  final Set<int> _processingOrderIds = <int>{};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _initAndLoadDashboard();
    _startPeriodicGpsSync();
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

  Future<void> _startPeriodicGpsSync() async {
    await LocationService.loadConfiguredIntervalMinutes();
    await LocationService.requestPermission();
    LocationService.syncTrackingWithOrderState(_orderState);
    await _syncGpsPosition();
  }

  Future<void> _syncGpsPosition() async {
    final bool hadCoords = _orderState.technician.latitude != null &&
        _orderState.technician.longitude != null;
    final int? activeOrderId = _orderState.pesananAktif.isNotEmpty
        ? _orderState.pesananAktif.first.orderId
        : null;
    final GeoPoint? point = await LocationService.getCurrentTechnicianPosition(
      activeOrderId: activeOrderId,
      syncToBackend: LocationService.isTrackingEligible(_orderState),
    );
    if (mounted && !hadCoords && point != null && point.isValid && _orderState.isOnline) {
      await _fetchDashboard(showLoading: false);
    }
  }

  Future<void> _initAndLoadDashboard() async {
    await _loadSavedTechnicianSession();
    await Future.wait([
      _fetchDashboard(showLoading: true),
      _fetchNotificationCount(),
    ]);
  }

  Future<void> _fetchNotificationCount() async {
    final int techId = _orderState.technician.id;
    final result = await ApiService.getNotifications(
      userId: techId > 0 ? techId : null,
    );
    if (!mounted || !result.success || result.data == null) return;
    final dynamic rawUnread =
        result.data!['unread_count'] ?? result.data!['count'];
    final int count = (rawUnread is int)
        ? rawUnread
        : int.tryParse('${rawUnread ?? 0}') ?? 0;
    setState(() {
      _notificationCount = count;
    });
  }

  Future<void> _loadSavedTechnicianSession() async {
    final session = await ApiService.getSavedSession();
    if (!mounted || session == null) return;

    final dynamic rawRating = session['rating_rata'];
    final double ratingRata = rawRating is num
        ? rawRating.toDouble()
        : double.tryParse('${rawRating ?? 0}') ?? 0.0;

    final dynamic rawLat = session['last_latitude'];
    final dynamic rawLng = session['last_longitude'];
    final double? savedLat = rawLat is num
        ? rawLat.toDouble()
        : double.tryParse('${rawLat ?? ''}');
    final double? savedLng = rawLng is num
        ? rawLng.toDouble()
        : double.tryParse('${rawLng ?? ''}');

    _orderState.updateTechnicianSession(
      id: (session['id'] is int)
          ? session['id'] as int
          : int.tryParse('${session['id'] ?? 0}') ?? 0,
      name: (session['nama'] ?? 'Teknisi').toString(),
      phone: (session['no_telepon'] ?? '').toString(),
      statusKetersediaan:
          (session['status_ketersediaan'] ?? 'offline').toString(),
      domisiliKota: (session['domisili_kota'] ?? '').toString(),
      kompetensi: (session['kompetensi'] ?? '').toString(),
      ratingRata: ratingRata,
      latitude: savedLat,
      longitude: savedLng,
    );
  }

  Future<void> _fetchDashboard({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoadingDashboard = true;
        _dashboardError = null;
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
        _isLoadingDashboard = false;
        _dashboardError = null;
      });
    } else if (availableRes.success && availableRes.data != null) {
      final dynamic rawOrders = availableRes.data!['orders'];
      if (rawOrders is List) {
        _orderState.applyAvailableOrders(rawOrders);
      }
      setState(() {
        _isLoadingDashboard = false;
        _dashboardError = null;
      });
    } else {
      setState(() {
        _isLoadingDashboard = false;
        _dashboardError = result.message;
      });
    }
  }

  Future<void> _handleToggleStatus(bool newValue) async {
    if (_isUpdatingStatus) return;

    if (_orderState.isDeactivated) {
      _showSnackBar(
        'Akun mitra Anda sedang dinonaktifkan oleh Admin. Anda belum dapat mengaktifkan status Online.',
        isError: true,
      );
      return;
    }

    final bool previousStatus = _orderState.isOnline;
    setState(() {
      _isUpdatingStatus = true;
      _orderState.toggleOnline(newValue);
    });

    try {
      int teknisiId = _orderState.technician.id;
      String? token;

      if (teknisiId <= 0) {
        final session = await ApiService.getSavedSession();
        if (session != null) {
          teknisiId = (session['id'] is int)
              ? session['id'] as int
              : int.tryParse('${session['id'] ?? 0}') ?? 0;
          token = session['token']?.toString();
        }
      }

      if (teknisiId <= 0) {
        if (!mounted) return;
        setState(() {
          _orderState.toggleOnline(previousStatus);
        });
        _showSnackBar(
          'Data sesi teknisi tidak ditemukan. Silakan login ulang.',
          isError: true,
        );
        return;
      }

      final String statusPayload = newValue ? 'online' : 'offline';
      final result = await ApiService.updateStatusKetersediaan(
        id: teknisiId,
        statusKetersediaan: statusPayload,
        token: token,
      );

      if (!mounted) return;

      if (result.success) {
        _fetchDashboard(showLoading: false);
      } else {
        setState(() {
          _orderState.toggleOnline(previousStatus);
        });
        _showSnackBar(result.message, isError: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _orderState.toggleOnline(previousStatus);
      });
      _showSnackBar(
        'Gagal memperbarui status ketersediaan.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingStatus = false;
        });
      }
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
        final List<OrderModel> activeOrders = _orderState.pesananAktif;
        final List<OrderModel> availableOrders = _orderState.pesananTersedia;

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
                  // 1. Sticky Top Bar Profile (Selalu mengikuti scroll di bagian atas)
                  _buildStickyHeaderBar(isOnline),

                  // 2. Scrollable Dashboard Body
                  Expanded(
                    child: RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _fetchDashboard(showLoading: false),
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
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Ringkasan Hari Ini (Data Asli API)
                                _buildTodaySummary(),

                                const SizedBox(height: 20),

                                // Loading / Error Banner
                                if (_isLoadingDashboard) ...[
                                  _buildLoadingState(),
                                  const SizedBox(height: 20),
                                ] else if (_dashboardError != null) ...[
                                  _buildErrorBanner(_dashboardError!),
                                  const SizedBox(height: 20),
                                ],

                                // Pesanan Aktif Milik Teknisi (tampil kapan pun ada)
                                if (activeOrders.isNotEmpty) ...[
                                  _buildActiveOrdersSection(activeOrders),
                                  const SizedBox(height: 22),
                                ],

                                // Pesanan Tersedia (menunggu_teknisi), Mode Istirahat, atau Akun Nonaktif
                                if (_orderState.isDeactivated) ...[
                                  _buildDeactivatedAccountCard(),
                                ] else if (isOnline) ...[
                                  _buildAvailableOrdersSection(availableOrders),
                                ] else ...[
                                  _buildRestModeCard(),
                                ],

                                const SizedBox(height: 18),

                                // Banner Riwayat Pekerjaan Lengkap
                                _buildHistoryBanner(),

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
          bottomNavigationBar: _buildBottomNavigationBar(),
        );
      },
    );
  }

  Widget _buildStickyHeaderBar(bool isOnline) {
    final tech = _orderState.technician;
    final bool isDeactivated = _orderState.isDeactivated;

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
                  horizontal: 18.0,
                  vertical: 12.0,
                ),
                child: Row(
                  children: [
                    // Avatar Initials + Verified Badge
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const TechnicianProfileScreen(),
                          ),
                        );
                      },
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF0066B2),
                              border: Border.all(
                                color: const Color(0xFFDCEEFF),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(alpha: 0.16),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                tech.initials,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: -1,
                            bottom: -1,
                            child: Container(
                              width: 19,
                              height: 19,
                              decoration: BoxDecoration(
                                color: isOnline
                                    ? AppColors.success
                                    : AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                size: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Name, Rating, & Status Pill
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Halo, ${tech.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 13.5,
                                      color: Color(0xFFD97706),
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      tech.formattedRating,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF92400E),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDeactivated
                                        ? const Color(0xFFFEF2F2)
                                        : (isOnline
                                            ? const Color(0xFFDCFCE7)
                                            : const Color(0xFFF1F5F9)),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: isDeactivated
                                          ? const Color(0xFFFECACA)
                                          : (isOnline
                                              ? const Color(0xFF86EFAC)
                                              : const Color(0xFFE2E8F0)),
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6.5,
                                        height: 6.5,
                                        decoration: BoxDecoration(
                                          color: isDeactivated
                                              ? AppColors.error
                                              : (isOnline
                                                  ? AppColors.success
                                                  : const Color(0xFF94A3B8)),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          isDeactivated
                                              ? 'Nonaktif'
                                              : (isOnline ? 'Aktif' : 'Istirahat'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: isDeactivated
                                                ? AppColors.error
                                                : (isOnline
                                                    ? AppColors.badgeGreenText
                                                    : const Color(0xFF64748B)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Tombol Power Status Ketersediaan (Online / Offline / Nonaktif) - 44x44dp Tactile
                    Tooltip(
                      message: isDeactivated
                          ? 'Akun Nonaktif — Dikunci oleh Admin'
                          : (isOnline
                              ? 'Status Aktif (Online) — Ketuk untuk Istirahat'
                              : 'Status Istirahat (Offline) — Ketuk untuk Aktif'),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: (isOnline && !isDeactivated)
                              ? [
                                  BoxShadow(
                                    color:
                                        AppColors.primary.withValues(alpha: 0.28),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ]
                              : const [],
                        ),
                        child: Material(
                          color: isDeactivated
                              ? const Color(0xFFFEF2F2)
                              : (isOnline
                                  ? const Color(0xFF0066B2)
                                  : const Color(0xFFEEF3F9)),
                          shape: const CircleBorder(),
                          child: InkWell(
                            onTap: _isUpdatingStatus
                                ? null
                                : () {
                                    HapticFeedback.lightImpact();
                                    _handleToggleStatus(!isOnline);
                                  },
                            customBorder: const CircleBorder(),
                            child: Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDeactivated
                                      ? const Color(0xFFFECACA)
                                      : (isOnline
                                          ? const Color(0xFF38BDF8)
                                              .withValues(alpha: 0.4)
                                          : const Color(0xFFCBD5E1)),
                                  width: 1.2,
                                ),
                              ),
                              child: _isUpdatingStatus
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: isOnline
                                            ? Colors.white
                                            : AppColors.primary,
                                      ),
                                    )
                                  : Icon(
                                      isDeactivated
                                          ? Icons.lock_outline_rounded
                                          : Icons.power_settings_new_rounded,
                                      size: 21,
                                      color: isDeactivated
                                          ? AppColors.error
                                          : (isOnline
                                              ? Colors.white
                                              : const Color(0xFF475569)),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Notification bell with count badge - 44x44dp Tactile + Active Highlight
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: _notificationCount > 0
                            ? [
                                BoxShadow(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.16),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : const [],
                      ),
                      child: Material(
                        color: _notificationCount > 0
                            ? const Color(0xFFE3F0FF)
                            : const Color(0xFFEEF3F9),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () async {
                            HapticFeedback.selectionClick();
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const NotificationScreen(),
                              ),
                            );
                            if (mounted) {
                              _fetchNotificationCount();
                              _fetchDashboard(showLoading: false);
                            }
                          },
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _notificationCount > 0
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFFDCE6F2),
                                    width: 1.2,
                                  ),
                                ),
                                child: Icon(
                                  _notificationCount > 0
                                      ? Icons.notifications_active_rounded
                                      : Icons.notifications_outlined,
                                  size: 21,
                                  color: _notificationCount > 0
                                      ? const Color(0xFF0066B2)
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              if (_notificationCount > 0)
                                Positioned(
                                  right: -2,
                                  top: -2,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 19,
                                      minHeight: 19,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.error,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1.5,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      _notificationCount > 99
                                          ? '99+'
                                          : '$_notificationCount',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        height: 1.1,
                                      ),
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
            ),
          ),
          // 3px Status Accent Bar at bottom of Sticky Header
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: 3,
            width: double.infinity,
            color: isOnline
                ? const Color(0xFF10B981)
                : const Color(0xFFE2E8F0),
          ),
        ],
      ),
    );
  }

  Widget _buildTodaySummary() {
    final int pesananMasukCount = _orderState.jumlahPesananMasuk;
    final int prosesCount = _orderState.jumlahProses;
    final int selesaiCount = _orderState.jumlahSelesai;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Ringkasan Hari Ini',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
                letterSpacing: -0.3,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFDCE6F2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 12,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    OrderModel.formatTodayIndonesian(),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF334155),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            // Card 1: Pesanan Masuk
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white, width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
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
                          'Pesanan',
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
                            color: const Color(0xFFE3F0FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.assignment_outlined,
                            size: 15,
                            color: Color(0xFF0066B2),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$pesananMasukCount',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Masuk',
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
            const SizedBox(width: 10),
            // Card 2: Proses (Interactive Shortcut to Active Tab)
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const WorkActivityScreen(initialTab: 0),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: prosesCount > 0
                          ? const Color(0xFFF0F7FF)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: prosesCount > 0
                            ? const Color(0xFF93C5FD)
                            : Colors.white,
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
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
                              'Proses',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: prosesCount > 0
                                    ? AppColors.primary
                                    : const Color(0xFF64748B),
                              ),
                            ),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: prosesCount > 0
                                    ? const Color(0xFFDCEEFF)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.sync_rounded,
                                size: 15,
                                color: prosesCount > 0
                                    ? AppColors.primary
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$prosesCount',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: prosesCount > 0
                                ? const Color(0xFF005BB5)
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Sedang Dikerjakan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: prosesCount > 0
                                ? AppColors.primary
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Card 3: Selesai (Interactive Shortcut to History Tab)
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const WorkActivityScreen(initialTab: 1),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFFBBF7D0),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.05),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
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
                              'Selesai',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.successDark,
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
                                Icons.check_circle_rounded,
                                size: 15,
                                color: AppColors.success,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$selesaiCount',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.successDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tuntas',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.successDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLoadingState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Memuat data dashboard teknisi...',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 21),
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
            onPressed: () => _fetchDashboard(showLoading: true),
            child: Text(
              'Coba Lagi',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveOrdersSection(List<OrderModel> activeOrders) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Pesanan Aktif (${activeOrders.length})',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
                letterSpacing: -0.3,
              ),
            ),
            Material(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const WorkActivityScreen(initialTab: 0),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Text(
                    'Lihat Aktivitas',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...activeOrders.map(
          (order) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _buildActiveOrderCard(order),
          ),
        ),
      ],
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
            offset: const Offset(0, 10),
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
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Order Code + Status Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3F0FF),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6.5,
                            height: 6.5,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            order.statusLabel,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF005BB5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  order.customerName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(
                      Icons.ac_unit_rounded,
                      size: 15.5,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        order.serviceTitle,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Structured Location & Schedule Box for Easy Field Scanning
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.location_on_outlined,
                              size: 17,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              order.address,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F172A),
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 15.5,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              order.time,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (order.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Text(
                      'Catatan: ${order.notes}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SizedBox.shrink(),
                    Text(
                      order.price,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0066B2),
                      ),
                    ),
                  ],
                ),
                if (order.isWorking) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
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
                          await _fetchDashboard(showLoading: false);
                        }
                      },
                      icon: const Icon(Icons.search_rounded, size: 17),
                      label: Text(
                        'Detail Pengerjaan & Catat Temuan',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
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
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
                if (actionLabel != null) ...[
                  const SizedBox(height: 10),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: actionColor.withValues(alpha: 0.22),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: isBusy
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                _handleAdvanceOrderStatus(order);
                              },
                        icon: isBusy
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(actionIcon, size: 18),
                        label: Text(
                          isBusy ? 'Memproses...' : actionLabel,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: actionColor,
                          disabledBackgroundColor:
                              actionColor.withValues(alpha: 0.6),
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
              ],
            ),
          ),
        ],
      ),
        ),
      ),
    );
  }

  Widget _buildAvailableOrdersSection(List<OrderModel> availableOrders) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Pesanan Masuk (${availableOrders.length})',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
                letterSpacing: -0.3,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFDCE6F2)),
              ),
              child: Text(
                'Status: Menunggu Teknisi',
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
        if (availableOrders.isEmpty)
          _buildEmptyOrderStateCard()
        else
          ...availableOrders.map(
            (order) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _buildAvailableOrderCard(order),
            ),
          ),
      ],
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

  Widget _buildAvailableOrderCard(OrderModel order) {
    final double? techLat = _orderState.technician.latitude;
    final double? techLng = _orderState.technician.longitude;
    final String routeBadgeText = order.formattedCompactRouteBadge(
      techLat: techLat,
      techLng: techLng,
    );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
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
                    topLeft: Radius.circular(22),
                    topRight: Radius.circular(22),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE3F0FF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6.5,
                                height: 6.5,
                                decoration: const BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Pesanan Baru Masuk',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF005BB5),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.badgeGreenBg,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.two_wheeler_rounded,
                                          size: 13,
                                          color: AppColors.success,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            routeBadgeText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.badgeGreenText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  order.id,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      order.customerName,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.ac_unit_rounded,
                          size: 15,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            order.acType.isNotEmpty
                                ? '${order.serviceTitle} • ${order.acType}'
                                : order.serviceTitle,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.location_on_outlined,
                              size: 17,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              order.address,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F172A),
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (order.notes.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Text(
                          'Keluhan: ${order.notes}',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              const Icon(
                                Icons.access_time_rounded,
                                size: 15.5,
                                color: Color(0xFF64748B),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  order.time,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF64748B),
                                  ),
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
                              'Estimasi Biaya',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            Text(
                              order.price,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0066B2),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0066B2)
                                .withValues(alpha: 0.22),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            _openIncomingOrderDetail(order);
                          },
                          icon: const Icon(Icons.route_rounded, size: 18),
                          label: Text(
                            'Lihat Detail & Rute',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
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

  Widget _buildEmptyOrderStateCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFE3F0FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.inbox_outlined,
              color: Color(0xFF0066B2),
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Belum ada pesanan masuk',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Tarik layar ke bawah untuk menyegarkan daftar pesanan terbaru.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeactivatedAccountCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFFECACA), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Center(
        child: Column(
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: const BoxDecoration(
                color: Color(0xFFFEF2F2),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(
                  Icons.block_rounded,
                  size: 36,
                  color: AppColors.error,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                '• Akun Mitra Nonaktif',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.error,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Akun Sedang Dinonaktifkan',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Status ketersediaan akun Anda saat ini "nonaktif" sehingga sakelar Online dikunci dan Anda belum dapat menerima pesanan masuk. Hubungi Admin AcPair atau tarik layar ke bawah untuk memeriksa status terbaru.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF64748B),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                onPressed: _isLoadingDashboard
                    ? null
                    : () => _fetchDashboard(showLoading: true),
                icon: const Icon(Icons.sync_rounded, size: 17),
                label: Text(
                  'Cek Status Akun',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRestModeCard() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isUpdatingStatus
            ? null
            : () {
                HapticFeedback.lightImpact();
                _handleToggleStatus(true);
              },
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Center(
            child: Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEAF3FF),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFBAE6FD),
                          width: 1.6,
                        ),
                      ),
                      child: const Icon(
                        Icons.pause_circle_outline_rounded,
                        size: 34,
                        color: Color(0xFF0066B2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '• Mode Istirahat',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF475569),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Mode Siaga Nonaktif',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Aktifkan status Anda di pojok kanan atas untuk mulai menerima order servis AC dari pelanggan.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryBanner() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const WorkActivityScreen(initialTab: 1),
            ),
          );
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFDBEAFE), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.05),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F0FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.history_rounded,
                  color: Color(0xFF0066B2),
                  size: 21,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lihat Riwayat Pekerjaan Lengkap',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Semua riwayat pesanan & rekap servis Anda',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavigationBar() {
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
                    icon: Icons.home_rounded,
                    label: 'Beranda',
                    isSelected: true,
                    onTap: () {},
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
