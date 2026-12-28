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
    const AppThemeOption(
      id: 'pastel_pink',
      name: 'ชมพูพาสเทลละมุน',
      backgroundColor: Color(0xFFFFEEEE),
      cardColor: Color(0xFFFFFFFF),
      accentColor: Color(0xFFE91E63),
      textColor: Color(0xFF333333),
      subtitleColor: Color(0xFF666666),
      lineColor: Color(0xFFFFCDD2),
    ),
    const AppThemeOption(
      id: 'pastel_blue',
      name: 'ฟ้าพาสเทลสดใส',
      backgroundColor: Color(0xFFE3F2FD),
      cardColor: Color(0xFFFFFFFF),
      accentColor: Color(0xFF1976D2),
      textColor: Color(0xFF333333),
      subtitleColor: Color(0xFF666666),
      lineColor: Color(0xFFBBDEFB),
    ),
    const AppThemeOption(
      id: 'pastel_green',
      name: 'เขียวมัทฉะละมุน',
      backgroundColor: Color(0xFFE8F5E9),
      cardColor: Color(0xFFFFFFFF),
      accentColor: Color(0xFF388E3C),
      textColor: Color(0xFF333333),
      subtitleColor: Color(0xFF666666),
      lineColor: Color(0xFFC8E6C9),
    ),
    const AppThemeOption(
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
    return themes.firstWhere(
      (theme) => theme.id == id,
      orElse: () => themes[0],
    );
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
      ..color = theme.accentColor.withValues(alpha: 0.25)
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    const double step = 36.0;
    final List<Offset> points = [];

    for (double i = 0; i < size.width; i += step) {
      for (double j = 0; j < size.height; j += step) {
        points.add(Offset(i, j));
      }
    }

    canvas.drawPoints(PointMode.points, points, paintDot);
  }

  @override
  bool shouldRepaint(covariant GridBackgroundPainter oldDelegate) {
    return oldDelegate.theme.id != theme.id;
  }
}
