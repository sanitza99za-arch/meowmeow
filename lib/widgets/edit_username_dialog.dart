// lib/widgets/edit_username_dialog.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../app_theme.dart';

class EditUsernameDialog extends StatefulWidget {
  final String currentUsername;
  final AppThemeOption theme;
  final Function(String) onNameUpdated;

  const EditUsernameDialog({
    super.key,
    required this.currentUsername,
    required this.theme,
    required this.onNameUpdated,
  });

  @override
  State<EditUsernameDialog> createState() => _EditUsernameDialogState();
}

class _EditUsernameDialogState extends State<EditUsernameDialog> {
  late TextEditingController _controller;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentUsername);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // 📌 ปรับข้อความแจ้งเตือนให้ชัดเจนเรื่องการใช้ชื่อใหม่หรืออีเมลล็อกอิน
  void _showConfirmWarning(String newName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: const Text(
          '⚠️ ยืนยันการเปลี่ยนชื่อผู้ใช้?',
          style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'คุณกำลังเปลี่ยนชื่อผู้ใช้เป็น "$newName"\n\n'
          '• ครั้งต่อไปคุณต้องใช้ "ชื่อใหม่นี้" หรือ "อีเมล" ในการเข้าสู่ระบบ\n'
          '• ชื่อเดิมจะไม่สามารถนำมาใช้ล็อกอินได้อีก\n\n'
          'คุณต้องการดำเนินการต่อหรือไม่?',
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              Navigator.pop(context);
              _executeUsernameUpdate(newName);
            },
            child: const Text('ยืนยันเปลี่ยนชื่อ',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _onSavePressed() {
    String newName = _controller.text.trim();

    if (newName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ กรุณากรอกชื่อผู้ใช้')),
      );
      return;
    }

    if (newName == widget.currentUsername) {
      Navigator.pop(context);
      return;
    }

    _showConfirmWarning(newName);
  }

  Future<void> _executeUsernameUpdate(String newName) async {
    setState(() => _isLoading = true);

    try {
      // 🔍 เช็คว่าชื่อซ้ำกับคนอื่นไหม
      var querySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('username', isEqualTo: newName)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('❌ ชื่อนี้ถูกผู้อื่นใช้งานแล้ว กรุณาใช้ชื่ออื่น'),
            backgroundColor: Colors.redAccent,
          ),
        );
        setState(() => _isLoading = false);
        return;
      }

      User? user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await user.updateDisplayName(newName);

        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({'username': newName}, SetOptions(merge: true));

        widget.onNameUpdated(newName);

        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                '✅ เปลี่ยนชื่อสำเร็จ! โปรดใช้ชื่อใหม่หรืออีเมลในการล็อกอินครั้งถัดไป'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ ไม่สามารถเปลี่ยนชื่อผู้ใช้ได้ กรุณาลองใหม่อีกครั้ง'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = widget.theme.textColor;

    return AlertDialog(
      backgroundColor: Colors.grey[900],
      title: Text(
        'เปลี่ยนชื่อผู้ใช้',
        style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'ชื่อผู้ใช้ใหม่',
              labelStyle: TextStyle(color: Colors.grey),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.grey),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.redAccent),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '⚠️ หมายเหตุ: เมื่อเปลี่ยนชื่อต้องใช้ชื่อใหม่นี้ ในการล๊อคอินครั้งถัดไป หรือ ใช้อีเมล เดิมในการล็อกอิน',
            style: TextStyle(color: Colors.amber, fontSize: 11),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
          onPressed: _isLoading ? null : _onSavePressed,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Text('บันทึก', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
