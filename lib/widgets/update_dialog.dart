import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_theme.dart';

void showForceUpdateDialog(
    BuildContext context, String url, AppThemeOption theme) {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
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
                final trimmed = url.trim();
                final uri = Uri.tryParse(trimmed);
                if (uri == null || !uri.hasScheme) return;

                try {
                  final launched = await launchUrl(
                    uri,
                    mode: LaunchMode.externalApplication,
                  );
                  if (!launched && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('ไม่สามารถเปิดลิงก์อัปเดตได้'),
                      ),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('เกิดข้อผิดพลาดขณะเปิดลิงก์อัปเดต'),
                      ),
                    );
                  }
                }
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
