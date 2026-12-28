// lib/app_dialogs.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app_theme.dart';

class AppDialogs {
  // แถบแจ้งเตือนด้านบน (รองรับทั้งเน็ตมีปัญหาและแจ้งเตือนหมวด 18+)
  static void showTopBanner(
    BuildContext context,
    String message, {
    bool isError = true,
    IconData? icon,
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 4),
  }) {
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.removeCurrentSnackBar();

    final Color bgColor = backgroundColor ??
        (isError ? Colors.red.shade700 : Colors.green.shade700);
    final IconData leadingIcon =
        icon ?? (isError ? Icons.wifi_off : Icons.info_outline);

    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(leadingIcon, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: bgColor,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: duration,
      ),
    );
  }

  static void showAdultLockBanner(
    BuildContext context, {
    String message = 'หมวด 18+ ถูกล็อกไว้ กรุณากรอกรหัส PIN เพื่อเข้าชม',
  }) {
    showTopBanner(
      context,
      message,
      isError: false,
      icon: Icons.lock_rounded,
      backgroundColor: Colors.amber.shade900,
      duration: const Duration(seconds: 3),
    );
  }

  static Future<void> _openUpdateLink(
      BuildContext context, String rawUrl) async {
    final cleanedUrl = rawUrl.trim();
    final uri = Uri.tryParse(cleanedUrl);

    if (cleanedUrl.isEmpty ||
        uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ลิงก์อัปเดตไม่ถูกต้อง กรุณาตรวจสอบ update_url'),
          ),
        );
      }
      return;
    }

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ไม่สามารถเปิดหน้าดาวน์โหลดได้'),
          ),
        );
      }
    } catch (e) {
      debugPrint('Launch Update URL Error: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('เกิดข้อผิดพลาดในการเปิดลิงก์อัปเดต'),
          ),
        );
      }
    }
  }

  // หน้าต่างบังคับอัปเดตแอป (Force Update Dialog)
  static void showForceUpdate(
      BuildContext context, AppThemeOption theme, String url) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: theme.cardColor,
          title: Row(
            children: [
              Icon(Icons.system_update, color: theme.accentColor),
              const SizedBox(width: 10),
              Text(
                'ต้องทำการอัปเดตแอป',
                style: TextStyle(color: theme.textColor, fontSize: 18),
              ),
            ],
          ),
          content: Text(
            'แอปเวอร์ชันปัจจุบันของคุณเก่าเกินไป กรุณาอัปเดตเป็นเวอร์ชันล่าสุดเพื่อใช้งานต่อ',
            style: TextStyle(color: theme.subtitleColor, fontSize: 14),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.accentColor,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () async {
                  await _openUpdateLink(dialogContext, url);
                },
                child: const Text(
                  'อัปเดตทันที',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
