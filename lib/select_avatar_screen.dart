import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class SelectAvatarScreen extends StatelessWidget {
  const SelectAvatarScreen({super.key});

  // รายการอวาตาร์จำลอง (เราเก็บรหัส หรือ index ไว้บันทึกลง Firestore)
  final List<Map<String, dynamic>> _avatars = const [
    {'id': 'avatar_1', 'icon': Icons.person, 'color': Colors.blue},
    {'id': 'avatar_2', 'icon': Icons.face, 'color': Colors.red},
    {'id': 'avatar_3', 'icon': Icons.flash_on, 'color': Colors.amber},
    {'id': 'avatar_4', 'icon': Icons.sports_esports, 'color': Colors.green},
    {
      'id': 'avatar_5',
      'icon': Icons.local_fire_department,
      'color': Colors.orange
    },
    {'id': 'avatar_6', 'icon': Icons.workspace_premium, 'color': Colors.purple},
  ];

  Future<void> _saveAvatar(BuildContext context, String avatarId) async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // บันทึกแค่รหัสสั้นๆ เช่น 'avatar_3' ลงใน Firestore (ไม่กินพื้นที่ 1 MB แน่นอน)
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({
        'selectedAvatar': avatarId,
      });

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('เปลี่ยนรูปโปรไฟล์สำเร็จ!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 1),
        ),
      );
      Navigator.pop(context, true); // ส่งค่ากลับว่าเปลี่ยนสำเร็จ
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('เกิดข้อผิดพลาด: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('เลือกรูปโปรไฟล์',
            style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: GridView.builder(
          itemCount: _avatars.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, // แสดงแถวละ 2 รูป
            crossAxisSpacing: 15,
            mainAxisSpacing: 15,
            childAspectRatio: 1,
          ),
          itemBuilder: (context, index) {
            var avatar = _avatars[index];
            return InkWell(
              onTap: () => _saveAvatar(context, avatar['id']),
              borderRadius: BorderRadius.circular(15),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.grey[900],
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: avatar['color'], width: 2),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 35,
                      backgroundColor: avatar['color'].withValues(alpha: 0.2),
                      child: Icon(avatar['icon'],
                          size: 40, color: avatar['color']),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'แบบที่ ${index + 1}',
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
