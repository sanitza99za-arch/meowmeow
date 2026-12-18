// lib/app_dialogs.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app_theme.dart';

class AppDialogs {
  // แถบแจ้งเตือนด้านบน (เช่น ปัญหาอินเทอร์เน็ต)
  static void showTopBanner(BuildContext context, String message,
      {bool isError = true}) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.wifi_off : Icons.info_outline,
              color: Colors.white,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + kToolbarHeight,
          left: 10,
          right: 10,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 5),
      ),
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
