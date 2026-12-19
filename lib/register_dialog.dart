import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class RegisterDialog extends StatefulWidget {
  final Function(String username) onRegisterSuccess;

  const RegisterDialog({super.key, required this.onRegisterSuccess});

  @override
  State<RegisterDialog> createState() => _RegisterDialogState();
}

class _RegisterDialogState extends State<RegisterDialog> {
  final _userController = TextEditingController();
  final _emailController = TextEditingController();
  final _passController = TextEditingController();
  final _confirmPassController = TextEditingController();
  bool _isLoading = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  void dispose() {
    _userController.dispose();
    _emailController.dispose();
    _passController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.grey[900],
      title: const Text('สมัครสมาชิก',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _userController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'ชื่อผู้ใช้ (Username)',
                labelStyle: TextStyle(color: Colors.grey),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.grey)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'อีเมล (Email)',
                labelStyle: TextStyle(color: Colors.grey),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.grey)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passController,
              obscureText: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'รหัสผ่าน (Password)',
                labelStyle: TextStyle(color: Colors.grey),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.grey)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _confirmPassController,
              obscureText: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'ยืนยันรหัสผ่าน (Confirm Password)',
                labelStyle: TextStyle(color: Colors.grey),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.grey)),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
          onPressed: _isLoading
              ? null
              : () async {
                  if (_userController.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('❌ กรุณากรอกชื่อผู้ใช้')),
                    );
                    return;
                  }
                  if (_passController.text != _confirmPassController.text) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('❌ รหัสผ่านไม่ตรงกัน')),
                    );
                    return;
                  }
                  if (_emailController.text.isEmpty ||
                      _passController.text.length < 6) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              '❌ กรุณากรอกอีเมลและรหัสผ่านอย่างน้อย 6 ตัวอักษร')),
                    );
                    return;
                  }

                  setState(() => _isLoading = true);

                  try {
                    UserCredential creds =
                        await _auth.createUserWithEmailAndPassword(
                      email: _emailController.text.trim(),
                      password: _passController.text.trim(),
                    );

                    await _firestore
                        .collection('users')
                        .doc(creds.user!.uid)
                        .set({
                      'username': _userController.text.trim(),
                      'email': _emailController.text.trim(),
                      'isVip': false,
                      'createdAt': FieldValue.serverTimestamp(),
                    });

                    if (!mounted) return;
                    widget.onRegisterSuccess(_userController.text.trim());
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              '🎉 สมัครสมาชิกสำเร็จและเข้าสู่ระบบเรียบร้อย!')),
                    );
                  } on FirebaseAuthException catch (e) {
                    String message = 'เกิดข้อผิดพลาด';
                    if (e.code == 'email-already-in-use') {
                      message = 'อีเมลนี้ถูกใช้งานไปแล้ว';
                    } else if (e.code == 'invalid-email') {
                      message = 'รูปแบบอีเมลไม่ถูกต้อง';
                    } else if (e.code == 'weak-password') {
                      message = 'รหัสผ่านง่ายเกินไป';
                    }

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('❌ $message')),
                    );
                  } finally {
                    if (mounted) {
                      setState(() => _isLoading = false);
                    }
                  }
                },
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2))
              : const Text('สมัครสมาชิก',
                  style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
