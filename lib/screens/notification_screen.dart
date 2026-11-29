import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/order_data.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'service_execution_screen.dart';
import 'service_settlement_screen.dart';
import 'work_activity_screen.dart';

class _NotificationVisualPalette {
  final IconData icon;
  final Color accentColor;
  final Color iconBgColor;
  final Color borderColor;

  const _NotificationVisualPalette({
    required this.icon,
    required this.accentColor,
    required this.iconBgColor,
    required this.borderColor,
  });
}

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  final ScrollController _scrollController = ScrollController();
  final Set<String> _locallyReadKeys = <String>{};
  List<NotificationModel> _notifications = <NotificationModel>[];
  bool _isLoading = true;
  bool _isOpeningOrder = false;
  bool _isScrolled = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _fetchNotifications(showLoading: true);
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

  String _keyForItem(NotificationModel item, int index) {
    return ApiService.buildNotificationStorageKey(
      id: item.id,
      orderId: item.orderId,
      judul: item.judul,
      waktu: item.waktu.isNotEmpty ? item.waktu : '$index',
    );
  }

  bool _isItemRead(NotificationModel item, int index) {
    if (item.isRead) return true;
    if (_locallyReadKeys.contains(_keyForItem(item, index))) return true;
    final List<String> modelKeys = ApiService.buildNotificationKeysForModel(
      item,
      index: index,
    );
    return modelKeys.any((k) => _locallyReadKeys.contains(k));
  }

  Future<void> _markItemAsRead(NotificationModel item, int index) async {
    final String key = _keyForItem(item, index);
    final List<String> modelKeys = ApiService.buildNotificationKeysForModel(
      item,
      index: index,
    );
    setState(() {
      _locallyReadKeys.add(key);
      _locallyReadKeys.addAll(modelKeys);
    });
    await ApiService.markAllNotificationsAsRead(
      keys: <String>[key, ...modelKeys],
      notificationIds: item.id > 0 ? <int>[item.id] : const <int>[],
    );
    await ApiService.markNotificationAsRead(
      notificationId: item.id,
      orderId: item.orderId,
      judul: item.judul,
      pesan: item.pesan,
      waktu: item.waktu.isNotEmpty ? item.waktu : '$index',
      customKey: key,
    );
  }

  Future<void> _markAllAsRead() async {
    if (_notifications.isEmpty) return;
    HapticFeedback.lightImpact();

    final List<String> allKeys = <String>[];
    final List<int> allIds = <int>[];
    setState(() {
      for (int i = 0; i < _notifications.length; i++) {
        final item = _notifications[i];
        final key = _keyForItem(item, i);
        final modelKeys = ApiService.buildNotificationKeysForModel(
          item,
          index: i,
        );
        _locallyReadKeys.add(key);
        _locallyReadKeys.addAll(modelKeys);
        allKeys.add(key);
        allKeys.addAll(modelKeys);
        if (item.id > 0) {
          allIds.add(item.id);
        }
      }
    });

    await ApiService.markAllNotificationsAsRead(
      keys: allKeys,
      notificationIds: allIds,
    );
  }

  Future<void> _persistViewedNotificationsToCache(
    List<NotificationModel> items,
  ) async {
    if (items.isEmpty) return;
    final List<String> seenKeys = <String>[];
    final List<int> seenIds = <int>[];
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      seenKeys.add(_keyForItem(item, i));
      seenKeys.addAll(
        ApiService.buildNotificationKeysForModel(item, index: i),
      );
      if (item.id > 0) {
        seenIds.add(item.id);
      }
    }
    await ApiService.markAllNotificationsAsRead(
      keys: seenKeys,
      notificationIds: seenIds,
    );
  }

  Future<void> _fetchNotifications({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final int currentTechId = OrderState().technician.id;
    final int? userIdParam = currentTechId > 0 ? currentTechId : null;

    // Ambil cache kunci notifikasi yang sudah pernah dilihat/dibaca terlebih dahulu
    final Set<String> storedReadKeys = await ApiService.getReadNotificationKeys(
      userId: userIdParam,
    );
    final ApiResponse result = await ApiService.getNotifications(
      userId: userIdParam,
    );
    if (!mounted) return;

    if (result.success && result.data != null) {
      final dynamic rawItems = result.data!['items'];
      final List<NotificationModel> parsed = <NotificationModel>[];
      if (rawItems is List) {
        for (final item in rawItems) {
          if (item is Map<String, dynamic>) {
            parsed.add(NotificationModel.fromJson(item));
          } else if (item is Map) {
            parsed.add(
              NotificationModel.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
      setState(() {
        _locallyReadKeys.addAll(storedReadKeys);
        _notifications = parsed;
        _isLoading = false;
        _errorMessage = null;
      });

      // Begitu halaman notifikasi dibuka & daftar notifikasi telah dilihat oleh teknisi,
      // langsung simpan ke cache persisten (SharedPreferences) agar lencana merah di Beranda
      // hilang dan tidak muncul lagi saat teknisi logout lalu login ulang.
      await _persistViewedNotificationsToCache(parsed);
    } else {
      setState(() {
        _locallyReadKeys.addAll(storedReadKeys);
        _isLoading = false;
        _errorMessage = result.message;
      });
    }
  }

  Future<void> _openRelatedOrder(NotificationModel item) async {
    final int? orderId = item.orderId;
    if (orderId == null || orderId <= 0 || _isOpeningOrder) return;

    setState(() {
      _isOpeningOrder = true;
    });

    try {
      final result = await ApiService.getOrderDetail(orderId: orderId);
      if (!mounted) return;

      if (result.success && result.data != null) {
        final order = OrderModel.fromJson(result.data!);
        OrderState().selectedOrder = order;

        if (order.isCompleted) {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ServiceSettlementScreen(order: order),
            ),
          );
        } else if (order.isWorking) {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ServiceExecutionScreen(order: order),
            ),
          );
        } else {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => WorkActivityScreen(
                initialTab: order.isCancelled ? 1 : 0,
              ),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isOpeningOrder = false;
        });
      }
    }
  }

  _NotificationVisualPalette _paletteForNotification(NotificationModel item) {
    final String t = '${item.tipe} ${item.judul} ${item.pesan}'.toLowerCase();
    if (t.contains('bayar') || t.contains('lunas') || t.contains('payment')) {
      return const _NotificationVisualPalette(
        icon: Icons.payments_outlined,
        accentColor: Color(0xFF10B981),
        iconBgColor: Color(0xFFDCFCE7),
        borderColor: Color(0xFF86EFAC),
      );
    }
    if (t.contains('temuan') || t.contains('biaya')) {
      return const _NotificationVisualPalette(
        icon: Icons.build_circle_outlined,
        accentColor: Color(0xFFD97706),
        iconBgColor: Color(0xFFFEF3C7),
        borderColor: Color(0xFFFDE68A),
      );
    }
    if (t.contains('selesai')) {
      return const _NotificationVisualPalette(
        icon: Icons.check_circle_outline_rounded,
        accentColor: Color(0xFF059669),
        iconBgColor: Color(0xFFDCFCE7),
        borderColor: Color(0xFF86EFAC),
      );
    }
    if (t.contains('batal') || t.contains('tolak')) {
      return const _NotificationVisualPalette(
        icon: Icons.cancel_outlined,
        accentColor: Color(0xFFEF4444),
        iconBgColor: Color(0xFFFEF2F2),
        borderColor: Color(0xFFFECACA),
      );
    }
    if (t.contains('order') || t.contains('pesanan')) {
      return const _NotificationVisualPalette(
        icon: Icons.assignment_outlined,
        accentColor: Color(0xFF0066B2),
        iconBgColor: Color(0xFFE3F0FF),
        borderColor: Color(0xFF93C5FD),
      );
    }
    return const _NotificationVisualPalette(
      icon: Icons.notifications_none_rounded,
      accentColor: Color(0xFF0066B2),
      iconBgColor: Color(0xFFE3F0FF),
      borderColor: Color(0xFFBAE6FD),
    );
  }

  @override
  Widget build(BuildContext context) {
    int unreadCount = 0;
    for (int i = 0; i < _notifications.length; i++) {
      if (!_isItemRead(_notifications[i], i)) {
        unreadCount++;
      }
    }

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
              // Sticky Top Bar that reacts to scroll
              _buildStickyAppBar(unreadCount: unreadCount),

              // Notification List / Empty / Error Body
              Expanded(
                child: RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () => _fetchNotifications(showLoading: false),
                  child: _buildBody(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStickyAppBar({required int unreadCount}) {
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
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: Color(0xFF0F172A),
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 2),
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: unreadCount > 0
                            ? const Color(0xFFE3F0FF)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        unreadCount > 0
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_none_rounded,
                        size: 18,
                        color: unreadCount > 0
                            ? const Color(0xFF0066B2)
                            : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Notifikasi',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    if (_isOpeningOrder)
                      const Padding(
                        padding: EdgeInsets.only(right: 12),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.primary,
                          ),
                        ),
                      )
                    else if (_notifications.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Material(
                          color: unreadCount > 0
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            onTap: unreadCount > 0 ? _markAllAsRead : null,
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: unreadCount > 0
                                      ? const Color(0xFFFECACA)
                                      : const Color(0xFFBBF7D0),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (unreadCount > 0) ...[
                                    Container(
                                      width: 6.5,
                                      height: 6.5,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppColors.error,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '$unreadCount',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.error,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    const Icon(
                                      Icons.done_all_rounded,
                                      size: 14,
                                      color: AppColors.error,
                                    ),
                                  ] else ...[
                                    const Icon(
                                      Icons.done_all_rounded,
                                      size: 14,
                                      color: Color(0xFF10B981),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${_notifications.length}',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF059669),
                                      ),
                                    ),
                                  ],
                                ],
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
          Container(
            height: 3,
            width: double.infinity,
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_errorMessage != null && _notifications.isEmpty) {
      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.all(22),
        children: [
          const SizedBox(height: 44),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: const Color(0xFFFECACA)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                      blurRadius: 28,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Container(
                      width: 82,
                      height: 82,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFEF2F2),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFFCA5A5),
                              width: 1.6,
                            ),
                          ),
                          child: const Icon(
                            Icons.error_outline_rounded,
                            size: 32,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          _fetchNotifications(showLoading: true);
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(
                          'Coba Lagi',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0066B2),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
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
      );
    }

    if (_notifications.isEmpty) {
      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.all(22),
        children: [
          const SizedBox(height: 54),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 34,
                  horizontal: 24,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: Colors.white, width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                      blurRadius: 28,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Container(
                      width: 88,
                      height: 88,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEAF3FF),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFBAE6FD),
                              width: 1.8,
                            ),
                          ),
                          child: const Icon(
                            Icons.notifications_off_outlined,
                            size: 32,
                            color: Color(0xFF0066B2),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Belum ada notifikasi',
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
                      'Semua pembaruan pesanan, persetujuan temuan, dan pembayaran akan tampil di sini.',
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
        ],
      );
    }

    return ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      itemCount: _notifications.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = _notifications[index];
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: _buildNotificationCard(item, index),
          ),
        );
      },
    );
  }

  Widget _buildNotificationCard(NotificationModel item, int index) {
    final bool hasOrder = item.orderId != null && item.orderId! > 0;
    final bool isRead = _isItemRead(item, index);
    final _NotificationVisualPalette palette = _paletteForNotification(item);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: isRead ? const Color(0xFFFDFEFF) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isRead
              ? const Color(0xFFE2E8F0)
              : palette.borderColor,
          width: isRead ? 1.1 : 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: isRead
                ? const Color(0xFF0F172A).withValues(alpha: 0.03)
                : palette.accentColor.withValues(alpha: 0.08),
            blurRadius: isRead ? 12 : 22,
            offset: Offset(0, isRead ? 4 : 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () async {
            HapticFeedback.selectionClick();
            await _markItemAsRead(item, index);
            if (hasOrder) {
              await _openRelatedOrder(item);
            }
          },
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Semantic Accent Pill for Real Notification Inbox Feel
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: isRead ? 3.5 : 4.5,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isRead
                        ? const Color(0xFFCBD5E1)
                        : palette.accentColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 11),
                // Category Icon Squircle + Live Dot Badge
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: palette.iconBgColor,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: palette.borderColor.withValues(alpha: 0.7),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        palette.icon,
                        color: palette.accentColor,
                        size: 22,
                      ),
                    ),
                    if (!isRead)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isRead) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 5,
                                right: 6,
                              ),
                              child: Container(
                                width: 7.5,
                                height: 7.5,
                                decoration: BoxDecoration(
                                  color: palette.accentColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ],
                          Expanded(
                            child: Text(
                              item.judul,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: isRead
                                    ? FontWeight.w700
                                    : FontWeight.w800,
                                color: const Color(0xFF0F172A),
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          if (hasOrder) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: palette.iconBgColor,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: palette.borderColor
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                              child: Text(
                                '#ORD-${item.orderId}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: palette.accentColor,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (item.pesan.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          item.pesan,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight:
                                isRead ? FontWeight.w500 : FontWeight.w600,
                            color: isRead
                                ? const Color(0xFF64748B)
                                : const Color(0xFF334155),
                            height: 1.4,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.access_time_rounded,
                                  size: 12.5,
                                  color: Color(0xFF64748B),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  item.waktu,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                                if (isRead) ...[
                                  const SizedBox(width: 5),
                                  const Icon(
                                    Icons.done_all_rounded,
                                    size: 13.5,
                                    color: Color(0xFF10B981),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (hasOrder)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFBFDBFE),
                                ),
                              ),
                              child: Text(
                                'Lihat Pesanan →',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
