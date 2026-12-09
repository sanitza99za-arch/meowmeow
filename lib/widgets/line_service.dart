import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class LineService {
  // 🔗 ใส่ลิงก์กลุ่ม LINE OpenChat ของคุณตรงนี้
  static const String groupUrl =
      'https://line.me/ti/g2/hoLgnB1cB-CCmQ86FddAw85QirMLspSqS-g7zw';

  static Future<void> launchGroup(BuildContext context) async {
    final Uri url = Uri.parse(groupUrl);
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Could not launch $url');
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ไม่สามารถเปิดลิงก์กลุ่ม LINE ได้')),
      );
    }
  }
}
