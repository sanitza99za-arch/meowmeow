// lib/app_theme.dart
import 'dart:ui';
import 'package:flutter/material.dart';

class AppThemeOption {
  final String id;
  final String name;
  final Color backgroundColor;
  final Color cardColor;
  final Color accentColor;
  final Color textColor;
  final Color subtitleColor;
  final Color lineColor;

  const AppThemeOption({
    required this.id,
    required this.name,
    required this.backgroundColor,
    required this.cardColor,
    required this.accentColor,
    required this.textColor,
    required this.subtitleColor,
    required this.lineColor,
  });

  static final List<AppThemeOption> themes = [
    AppThemeOption(
      id: 'pastel_pink',
      name: 'ชมพูพาสเทลละมุน',
      backgroundColor: Color(0xFFFFEEEE),
      cardColor: Color(0xFFFFFFFF),
      accentColor: Color(0xFFE91E63),
      textColor: Color(0xFF333333),
      subtitleColor: Color(0xFF666666),
      lineColor: Color(0xFFFFCDD2),
    ),
    AppThemeOption(
      id: 'pastel_blue',
      name: 'ฟ้าพาสเทลสดใส',
      backgroundColor: Color(0xFFE3F2FD),
      cardColor: Color(0xFFFFFFFF),
      accentColor: Color(0xFF1976D2),
      textColor: Color(0xFF333333),
      subtitleColor: Color(0xFF666666),
      lineColor: Color(0xFFBBDEFB),
    ),
    AppThemeOption(
      id: 'pastel_green',
      name: 'เขียวมัทฉะละมุน',
      backgroundColor: Color(0xFFE8F5E9),
      cardColor: Color(0xFFFFFFFF),
      accentColor: Color(0xFF388E3C),
      textColor: Color(0xFF333333),
      subtitleColor: Color(0xFF666666),
      lineColor: Color(0xFFC8E6C9),
    ),
    AppThemeOption(
      id: 'pastel_yellow',
      name: 'เหลืองครีมไข่หวาน',
      backgroundColor: Color(0xFFFFFDE7),
      cardColor: Color(0xFFFFFFFF),
      accentColor: Color(0xFFF57F17),
      textColor: Color(0xFF333333),
      subtitleColor: Color(0xFF666666),
      lineColor: Color(0xFFFFF9C4),
    ),
  ];

  static AppThemeOption getTheme(String id) {
    return themes.firstWhere((theme) => theme.id == id,
        orElse: () => themes[0]);
  }
}

// คลาสวาดพื้นหลังตาราง
class GridBackgroundPainter extends CustomPainter {
  final AppThemeOption theme;
  GridBackgroundPainter({required this.theme});

  @override
  void paint(Canvas canvas, Size size) {
    final paintBg = Paint()..color = theme.backgroundColor;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), paintBg);

    final paintDot = Paint()
      ..color = theme.accentColor.withOpacity(0.25)
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    const double step = 36.0;
    List<Offset> points = [];

    for (double i = 0; i < size.width; i += step) {
      for (double j = 0; j < size.height; j += step) {
        points.add(Offset(i, j));
      }
    }

    canvas.drawPoints(PointMode.points, points, paintDot);
  }

  @override
  bool shouldRepaint(covariant GridBackgroundPainter oldDelegate) {
    return true;
  }
}

// ฟังก์ชันแสดง Dialog 18+ ส่วนกลาง
void showAdultVpnDialog({
  required BuildContext context,
  required AppThemeOption theme,
  required VoidCallback onConfirm,
  required VoidCallback onCancel,
}) {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) {
      return AlertDialog(
        backgroundColor: theme.cardColor,
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: Colors.orange, size: 28),
            const SizedBox(width: 10),
            Text(
              'เข้าสู่หมวด 18+',
              style: TextStyle(color: theme.textColor, fontSize: 18),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('• ',
                    style: TextStyle(color: theme.subtitleColor, fontSize: 14)),
                Expanded(
                  child: Text(
                    'เนื้อหานี้สำหรับผู้มีอายุ 18 ปีขึ้นไป',
                    style: TextStyle(color: theme.subtitleColor, fontSize: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('• ',
                    style: TextStyle(color: theme.subtitleColor, fontSize: 14)),
                Icon(Icons.vpn_key, color: theme.accentColor, size: 16),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'คำแนะนำ: หากรูปภาพหน้าปกไม่แสดงหรือเล่นวิดีโอไม่ได้ กรุณาเปิด VPN ก่อนใช้งาน',
                    style: TextStyle(color: theme.subtitleColor, fontSize: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'คุณต้องการปลดล็อกเพื่อรับชมหรือไม่?',
              style: TextStyle(
                  color: theme.textColor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              onCancel();
            },
            child: Text('ยกเลิก',
                style: TextStyle(color: theme.subtitleColor, fontSize: 16)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: theme.accentColor),
            onPressed: () {
              Navigator.of(context).pop();
              onConfirm();
            },
            child: const Text('ตกลง',
                style: TextStyle(color: Colors.white, fontSize: 16)),
          ),
        ],
      );
    },
  );
}
