import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import 'order_detail_incoming_screen.dart';

class NotificationScreen extends StatelessWidget {
  const NotificationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Notifikasi',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          Row(
            children: [
              const Icon(
                Icons.notifications_active_outlined,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Notifikasi',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 1. Pesanan Baru
          _buildNotificationCard(
            context: context,
            icon: Icons.assignment_outlined,
            iconColor: AppColors.primary,
            iconBg: const Color(0xFFE0F2FE),
            title: 'Pesanan Baru',
            badgeText: 'Tugas Baru',
            badgeBg: const Color(0xFFE0F2FE),
            badgeColor: const Color(0xFF0284C7),
            description: 'Ada pesanan service AC baru dari Andi.',
            actionButton: SizedBox(
              height: 34,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const OrderDetailIncomingScreen(),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  'Lihat Pesanan',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // 2. Temuan Disetujui
          _buildNotificationCard(
            context: context,
            icon: Icons.check_circle_outline_rounded,
            iconColor: const Color(0xFF059669),
            iconBg: const Color(0xFFDCFCE7),
            title: 'Temuan Disetujui',
            badgeText: 'Disetujui',
            badgeBg: const Color(0xFFDCFCE7),
            badgeColor: const Color(0xFF047857),
            description: 'Pelanggan menyetujui biaya tambahan Rp50.000.',
          ),

          const SizedBox(height: 10),

          // 3. Temuan Ditolak
          _buildNotificationCard(
            context: context,
            icon: Icons.cancel_outlined,
            iconColor: const Color(0xFFDC2626),
            iconBg: const Color(0xFFFEE2E2),
            title: 'Temuan Ditolak',
            badgeText: 'Ditolak',
            badgeBg: const Color(0xFFFEE2E2),
            badgeColor: const Color(0xFFDC2626),
            description: 'Pelanggan menolak biaya tambahan yang diajukan.',
          ),

          const SizedBox(height: 10),

          // 4. Pembayaran Dikonfirmasi
          _buildNotificationCard(
            context: context,
            icon: Icons.account_balance_wallet_outlined,
            iconColor: const Color(0xFF0284C7),
            iconBg: const Color(0xFFE0F2FE),
            title: 'Pembayaran Dikonfirmasi',
            badgeText: 'Lunas',
            badgeBg: const Color(0xFFDCFCE7),
            badgeColor: const Color(0xFF047857),
            description: 'Pembayaran tunai telah dikonfirmasi oleh teknisi.',
          ),

          const SizedBox(height: 10),

          // 5. Servis Selesai
          _buildNotificationCard(
            context: context,
            icon: Icons.verified_outlined,
            iconColor: const Color(0xFF059669),
            iconBg: const Color(0xFFDCFCE7),
            title: 'Servis Selesai',
            badgeText: 'Normal',
            badgeBg: const Color(0xFFCCFBF1),
            badgeColor: const Color(0xFF0F766E),
            description: 'Pesanan servis AC berhasil diselesaikan.',
          ),

          const SizedBox(height: 10),

          // 6. Status Pesanan
          _buildNotificationCard(
            context: context,
            icon: Icons.more_horiz_rounded,
            iconColor: const Color(0xFFD97706),
            iconBg: const Color(0xFFFEF3C7),
            title: 'Status Pesanan',
            badgeText: 'Sedang Proses',
            badgeBg: const Color(0xFFFEF3C7),
            badgeColor: const Color(0xFFD97706),
            description:
                "Pesanan #ACP1024 berubah menjadi 'Sedang Dikerjakan'.",
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildNotificationCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String badgeText,
    required Color badgeBg,
    required Color badgeColor,
    required String description,
    Widget? actionButton,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeText,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
                if (actionButton != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: actionButton,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
