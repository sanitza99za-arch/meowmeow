// lib/widgets/profile_menu_tile.dart
import 'package:flutter/material.dart';

class ProfileMenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? iconColor;
  final Color? textColor; // 👈 เพิ่มตัวเลือกรับสีตัวหนังสือ
  final Widget? trailing;
  final VoidCallback onTap;

  const ProfileMenuTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.iconColor,
    this.textColor,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // ถ้าไม่ได้ส่งสีมา ให้ใช้สีเข้ม (Colors.black87) เป็นค่าเริ่มต้นเพื่อให้ตัดกับพื้นหลังพาสเทล
    final activeTextColor = textColor ?? Colors.black87;
    final activeIconColor = iconColor ?? activeTextColor;

    return ListTile(
      leading: Icon(icon, color: activeIconColor),
      title: Text(
        title,
        style: TextStyle(
          color: activeTextColor,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: TextStyle(
                color: activeTextColor
                    .withOpacity(0.7), // ใช้สีตามธีมแบบโปร่งแสงเล็กน้อย
                fontSize: 12,
              ),
            )
          : null,
      trailing: trailing ??
          Icon(Icons.arrow_forward_ios,
              size: 16, color: activeTextColor.withOpacity(0.5)),
      onTap: onTap,
    );
  }
}
