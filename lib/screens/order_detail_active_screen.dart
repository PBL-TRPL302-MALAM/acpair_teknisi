import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/order_data.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../theme/app_colors.dart';
import '../widgets/interactive_route_map.dart';
import 'service_execution_screen.dart';
import 'technician_home_screen.dart';

class OrderDetailActiveScreen extends StatefulWidget {
  final OrderModel? order;

  const OrderDetailActiveScreen({super.key, this.order});

  @override
  State<OrderDetailActiveScreen> createState() =>
      _OrderDetailActiveScreenState();
}

class _OrderDetailActiveScreenState extends State<OrderDetailActiveScreen>
    with WidgetsBindingObserver {
  final OrderState _orderState = OrderState();
  OrderModel? _freshOrder;
  double? _techLat;
  double? _techLng;
  bool _isSteamReady = true;
  bool _isUniformReady = true;
  bool _isUpdatingStatus = false;
  bool _isStartingWork = false;

  OrderModel get _order =>
      _freshOrder ?? widget.order ?? _orderState.incomingOrder;

  double? get _resolvedTechLat => _techLat ?? _orderState.technician.latitude;
  double? get _resolvedTechLng => _techLng ?? _orderState.technician.longitude;

  String get _distanceLabel => _order.formattedDistanceKm(
        techLat: _resolvedTechLat,
        techLng: _resolvedTechLng,
      );

  String get _etaLabel => _order.formattedEta(
        techLat: _resolvedTechLat,
        techLng: _resolvedTechLng,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _techLat = _orderState.technician.latitude;
    _techLng = _orderState.technician.longitude;
    _initRealtimeTracking();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _syncOnResume();
    }
  }

  Future<void> _syncOnResume() async {
    if (!mounted) return;
    final String status = _order.normalizedStatus;
    if (status == 'menuju_lokasi' ||
        status == 'diterima' ||
        status == 'dikerjakan') {
      await Future.wait([
        _refreshGps(),
        _fetchFreshOrder(),
      ]);
      LocationService.syncTrackingWithOrderState(_orderState);
    }
  }

  Future<void> _initRealtimeTracking() async {
    await LocationService.requestPermission();
    await Future.wait([
      _refreshGps(),
      _fetchFreshOrder(),
    ]);
    LocationService.syncTrackingWithOrderState(_orderState);
  }

  Future<void> _fetchFreshOrder() async {
    final int oid = _order.orderId;
    if (oid <= 0) return;
    final res = await ApiService.getOrderDetail(orderId: oid);
    if (!mounted || !res.success || res.data == null) return;
    setState(() {
      _freshOrder = OrderModel.fromJson(res.data!);
    });
  }

  Future<void> _refreshGps() async {
    final GeoPoint? pt = await LocationService.getCurrentTechnicianPosition(
      activeOrderId: _order.orderId > 0 ? _order.orderId : null,
      syncToBackend: LocationService.isTrackingEligible(_orderState),
    );
    if (!mounted || pt == null || !pt.isValid) return;
    setState(() {
      _techLat = pt.latitude;
      _techLng = pt.longitude;
    });
  }

  Future<void> _handleStartWork() async {
    final OrderModel order = _order;
    if (_isStartingWork || _isUpdatingStatus) return;

    OrderModel workingOrder = order;
    if (order.orderId > 0 && !order.isWorking) {
      setState(() {
        _isStartingWork = true;
      });

      try {
        final result = await ApiService.updateOrderStatus(
          orderId: order.orderId,
          status: 'dikerjakan',
          latitude: _resolvedTechLat,
          longitude: _resolvedTechLng,
        );

        if (!mounted) return;

        if (!result.success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.message),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        // Hentikan pengiriman/pelacakan lokasi GPS saat order berubah ke dikerjakan.
        LocationService.handleOrderStatusChanged(
          'dikerjakan',
          orderId: order.orderId,
        );
        LocationService.stopTracking();

        final int? teknisiId =
            _orderState.technician.id > 0 ? _orderState.technician.id : null;
        final refreshResults = await Future.wait([
          ApiService.getOrderDetail(orderId: order.orderId),
          ApiService.getDashboard(teknisiId: teknisiId),
        ]);

        if (!mounted) return;

        final detailRes = refreshResults[0];
        final dashRes = refreshResults[1];

        if (dashRes.success && dashRes.data != null) {
          _orderState.applyDashboardData(dashRes.data!);
        }

        if (detailRes.success && detailRes.data != null) {
          final parsed = OrderModel.fromJson(detailRes.data!);
          workingOrder = parsed.isWorking
              ? parsed
              : parsed.copyWith(status: 'dikerjakan');
        } else {
          workingOrder = order.copyWith(status: 'dikerjakan');
        }

        final int idx = _orderState.pesananAktif.indexWhere(
          (o) => o.orderId == workingOrder.orderId,
        );
        if (idx >= 0) {
          _orderState.pesananAktif[idx] = workingOrder;
        }

        setState(() {
          _freshOrder = workingOrder;
        });
        _orderState.selectedOrder = workingOrder;
      } finally {
        if (mounted) {
          setState(() {
            _isStartingWork = false;
          });
        }
      }
    } else {
      LocationService.handleOrderStatusChanged(
        'dikerjakan',
        orderId: order.orderId,
      );
      LocationService.stopTracking();
      if (!workingOrder.isWorking) {
        workingOrder = order.copyWith(status: 'dikerjakan');
      }
      _orderState.selectedOrder = workingOrder;
    }

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceExecutionScreen(order: workingOrder),
      ),
    );
    if (mounted) {
      await _syncOnResume();
    }
  }

  Future<void> _handleStartNavigation() async {
    final OrderModel order = _order;
    if (_isUpdatingStatus || _isStartingWork) return;

    if (order.orderId > 0 && order.normalizedStatus == 'diterima') {
      setState(() {
        _isUpdatingStatus = true;
      });
      await ApiService.updateOrderStatus(
        orderId: order.orderId,
        status: 'menuju_lokasi',
        latitude: _resolvedTechLat,
        longitude: _resolvedTechLng,
      );
      if (mounted) {
        setState(() {
          _freshOrder = order.copyWith(status: 'menuju_lokasi');
          _isUpdatingStatus = false;
        });
      }
    }

    if (!mounted) return;

    final double? destLat = order.latitude;
    final double? destLng = order.longitude;
    if (!LocationService.isValidCoordinate(destLat, destLng)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Koordinat lokasi pelanggan tidak tersedia.'),
        ),
      );
      return;
    }

    final bool launched = await LocationService.openExternalMaps(
      latitude: destLat!,
      longitude: destLng!,
      label: order.customerName,
    );

    if (!mounted) return;
    if (!launched) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tidak dapat membuka aplikasi peta navigasi eksternal.',
          ),
        ),
      );
    }
  }

  void _handleBackNavigation() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const TechnicianHomeScreen(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _orderState,
      builder: (context, _) {
        final OrderModel order = _order;
        final String techName = _orderState.technician.name;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _handleBackNavigation();
          },
          child: Scaffold(
            backgroundColor: const Color(0xFFF8FAFC),
            appBar: AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              scrolledUnderElevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
                onPressed: _handleBackNavigation,
              ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${order.id} • ${order.statusLabel}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Detail Pesanan Aktif',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Segarkan Posisi GPS',
                onPressed: _refreshGps,
                icon: const Icon(
                  Icons.my_location_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(
                color: AppColors.border,
                height: 1,
              ),
            ),
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
            child: Column(
              children: [
                _buildAcceptedBanner(techName),
                const SizedBox(height: 14),
                _buildScheduleCard(order),
                const SizedBox(height: 14),
                _buildCustomerInfoCard(order),
                const SizedBox(height: 14),
                _buildServiceLocationCard(order),
                const SizedBox(height: 14),
                _buildJobDetailsCard(order),
                const SizedBox(height: 14),
                _buildToolVerificationCard(),
              ],
            ),
          ),
          bottomSheet: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: const Border(
                top: BorderSide(color: AppColors.border, width: 1),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: (_isStartingWork || _isUpdatingStatus)
                            ? null
                            : _handleStartWork,
                        icon: _isStartingWork
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primary,
                                ),
                              )
                            : const Icon(Icons.build_circle_outlined, size: 17),
                        label: Text(
                          _isStartingWork ? 'Memproses...' : 'Pengerjaan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(
                            color: AppColors.primary,
                            width: 1.3,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 6,
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: (_isUpdatingStatus || _isStartingWork)
                            ? null
                            : _handleStartNavigation,
                        icon: _isUpdatingStatus
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.navigation_rounded, size: 18),
                        label: Text(
                          'Navigasi Menuju Lokasi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        );
      },
    );
  }

  Widget _buildAcceptedBanner(String techName) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.badgeGreenBg,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: AppColors.success,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pesanan Aktif — Pelacakan GPS Aktif',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Koordinat GPS Teknisi $techName disinkronkan secara real-time menuju lokasi pelanggan.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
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

  Widget _buildScheduleCard(OrderModel order) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFE0F2FE),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.access_time_rounded,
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
                  'JADWAL PENGERJAAN',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textMuted,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  order.time,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFE0F2FE),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                Text(
                  'Estimasi ETA',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  _etaLabel,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerInfoCard(OrderModel order) {
    final String initials = order.customerName.trim().isNotEmpty
        ? order.customerName
            .trim()
            .split(RegExp(r'\s+'))
            .where((p) => p.isNotEmpty)
            .take(2)
            .map((p) => p[0].toUpperCase())
            .join()
        : 'P';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'INFORMASI PELANGGAN',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppColors.textMuted,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.customerName,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      order.customerPhone.isNotEmpty
                          ? order.customerPhone
                          : order.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: IconButton(
                  icon: const Icon(
                    Icons.phone_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Menghubungi ${order.customerName}...'),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildServiceLocationCard(OrderModel order) {
    final bool hasCoords = order.latitude != null && order.longitude != null;
    final double? tLat = _resolvedTechLat;
    final double? tLng = _resolvedTechLng;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'PETA & LOKASI SERVIS',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.badgeGreenBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$_distanceLabel ($_etaLabel)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.badgeGreenText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: InteractiveRouteMap(
              techLat: tLat,
              techLng: tLng,
              customerLat: order.latitude,
              customerLng: order.longitude,
              techLabel: 'Posisi Anda',
              customerLabel: order.customerName,
              height: 185,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            order.address,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (order.landmark.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Patokan: ${order.landmark}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (hasCoords) ...[
            const SizedBox(height: 6),
            Text(
              'Koordinat Pelanggan: ${order.latitude!.toStringAsFixed(6)}, ${order.longitude!.toStringAsFixed(6)}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
          if (tLat != null && tLng != null) ...[
            const SizedBox(height: 2),
            Text(
              'Koordinat Teknisi (GPS): ${tLat.toStringAsFixed(6)}, ${tLng.toStringAsFixed(6)}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJobDetailsCard(OrderModel order) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(
                      Icons.ac_unit_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${order.serviceTitle} (${order.unitCount} Unit)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                order.price,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          if (order.acType.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Spesifikasi AC: ${order.acType}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (order.notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Catatan Pelanggan: ${order.notes}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Metode Pembayaran',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  order.paymentMethod.toUpperCase(),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildToolVerificationCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'VERIFIKASI KESIAPAN ALAT',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textMuted,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => setState(() => _isSteamReady = !_isSteamReady),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    _isSteamReady
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    color: _isSteamReady
                        ? AppColors.primary
                        : const Color(0xFFCBD5E1),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Peralatan steam, manifold, & plastik cover siap',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => setState(() => _isUniformReady = !_isUniformReady),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    _isUniformReady
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    color: _isUniformReady
                        ? AppColors.primary
                        : const Color(0xFFCBD5E1),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'APD & perlengkapan keselamatan kerja lengkap',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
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
