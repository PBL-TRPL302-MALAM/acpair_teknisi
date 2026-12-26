import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/order_data.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../theme/app_colors.dart';
import '../widgets/interactive_route_map.dart';
import 'order_detail_active_screen.dart';
import 'technician_home_screen.dart';

typedef DetailPesananMasukScreen = OrderDetailIncomingScreen;

class OrderDetailIncomingScreen extends StatefulWidget {
  final OrderModel? order;

  const OrderDetailIncomingScreen({super.key, this.order});

  @override
  State<OrderDetailIncomingScreen> createState() =>
      _OrderDetailIncomingScreenState();
}

class _OrderDetailIncomingScreenState extends State<OrderDetailIncomingScreen> {
  final OrderState _orderState = OrderState();
  OrderModel? _freshOrder;
  double? _techLat;
  double? _techLng;
  String _locationSource = 'gps';
  bool _isRefreshingGps = false;
  bool _isAccepting = false;
  double? _routeDistanceKm;
  int? _routeEtaMinutes;

  OrderModel get _order =>
      _freshOrder ?? widget.order ?? _orderState.incomingOrder;

  double? get _resolvedTechLat => _techLat ?? _orderState.technician.latitude;
  double? get _resolvedTechLng => _techLng ?? _orderState.technician.longitude;

  double? get _customerLat => _order.latitude;
  double? get _customerLng => _order.longitude;

  String get _distanceLabel {
    if (_routeDistanceKm != null && _routeDistanceKm! > 0) {
      return '${_routeDistanceKm!.toStringAsFixed(1)} km';
    }
    return _order.formattedDistanceKm(
      techLat: _resolvedTechLat,
      techLng: _resolvedTechLng,
    );
  }

  String get _etaLabel {
    if (_routeEtaMinutes != null && _routeEtaMinutes! > 0) {
      final int mins = _routeEtaMinutes!;
      if (mins >= 60) {
        final int hours = mins ~/ 60;
        final int remMins = mins % 60;
        return remMins > 0 ? '±${hours}j ${remMins}m' : '±$hours jam';
      }
      return '±$mins mnt';
    }
    return _order.formattedEta(
      techLat: _resolvedTechLat,
      techLng: _resolvedTechLng,
    );
  }

  @override
  void initState() {
    super.initState();
    _techLat = _orderState.technician.latitude;
    _techLng = _orderState.technician.longitude;
    _initRealtimeTracking();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _initRealtimeTracking() async {
    await LocationService.requestPermission();
    await Future.wait([
      _refreshTechnicianGps(syncToBackend: false),
      _fetchFreshOrderCoordinates(),
    ]);
    LocationService.syncTrackingWithOrderState(_orderState);
  }

  Future<void> _fetchFreshOrderCoordinates() async {
    final int oid = _order.orderId;
    if (oid <= 0) return;
    final res = await ApiService.getOrderDetail(orderId: oid);
    if (!mounted || !res.success || res.data == null) return;
    final parsed = OrderModel.fromJson(res.data!);

    if (parsed.normalizedStatus.isNotEmpty &&
        parsed.normalizedStatus != 'menunggu_teknisi' &&
        parsed.normalizedStatus != 'pending') {
      final int? teknisiId =
          _orderState.technician.id > 0 ? _orderState.technician.id : null;
      final dashRes = await ApiService.getDashboard(teknisiId: teknisiId);
      if (dashRes.success && dashRes.data != null) {
        _orderState.applyDashboardData(dashRes.data!);
      }
      if (!mounted) return;
      _showSnackBar(
        'Pesanan ${parsed.id} sudah diambil oleh teknisi lain.',
        isError: true,
      );
      Navigator.pop(context, 'taken');
      return;
    }

    setState(() {
      _freshOrder = parsed;
    });
  }

  Future<void> _refreshTechnicianGps({bool syncToBackend = true}) async {
    if (_isRefreshingGps || !mounted) return;
    setState(() {
      _isRefreshingGps = true;
    });

    try {
      final GeoPoint? point = await LocationService.getCurrentTechnicianPosition(
        activeOrderId: _order.orderId > 0 ? _order.orderId : null,
        syncToBackend: syncToBackend,
      );
      if (!mounted) return;
      if (point != null && point.isValid) {
        setState(() {
          _techLat = point.latitude;
          _techLng = point.longitude;
          _locationSource = point.source;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshingGps = false;
        });
      }
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    if (!mounted) return;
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

  void _handleRejectOrder() {
    final OrderModel order = _order;
    _orderState.rejectOrderLocally(order);
    _showSnackBar(
      'Pesanan ${order.id} ditolak dan disembunyikan dari daftar pesanan masuk.',
      isError: false,
    );
    Navigator.pop(context, 'rejected');
  }

  Future<void> _handleAcceptOrder() async {
    final OrderModel order = _order;
    if (_isAccepting) return;

    if (_orderState.hasUnpaidOrder) {
      _showSnackBar(
        'Anda masih memiliki pesanan selesai yang belum lunas. Selesaikan konfirmasi pembayaran terlebih dahulu sebelum menerima pesanan baru.',
        isError: true,
      );
      return;
    }

    if (_orderState.hasActiveOrder) {
      _showSnackBar(
        'Selesaikan pesanan aktif terlebih dahulu sebelum menerima pesanan baru.',
        isError: true,
      );
      return;
    }

    if (order.orderId <= 0) {
      _orderState.acceptOrder(order);
      _showSnackBar('Pesanan ${order.id} berhasil diterima.', isError: false);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OrderDetailActiveScreen(
            order: order.copyWith(status: 'menuju_lokasi'),
          ),
        ),
      );
      return;
    }

    setState(() {
      _isAccepting = true;
    });

    try {
      final result = await ApiService.terimaPesanan(orderId: order.orderId);
      if (!mounted) return;

      if (!result.success) {
        _showSnackBar(result.message, isError: true);
        if (result.statusCode == 409 ||
            result.statusCode == 422 ||
            result.statusCode == 404) {
          final int? teknisiId =
              _orderState.technician.id > 0 ? _orderState.technician.id : null;
          final dashRes = await ApiService.getDashboard(teknisiId: teknisiId);
          if (dashRes.success && dashRes.data != null) {
            _orderState.applyDashboardData(dashRes.data!);
          }
          final bool stillAvailable = _orderState.pesananTersedia.any(
            (o) => o.orderId == order.orderId,
          );
          if (mounted && !stillAvailable && result.statusCode != 422) {
            Navigator.pop(context, 'taken');
          }
        }
        return;
      }

      await ApiService.updateOrderStatus(
        orderId: order.orderId,
        status: 'menuju_lokasi',
        latitude: _resolvedTechLat,
        longitude: _resolvedTechLng,
      );
      if (_resolvedTechLat != null && _resolvedTechLng != null) {
        unawaited(
          LocationService.syncLocationIfMoved(
            latitude: _resolvedTechLat!,
            longitude: _resolvedTechLng!,
            activeOrderId: order.orderId,
            teknisiId:
                _orderState.technician.id > 0 ? _orderState.technician.id : null,
          ),
        );
      }

      final int? teknisiId =
          _orderState.technician.id > 0 ? _orderState.technician.id : null;
      final dashRes = await ApiService.getDashboard(teknisiId: teknisiId);
      if (dashRes.success && dashRes.data != null) {
        _orderState.applyDashboardData(dashRes.data!);
      } else {
        _orderState.acceptOrder(order);
      }

      final OrderModel acceptedOrder = _orderState.pesananAktif.firstWhere(
        (o) => o.orderId == order.orderId,
        orElse: () => order.copyWith(status: 'menuju_lokasi'),
      );
      _orderState.selectedOrder = acceptedOrder;

      if (!mounted) return;
      _showSnackBar(result.message, isError: false);

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OrderDetailActiveScreen(order: acceptedOrder),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isAccepting = false;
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
    return ListenableBuilder(
      listenable: _orderState,
      builder: (context, _) {
        final OrderModel order = _order;
        final bool hasActiveOrder = _orderState.hasActiveOrder;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _navigateToHome();
          },
          child: Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
              onPressed: _navigateToHome,
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Detail & Rute Pesanan Masuk',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${order.id} • Status: ${order.statusLabel}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Perbarui GPS Sekarang',
                onPressed: _isRefreshingGps
                    ? null
                    : () => _refreshTechnicianGps(syncToBackend: true),
                icon: _isRefreshingGps
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      )
                    : const Icon(
                        Icons.my_location_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(color: AppColors.border, height: 1),
            ),
          ),
          body: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              await Future.wait([
                _refreshTechnicianGps(syncToBackend: true),
                _fetchFreshOrderCoordinates(),
              ]);
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 125),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Peta Interaktif Rute Teknisi -> Lokasi Pelanggan
                  _buildRouteMapCard(order),

                  const SizedBox(height: 14),

                  // 2. Kartu Informasi Pelanggan & Tiket
                  _buildCustomerCard(order),

                  const SizedBox(height: 14),

                  // 3. Rincian Pesanan Lengkap (Layanan, Unit AC, Jadwal, Estimasi Biaya)
                  _buildOrderDetailsCard(order),

                  const SizedBox(height: 14),

                  // 4. Alamat Lengkap & Koordinat Lokasi
                  _buildAddressDetailCard(order),

                  if (order.notes.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _buildCustomerNotesCard(order),
                  ],
                ],
              ),
            ),
          ),
          bottomSheet: _buildBottomActionSheet(order, hasActiveOrder),
          ),
        );
      },
    );
  }

  Widget _buildRouteMapCard(OrderModel order) {
    final double? tLat = _resolvedTechLat;
    final double? tLng = _resolvedTechLng;
    final double? cLat = _customerLat;
    final double? cLng = _customerLng;
    final bool hasTechCoords = tLat != null && tLng != null;
    final bool hasCustCoords = cLat != null && cLng != null;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFBAE6FD), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(17),
              topRight: Radius.circular(17),
            ),
            child: Stack(
              children: [
                InteractiveRouteMap(
                  techLat: tLat,
                  techLng: tLng,
                  customerLat: cLat,
                  customerLng: cLng,
                  techLabel: 'Posisi Anda',
                  customerLabel: order.customerName,
                  height: 245,
                  onRouteCalculated: (distKm, etaMin) {
                    if (!mounted) return;
                    setState(() {
                      _routeDistanceKm = distKm;
                      _routeEtaMinutes = etaMin;
                    });
                  },
                ),

                // Top Floating Pill: Jarak Asli & ETA
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.two_wheeler_rounded,
                                size: 16,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _distanceLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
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
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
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
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: hasTechCoords
                                    ? AppColors.success
                                    : const Color(0xFFF59E0B),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              hasTechCoords
                                  ? (_locationSource == 'gps'
                                      ? 'GPS Aktif'
                                      : 'Lokasi Profil')
                                  : 'Mencari GPS...',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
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
          ),

          // Live Coordinate Strip (Teknisi vs Pelanggan)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(
                bottom: BorderSide(color: AppColors.border),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Posisi Anda (Real-time)',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                            Text(
                              hasTechCoords
                                  ? '${tLat.toStringAsFixed(6)}, ${tLng.toStringAsFixed(6)}'
                                  : 'Menunggu sensor GPS perangkat...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 13,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Titik Pelanggan (${order.id})',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.error,
                              ),
                            ),
                            Text(
                              hasCustCoords
                                  ? '${cLat.toStringAsFixed(6)}, ${cLng.toStringAsFixed(6)}'
                                  : order.address,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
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
          ),

          // Summary Strip Under Map
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: _buildRouteStatItem(
                    icon: Icons.straighten_rounded,
                    label: 'Jarak Rute',
                    value: _distanceLabel,
                    iconColor: AppColors.primary,
                  ),
                ),
                Container(
                  width: 1,
                  height: 32,
                  color: AppColors.border,
                ),
                Expanded(
                  child: _buildRouteStatItem(
                    icon: Icons.timer_outlined,
                    label: 'Waktu Tempuh',
                    value: _etaLabel,
                    iconColor: const Color(0xFF059669),
                  ),
                ),
                Container(
                  width: 1,
                  height: 32,
                  color: AppColors.border,
                ),
                Expanded(
                  child: _buildRouteStatItem(
                    icon: Icons.payments_outlined,
                    label: 'Estimasi Biaya',
                    value: order.price,
                    iconColor: const Color(0xFFD97706),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteStatItem({
    required IconData icon,
    required String label,
    required String value,
    required Color iconColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: iconColor),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerCard(OrderModel order) {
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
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
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        order.id,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '• Pelanggan',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  order.customerName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (order.customerPhone.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    order.customerPhone,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (order.customerPhone.isNotEmpty)
            Container(
              width: 40,
              height: 40,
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
                  _showSnackBar(
                    'Menghubungi ${order.customerName} (${order.customerPhone})...',
                    isError: false,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOrderDetailsCard(OrderModel order) {
    final String jenisUnit =
        order.tipeAc.isNotEmpty ? order.tipeAc : 'Standar / Split';
    final String merekUnit =
        order.merkAc.isNotEmpty ? order.merkAc : 'Sesuai Unit Pelanggan';
    final String pkUnit =
        order.kapasitasPk.isNotEmpty ? order.kapasitasPk : '1 PK';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.ac_unit_rounded,
                  size: 17,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Rincian Layanan & Unit AC',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (order.isScheduledOrder)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    order.incomingStatusBadgeText,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFFB45309),
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.badgeGreenBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${order.unitCount} Unit AC',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.badgeGreenText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBAE6FD)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LAYANAN DIPESAN',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  order.serviceTitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                _buildSpecRow(
                  label: 'Detail Unit AC',
                  value: order.acType.isNotEmpty
                      ? order.acType
                      : '$merekUnit • $jenisUnit • $pkUnit',
                ),
                const Divider(height: 16, color: AppColors.border),
                _buildSpecRow(
                  label: 'Merek / Jenis / PK',
                  value: '$merekUnit / $jenisUnit / $pkUnit',
                ),
                const Divider(height: 16, color: AppColors.border),
                _buildSpecRow(
                  label: 'Jumlah Unit',
                  value: '${order.unitCount} Unit',
                ),
                const Divider(height: 16, color: AppColors.border),
                _buildSpecRow(
                  label: 'Jadwal Pengerjaan',
                  value: order.time,
                  highlight: true,
                ),
                if (order.releaseEstimate.isNotEmpty) ...[
                  const Divider(height: 16, color: AppColors.border),
                  _buildSpecRow(
                    label: 'Estimasi Waktu Rilis',
                    value: order.releaseEstimate,
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Estimasi Biaya Servis',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Metode Pembayaran: ${order.paymentMethod.toUpperCase()}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                Text(
                  order.price,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF059669),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecRow({
    required String label,
    required String value,
    bool highlight = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: highlight ? AppColors.primary : AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAddressDetailCard(OrderModel order) {
    final bool hasCoords = order.latitude != null && order.longitude != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  size: 17,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Alamat & Titik Tujuan Pelanggan',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            order.address,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.4,
            ),
          ),
          if (order.landmark.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                'Patokan: ${order.landmark}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.pin_drop_outlined,
                size: 14,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  hasCoords
                      ? 'Koordinat Pelanggan (lokasi_lat, lokasi_lng): ${order.latitude!.toStringAsFixed(6)}, ${order.longitude!.toStringAsFixed(6)}'
                      : 'Koordinat lokasi pelanggan belum dicantumkan pada pesanan ini.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerNotesCard(OrderModel order) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.assignment_outlined,
                size: 18,
                color: Color(0xFFD97706),
              ),
              const SizedBox(width: 8),
              Text(
                'Keluhan / Catatan Pelanggan',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEFCE8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFEF08A)),
            ),
            child: Text(
              order.notes,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF713F12),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionSheet(OrderModel order, bool hasActiveOrder) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: AppColors.border, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasActiveOrder)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: Color(0xFFD97706),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _orderState.hasUnpaidOrder
                            ? 'Anda masih memiliki pesanan selesai yang belum lunas. Konfirmasikan pembayaran terlebih dahulu sebelum menerima pesanan baru.'
                            : 'Anda masih memiliki 1 pesanan aktif. Selesaikan dan lunasi terlebih dahulu sebelum menerima pesanan baru.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  flex: 4,
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _isAccepting ? null : _handleRejectOrder,
                      icon: const Icon(Icons.close_rounded, size: 17),
                      label: Text(
                        'Tolak',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.badgeRedText,
                        backgroundColor: const Color(0xFFFEF2F2),
                        side: const BorderSide(
                          color: Color(0xFFFCA5A5),
                          width: 1.3,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 6,
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: (_isAccepting || hasActiveOrder)
                          ? null
                          : _handleAcceptOrder,
                      icon: _isAccepting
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
                        _isAccepting ? 'Memproses...' : 'Terima Pesanan',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        disabledBackgroundColor: hasActiveOrder
                            ? const Color(0xFFE2E8F0)
                            : AppColors.primary.withValues(alpha: 0.6),
                        disabledForegroundColor: hasActiveOrder
                            ? AppColors.textSecondary
                            : Colors.white,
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
          ],
        ),
      ),
    );
  }
}
