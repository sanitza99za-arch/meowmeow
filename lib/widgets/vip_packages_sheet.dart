import 'package:flutter/material.dart';
import '../payment_screen.dart';

class VipPackagesSheet extends StatelessWidget {
  const VipPackagesSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.workspace_premium, color: Colors.amber, size: 28),
              SizedBox(width: 10),
              Text(
                'เลือกแพ็กเกจ VIP ของคุณ',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 15),

          // แพ็กเกจที่ 1: 7 วัน - 15 บาท
          _buildPackageCard(
            context,
            title: 'แพ็กเกจ 7 วัน (ทดลองใช้งาน)',
            price: '15 บาท',
            days: 7,
            color: Colors.purpleAccent,
          ),
          const SizedBox(height: 10),

          // แพ็กเกจที่ 2: 30 วัน - 40 บาท
          _buildPackageCard(
            context,
            title: 'แพ็กเกจ 30 วัน (ยอดนิยม 🔥)',
            price: '40 บาท',
            days: 30,
            color: Colors.blueAccent,
          ),
          const SizedBox(height: 10),

          // แพ็กเกจที่ 3: 60 วัน - 75 บาท
          _buildPackageCard(
            context,
            title: 'แพ็กเกจ 60 วัน (นิยมมาก ✨)',
            price: '75 บาท',
            days: 60,
            color: Colors.greenAccent,
          ),
          const SizedBox(height: 10),

          // แพ็กเกจที่ 4: 90 วัน - 110 บาท
          _buildPackageCard(
            context,
            title: 'แพ็กเกจ 90 วัน (ยอดฮิต 🔥)',
            price: '110 บาท',
            days: 90,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 10),

          // แพ็กเกจที่ 5: 365 วัน - 420 บาท
          _buildPackageCard(
            context,
            title: 'แพ็กเกจ 365 วัน (คุ้มสุดๆ 👑)',
            price: '420 บาท',
            days: 365,
            color: Colors.amber,
          ),

          const SizedBox(height: 15),
        ],
      ),
    );
  }

  Widget _buildPackageCard(
    BuildContext context, {
    required String title,
    required String price,
    required int days,
    required Color color,
  }) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => PaymentScreen(selectedDays: days),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.grey[850],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.5), width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16)),
                const SizedBox(height: 4),
                const Text('ปลดล็อก หนัง และ ซีรีส์ พรีเมียมทั้งหมด',
                    style: TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(8)),
              child: Text(price,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
