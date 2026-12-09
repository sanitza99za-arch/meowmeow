import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LoginDialog extends StatefulWidget {
  final VoidCallback onLoginSuccess;

  const LoginDialog({super.key, required this.onLoginSuccess});

  @override
  State<LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<LoginDialog> {
  final _emailOrUserCtrl = TextEditingController();
  final _passController = TextEditingController();
  bool _isLoading = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  void dispose() {
    _emailOrUserCtrl.dispose();
    _passController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.grey[900],
      title: const Text('เข้าสู่ระบบ',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _emailOrUserCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'อีเมล หรือ ชื่อผู้ใช้',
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
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
          onPressed: _isLoading
              ? null
              : () async {
                  String input = _emailOrUserCtrl.text.trim();
                  String password = _passController.text.trim();

                  if (input.isEmpty || password.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('❌ กรุณากรอกข้อมูลให้ครบถ้วน')),
                    );
                    return;
                  }

                  setState(() => _isLoading = true);

                  try {
                    String loginEmail = input;
                    if (!input.contains('@')) {
                      var querySnapshot = await _firestore
                          .collection('users')
                          .where('username', isEqualTo: input)
                          .limit(1)
                          .get();

                      if (querySnapshot.docs.isNotEmpty) {
                        loginEmail = querySnapshot.docs.first.data()['email'];
                      } else {
                        throw FirebaseAuthException(code: 'user-not-found');
                      }
                    }

                    await _auth.signInWithEmailAndPassword(
                      email: loginEmail,
                      password: password,
                    );

                    if (mounted) {
                      widget.onLoginSuccess();
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('ยินดีต้อนรับเข้าสู่ระบบ')),
                      );
                    }
                  } on FirebaseAuthException catch (_) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              '❌ ชื่อผู้ใช้/อีเมล หรือรหัสผ่านไม่ถูกต้อง')),
                    );
                  } finally {
                    if (mounted) setState(() => _isLoading = false);
                  }
                },
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2))
              : const Text('เข้าสู่ระบบ',
                  style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
