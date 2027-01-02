import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import '../models/order_data.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'service_success_screen.dart';
import 'technician_home_screen.dart';

class ServiceSettlementScreen extends StatefulWidget {
  final OrderModel? order;

  const ServiceSettlementScreen({super.key, this.order});

  @override
  State<ServiceSettlementScreen> createState() =>
      _ServiceSettlementScreenState();
}

class _ServiceSettlementScreenState extends State<ServiceSettlementScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  late OrderModel _order;
  List<TemuanModel> _temuanList = <TemuanModel>[];
  bool _isLoading = false;
  bool _isConfirmingPayment = false;
  bool _isPaid = false;
  XFile? _proofImage;
  String _selectedMethod = 'qris';
  String? _qrisImageUrl;
  String? _qrisAuthToken;
  bool _isLoadingQris = true;
  bool _qrisLoadFailed = false;
  String? _paymentErrorMessage;

  @override
  void initState() {
    super.initState();
    _order = widget.order ?? OrderState().incomingOrder;
    _temuanList = List<TemuanModel>.from(_order.temuanList);
    _isPaid = _order.isPaid;
    _selectedMethod = _order.isCashPayment ? 'tunai' : 'qris';
    _fetchQrisSettings(showLoading: true);
    _refreshSettlementData(showLoading: true);
  }

  double get _biayaUtama => _order.biayaUtama;

  double get _biayaTambahanTotal {
    if (_order.biayaTambahanTotal > 0) return _order.biayaTambahanTotal;
    return _temuanList
        .where((t) => t.isApproved)
        .fold<double>(0.0, (sum, t) => sum + t.estimasiBiaya);
  }

  double get _biayaFinal {
    final double sum = _biayaUtama + _biayaTambahanTotal;
    if (_order.biayaFinal >= sum && _order.biayaFinal > 0) {
      return _order.biayaFinal;
    }
    return sum > 0 ? sum : _order.totalBiaya;
  }

  bool _isS3Host(Uri uri) {
    final String host = uri.host.toLowerCase();
    return host.contains('amazonaws.com') || host.contains('.s3.');
  }

  bool _hasSignedUrlParams(Uri uri) {
    return uri.queryParameters.keys.any((String k) {
      final String lower = k.toLowerCase();
      return lower.startsWith('x-amz-') ||
          lower == 'signature' ||
          lower == 'awsaccesskeyid';
    });
  }

  bool _isRawUnsignedS3Url(Uri uri) {
    return _isS3Host(uri) && !_hasSignedUrlParams(uri);
  }

  String? _buildVersionedQrisUrl(String? rawUrl, String? updatedAt) {
    final String trimmedUrl = (rawUrl ?? '').trim();
    if (trimmedUrl.isEmpty) return null;

    final String resolvedUrl = ApiConfig.resolveUrl(trimmedUrl);
    if (resolvedUrl.isEmpty) return null;

    final Uri? parsed = Uri.tryParse(resolvedUrl);
    if (parsed == null) return resolvedUrl;

    // Jangan pernah menggunakan URL S3 mentah tanpa signature karena akan 403.
    if (_isRawUnsignedS3Url(parsed)) {
      return null;
    }

    // Jangan ubah query string pada presigned S3 URL agar signature tidak rusak (403).
    if (_isS3Host(parsed) || _hasSignedUrlParams(parsed)) {
      return resolvedUrl;
    }

    final String version = (updatedAt ?? '').trim();
    if (version.isEmpty) return resolvedUrl;

    return parsed.replace(
      queryParameters: <String, String>{
        ...parsed.queryParameters,
        'v': version,
      },
    ).toString();
  }

  Future<void> _fetchQrisSettings({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoadingQris = true;
        _qrisLoadFailed = false;
      });
    }

    final prefs = await SharedPreferences.getInstance();
    final String token = (prefs.getString('token') ?? '').trim();

    final result = await ApiService.getQrisSettings();
    if (!mounted) return;

    if (result.success && result.data != null) {
      final Map<String, dynamic> data = result.data!;
      final dynamic rawUpdatedAt = data['updated_at'];

      final List<dynamic> candidates = <dynamic>[
        data['qris_proxy_url'],
        data['proxy_url'],
        data['qris_image_url'],
        data['qris_url'],
        data['url'],
      ];

      String? safeUrl;
      bool sawRawS3 = false;
      for (final dynamic candidate in candidates) {
        final String str = (candidate ?? '').toString().trim();
        if (str.isEmpty) continue;
        final String resolved = ApiConfig.resolveUrl(str);
        final Uri? parsed = Uri.tryParse(resolved);
        if (parsed != null && _isRawUnsignedS3Url(parsed)) {
          sawRawS3 = true;
          continue;
        }
        safeUrl = _buildVersionedQrisUrl(str, rawUpdatedAt?.toString());
        if (safeUrl != null) break;
      }

      if (safeUrl == null && sawRawS3) {
        // Fallback ke endpoint proxy backend agar tidak memuat URL S3 mentah (403).
        safeUrl = _buildVersionedQrisUrl(
          '${ApiConfig.apiBaseUrl}/settings/qris/image',
          rawUpdatedAt?.toString(),
        );
      }

      setState(() {
        _qrisAuthToken = token.isNotEmpty ? token : null;
        _qrisImageUrl = safeUrl;
        _isLoadingQris = false;
        _qrisLoadFailed = safeUrl == null;
      });
    } else {
      setState(() {
        _qrisAuthToken = token.isNotEmpty ? token : null;
        _qrisImageUrl = null;
        _isLoadingQris = false;
        _qrisLoadFailed = true;
      });
    }
  }

  Future<void> _refreshSettlementData({bool showLoading = false}) async {
    final Future<void> qrisFuture = _fetchQrisSettings(showLoading: showLoading);
    if (_order.orderId <= 0) {
      await qrisFuture;
      return;
    }

    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    final results = await Future.wait([
      ApiService.getOrderDetail(orderId: _order.orderId),
      ApiService.getOrderTemuan(orderId: _order.orderId),
    ]);

    if (!mounted) return;

    final detailResult = results[0];
    final temuanResult = results[1];

    if (detailResult.success && detailResult.data != null) {
      _order = OrderModel.fromJson(detailResult.data!);
      OrderState().selectedOrder = _order;
      _isPaid = _order.isPaid;
    }

    if (temuanResult.success && temuanResult.data != null) {
      final dynamic rawItems = temuanResult.data!['items'];
      final List<TemuanModel> parsed = <TemuanModel>[];
      if (rawItems is List) {
        for (final item in rawItems) {
          if (item is Map<String, dynamic>) {
            parsed.add(TemuanModel.fromJson(item));
          } else if (item is Map) {
            parsed.add(
              TemuanModel.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
      _temuanList = parsed;
    }

    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _pickProofImage(ImageSource source) async {
    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (!mounted || picked == null) return;
      setState(() {
        _proofImage = picked;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal mengambil gambar bukti pembayaran.'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showChangePhotoSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Pilih Sumber Bukti Pembayaran',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined,
                    color: AppColors.primary),
                title: Text(
                  'Ambil Foto dari Kamera',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _pickProofImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined,
                    color: AppColors.primary),
                title: Text(
                  'Pilih Gambar dari Galeri',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _pickProofImage(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleConfirmPayment() async {
    if (_isConfirmingPayment || _order.orderId <= 0) return;

    setState(() {
      _isConfirmingPayment = true;
      _paymentErrorMessage = null;
    });

    try {
      final result = await ApiService.konfirmasiPembayaranTunai(
        orderId: _order.orderId,
        metode: _selectedMethod,
        buktiPembayaranPath: _proofImage?.path,
      );

      if (!mounted) return;

      if (result.success) {
        final String trxId =
            (result.data?['transaction_id'] ?? _order.transactionId).toString();
        setState(() {
          _isPaid = true;
          _order = _order.copyWith(
            paymentMethod: _selectedMethod,
            statusPembayaran: 'settlement',
            transactionId: trxId,
          );
        });
        OrderState().selectedOrder = _order;

        await _refreshSettlementData(showLoading: false);
        await ApiService.getDashboard().then((dash) {
          if (dash.success && dash.data != null) {
            OrderState().applyDashboardData(dash.data!);
          }
        });

        if (!mounted) return;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(result.message)),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        final String errorMsg = result.message.trim().isNotEmpty
            ? result.message.trim()
            : (result.statusCode == 422
                ? 'Data pembayaran belum valid atau belum lengkap. Periksa kembali metode dan bukti pembayaran.'
                : 'Gagal mengonfirmasi pembayaran.');
        setState(() {
          _paymentErrorMessage = errorMsg;
        });
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(errorMsg)),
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
          _isConfirmingPayment = false;
        });
      }
    }
  }

  void _navigateToHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const TechnicianHomeScreen(),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<TemuanModel> approvedTemuan =
        _temuanList.where((t) => t.isApproved).toList();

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
              'Rincian Tagihan & Pembayaran',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Order ID ${_order.id} • ${_order.statusLabel}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Segarkan Tagihan',
            onPressed: () => _refreshSettlementData(showLoading: true),
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppColors.primary,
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
        onRefresh: () => _refreshSettlementData(showLoading: false),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_isLoading) ...[
                const LinearProgressIndicator(
                  color: AppColors.primary,
                  backgroundColor: Color(0xFFE0F2FE),
                ),
                const SizedBox(height: 12),
              ],

              // 1. Customer Row & Notice
              _buildCustomerHeader(),

              const SizedBox(height: 16),

              // 2. Rincian Pekerjaan Selesai
              _buildCompletedJobsCard(approvedTemuan),

              const SizedBox(height: 16),

              // 3. Rincian Tagihan (biaya_utama, biaya_tambahan_total, biaya_final)
              _buildBillingDetailsCard(),

              const SizedBox(height: 16),

              // 4. QRIS Statis untuk di-scan pelanggan
              if (!_isPaid) ...[
                _buildStaticQrisCard(),
                const SizedBox(height: 16),
              ],

              // 5. Metode, Bukti Pembayaran & Konfirmasi Pembayaran
              _buildPaymentMethodCard(),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomActionBar(context),
      ),
    );
  }

  Widget _buildCustomerHeader() {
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
            children: [
              const Icon(
                Icons.person_outline_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _order.customerName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 15,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _order.address,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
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

  Widget _buildCompletedJobsCard(List<TemuanModel> approvedTemuan) {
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
                Icons.task_alt_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Pekerjaan Selesai',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Layanan Utama
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Layanan Utama',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _order.serviceTitle,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  OrderModel.formatRupiah(_biayaUtama),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),

          if (approvedTemuan.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...approvedTemuan.map(
              (t) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Temuan Tambahan (Disetujui)',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0284C7),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              t.deskripsi,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        t.formattedPrice,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBillingDetailsCard() {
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
          Text(
            'Rincian Tagihan Servis',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),

          // 1. biaya_utama
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Biaya Utama',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    OrderModel.formatRupiah(_biayaUtama),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // 2. biaya_tambahan_total
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Biaya Tambahan Total',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    OrderModel.formatRupiah(_biayaTambahanTotal),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 14),

          // 3. biaya_final (layout vertikal agar nominal jutaan tidak bertabrakan)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BIAYA FINAL (TOTAL TAGIHAN)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Total tagihan yang diselesaikan dari pelanggan',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    OrderModel.formatRupiah(_biayaFinal),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: -0.3,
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

  Widget _buildStaticQrisCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.qr_code_2_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'QRIS Statis AcPair',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Tunjukkan QRIS ini untuk di-scan pelanggan',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: _buildQrisImageContent(),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Nominal Tagihan: ${OrderModel.formatRupiah(_biayaFinal)}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQrisImageContent() {
    if (_isLoadingQris) {
      return _buildQrisLoadingPlaceholder();
    }

    if (_qrisLoadFailed || _qrisImageUrl == null) {
      return _buildQrisFallback();
    }

    Map<String, String>? imageHeaders;
    final Uri? parsedQris = Uri.tryParse(_qrisImageUrl!);
    final Uri? parsedApi = Uri.tryParse(ApiConfig.getBaseUrl());
    if (parsedQris != null &&
        parsedApi != null &&
        parsedQris.host == parsedApi.host &&
        _qrisAuthToken != null &&
        _qrisAuthToken!.isNotEmpty) {
      imageHeaders = <String, String>{
        'Authorization': 'Bearer $_qrisAuthToken',
        'Accept': 'image/*, */*',
      };
    }

    return Image.network(
      _qrisImageUrl!,
      headers: imageHeaders,
      height: 260,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return _buildQrisLoadingPlaceholder();
      },
      errorBuilder: (_, _, _) => _buildQrisFallback(),
    );
  }

  Widget _buildQrisLoadingPlaceholder() {
    return SizedBox(
      height: 260,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Memuat QRIS...',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQrisFallback() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.qr_code_2_rounded,
            size: 56,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 10),
          Text(
            'QRIS belum tersedia, silakan hubungi admin',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => _fetchQrisSettings(showLoading: true),
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: Text(
              'Muat Ulang',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodCard() {
    final String methodDisplay = _selectedMethod == 'qris'
        ? 'QRIS Statis'
        : (_selectedMethod == 'tunai'
            ? 'Tunai (Cash)'
            : _selectedMethod.toUpperCase());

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
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _selectedMethod == 'tunai'
                      ? Icons.payments_outlined
                      : Icons.qr_code_2_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Metode Pembayaran: $methodDisplay',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Status Pembayaran: ${_isPaid ? (_order.isSettlement ? 'Lunas (settlement)' : 'Lunas') : 'Belum Lunas'}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _isPaid
                            ? const Color(0xFF047857)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_isPaid)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF86EFAC)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF047857),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _order.isSettlement
                              ? 'Lunas (settlement) — Pembayaran sebesar ${OrderModel.formatRupiah(_biayaFinal)} telah diverifikasi.'
                              : 'Pembayaran sebesar ${OrderModel.formatRupiah(_biayaFinal)} telah dikonfirmasi lunas.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF065F46),
                          ),
                        ),
                        if (_order.transactionId.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Transaction ID: ${_order.transactionId}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF047857),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: Center(
                      child: Text(
                        'QRIS Statis',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    selected: _selectedMethod == 'qris',
                    onSelected: (_) {
                      setState(() => _selectedMethod = 'qris');
                    },
                    selectedColor: const Color(0xFFE0F2FE),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    label: Center(
                      child: Text(
                        'Tunai (Cash)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    selected: _selectedMethod == 'tunai',
                    onSelected: (_) {
                      setState(() => _selectedMethod = 'tunai');
                    },
                    selectedColor: const Color(0xFFE0F2FE),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Bukti Pembayaran (Opsional)',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            if (_proofImage == null)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isConfirmingPayment
                          ? null
                          : () => _pickProofImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 17),
                      label: Text(
                        'Kamera',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isConfirmingPayment
                          ? null
                          : () => _pickProofImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: Text(
                        'Galeri',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(_proofImage!.path),
                  height: 180,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          _isConfirmingPayment ? null : _showChangePhotoSheet,
                      icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                      label: Text(
                        'Ganti Foto',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isConfirmingPayment
                          ? null
                          : () => setState(() => _proofImage = null),
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: Text(
                        'Hapus Foto',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (_paymentErrorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppColors.error,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _paymentErrorMessage!,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: _isConfirmingPayment ? null : _handleConfirmPayment,
                icon: _isConfirmingPayment
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: Text(
                  _isConfirmingPayment
                      ? 'Mengonfirmasi...'
                      : 'Konfirmasi Pembayaran',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  disabledBackgroundColor:
                      AppColors.success.withValues(alpha: 0.6),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomActionBar(BuildContext context) {
    return Container(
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
              child: SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TechnicianHomeScreen(),
                      ),
                      (route) => false,
                    );
                  },
                  icon: const Icon(Icons.home_outlined, size: 18),
                  label: Text(
                    'Ke Beranda',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ServiceSuccessScreen(
                          orderId: _order.id,
                          customerName: _order.customerName,
                          totalAmount: OrderModel.formatRupiah(_biayaFinal),
                          mainServiceTitle: _order.serviceTitle,
                          mainServicePrice:
                              OrderModel.formatRupiah(_biayaUtama),
                          additionalServiceTitle: _biayaTambahanTotal > 0
                              ? 'Total Temuan Tambahan'
                              : '-',
                          additionalServicePrice:
                              OrderModel.formatRupiah(_biayaTambahanTotal),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.receipt_long_rounded, size: 18),
                  label: Text(
                    'Lihat Bukti Selesai',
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
                      borderRadius: BorderRadius.circular(10),
                    ),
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
