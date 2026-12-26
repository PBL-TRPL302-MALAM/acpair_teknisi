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

class NavigationToClientScreen extends StatefulWidget {
  final OrderModel? order;

  const NavigationToClientScreen({super.key, this.order});

  @override
  State<NavigationToClientScreen> createState() =>
      _NavigationToClientScreenState();
}

class _NavigationToClientScreenState extends State<NavigationToClientScreen> {
  final OrderState _orderState = OrderState();
  OrderModel? _freshOrder;
  double? _techLat;
  double? _techLng;
  bool _isArriving = false;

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
    _techLat = _orderState.technician.latitude;
    _techLng = _orderState.technician.longitude;
    _initLiveTracking();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _initLiveTracking() async {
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

  Future<void> _handleArriveAndStartWork() async {
    final OrderModel order = _order;
    if (_isArriving) return;

    setState(() {
      _isArriving = true;
    });

    try {
      if (order.orderId > 0) {
        await ApiService.updateOrderStatus(
          orderId: order.orderId,
          status: 'dikerjakan',
          latitude: _resolvedTechLat,
          longitude: _resolvedTechLng,
        );
      }
      final OrderModel workingOrder = order.copyWith(status: 'dikerjakan');
      _orderState.selectedOrder = workingOrder;

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ServiceExecutionScreen(order: workingOrder),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isArriving = false;
        });
      }
    }
  }

  void _navigateToHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const TechnicianHomeScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.of(context).size.height;
    final double? tLat = _resolvedTechLat;
    final double? tLng = _resolvedTechLng;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _navigateToHome();
      },
      child: Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: Stack(
        children: [
          // 1. Peta Interaktif Asli (OpenStreetMap) dengan Marker Real-Time
          Positioned.fill(
            child: InteractiveRouteMap(
              techLat: tLat,
              techLng: tLng,
              customerLat: _order.latitude,
              customerLng: _order.longitude,
              techLabel: 'Posisi Anda',
              customerLabel: _order.customerName,
              height: screenHeight,
            ),
          ),

          // 2. Top App Bar & Live Status Pill
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: IconButton(
                      icon: const Icon(
                        Icons.arrow_back,
                        color: AppColors.textPrimary,
                        size: 20,
                      ),
                      onPressed: _navigateToHome,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Menuju Lokasi Pelanggan',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. Floating ETA Banner
          Positioned(
            top: 104,
            left: 20,
            right: 20,
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE0F2FE),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.two_wheeler_rounded,
                        color: AppColors.primary,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _distanceLabel,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(
                        color: AppColors.textLight,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _etaLabel,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. Bottom Navigation Card Sheet
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 18,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: RichText(
                            overflow: TextOverflow.ellipsis,
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Order: ',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                TextSpan(
                                  text: _order.id,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '• ${_order.time}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    // Customer Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F2FE),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFBAE6FD),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _order.customerName.trim().isNotEmpty
                                  ? _order.customerName
                                      .trim()
                                      .split(RegExp(r'\s+'))
                                      .where((p) => p.isNotEmpty)
                                      .take(2)
                                      .map((p) => p[0].toUpperCase())
                                      .join()
                                  : 'P',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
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
                                  _order.customerName,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                if (tLat != null && tLng != null)
                                  Text(
                                    'GPS Anda: ${tLat.toStringAsFixed(5)}, ${tLng.toStringAsFixed(5)}',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: IconButton(
                              icon: const Icon(
                                Icons.my_location_rounded,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              tooltip: 'Perbarui GPS',
                              onPressed: _refreshGps,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 10),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 18,
                          color: AppColors.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _order.address,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (_order.latitude != null &&
                                  _order.longitude != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Tujuan: ${_order.latitude!.toStringAsFixed(6)}, ${_order.longitude!.toStringAsFixed(6)}',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed:
                            _isArriving ? null : _handleArriveAndStartWork,
                        icon: _isArriving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_rounded, size: 18),
                        label: Text(
                          _isArriving
                              ? 'Memproses...'
                              : 'Sudah Sampai & Mulai Pengerjaan',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.sync,
                          size: 13,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Tracking aktif: Posisi GPS Anda diperbarui otomatis setiap 5 detik ke server',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
