// lib/widgets/profile_header.dart
import 'package:flutter/material.dart';

class ProfileHeader extends StatelessWidget {
  final String? username;
  final bool currentVip;
  final DateTime? vipExpiryDate;
  final String? selectedAvatar;
  final VoidCallback onAvatarTap;
  final VoidCallback? onEditNameTap;
  final IconData avatarIcon;
  final Color textColor;

  const ProfileHeader({
    super.key,
    required this.username,
    required this.currentVip,
    required this.vipExpiryDate,
    required this.selectedAvatar,
    required this.onAvatarTap,
    this.onEditNameTap,
    required this.avatarIcon,
    required this.textColor,
  });

  String _formatVipExpiryDateTime(DateTime expiry) {
    final int buddhistYear = expiry.year + 543;
    final String day = expiry.day.toString();
    final String month = expiry.month.toString();
    final String hour = expiry.hour.toString().padLeft(2, '0');
    final String minute = expiry.minute.toString().padLeft(2, '0');

    return 'VIP หมดอายุ: $day/$month/$buddhistYear เวลา $hour:$minute น.';
  }

  String _formatRemainingTime(DateTime expiry) {
    final Duration remaining = expiry.difference(DateTime.now());
    if (remaining.isNegative) {
      return 'หมดอายุแล้ว';
    }

    final int totalMinutes = remaining.inMinutes;
    final int days = totalMinutes ~/ (60 * 24);
    final int hours = (totalMinutes % (60 * 24)) ~/ 60;
    final int minutes = totalMinutes % 60;

    return 'เหลือเวลาอีก: $days วัน $hours ชม. $minutes นาที';
  }

  @override
  Widget build(BuildContext context) {
    final bool hasActiveVipExpiry = currentVip && vipExpiryDate != null;

    return Column(
      children: [
        Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 📌 กรอบเรืองแสงสีทองพรีเมียมรอบรูปโปรไฟล์ (เฉพาะ VIP)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: currentVip
                      ? const LinearGradient(
                          colors: [Color(0xFFFFD700), Color(0xFFFF8C00)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  boxShadow: currentVip
                      ? [
                          BoxShadow(
                            color: Colors.amber.withValues(alpha: 0.35),
                            blurRadius: 12,
                            spreadRadius: 2,
                          )
                        ]
                      : [],
                ),
                child: GestureDetector(
                  onTap: onAvatarTap,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircleAvatar(
                        radius: 50,
                        backgroundColor: Colors.grey[900],
                        child: Icon(
                          avatarIcon,
                          size: 60,
                          color: currentVip
                              ? const Color(0xFFFFD700)
                              : Colors.white70,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black, width: 2),
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // 📌 ป้ายสถานะมุมบนซ้าย (แสดงทั้ง VIP และ Free)
              Positioned(
                top: -6,
                left: -8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: currentVip
                        ? const LinearGradient(
                            colors: [Color(0xFFFFD700), Color(0xFFFF8C00)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : LinearGradient(
                            colors: [Colors.grey[700]!, Colors.grey[900]!],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.black, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        currentVip
                            ? Icons.workspace_premium
                            : Icons.person_outline,
                        size: 18,
                        color: currentVip ? Colors.black : Colors.white,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        currentVip ? 'VIP' : 'FREE',
                        style: TextStyle(
                          color: currentVip ? Colors.black : Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        Text(
          username != null
              ? 'ยินดีต้อนรับ'
              : (currentVip
                  ? 'คุณคือสมาชิกระดับ VIP 👑'
                  : 'สมาชิกทั่วไป (Free)'),
          style: TextStyle(
            color: textColor.withValues(alpha: 0.7),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (username != null) ...[
          const SizedBox(height: 4),
          Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Text(
                  username!,
                  style: TextStyle(
                    color: currentVip ? const Color(0xFFFFD700) : textColor,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (onEditNameTap != null)
                Positioned(
                  right: MediaQuery.of(context).size.width * 0.22,
                  child: InkWell(
                    onTap: onEditNameTap,
                    borderRadius: BorderRadius.circular(15),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.blueAccent.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.edit,
                        size: 16,
                        color: Colors.blueAccent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 5),
        Text(
          hasActiveVipExpiry
              ? _formatVipExpiryDateTime(vipExpiryDate!)
              : 'อัปเกรดเพื่อปลดล็อกคอนเทนต์ทั้งหมดแบบไม่จำกัด',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: textColor.withValues(alpha: 0.7),
            fontSize: 13,
          ),
        ),
        if (hasActiveVipExpiry) ...[
          const SizedBox(height: 2),
          Text(
            _formatRemainingTime(vipExpiryDate!),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: textColor.withValues(alpha: 0.85),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}
