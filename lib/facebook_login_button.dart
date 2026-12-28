import 'package:flutter/material.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class FacebookLoginButton extends StatelessWidget {
  const FacebookLoginButton({Key? key}) : super(key: key);

  Future<void> _handleFacebookLogin(BuildContext context) async {
    try {
      final LoginResult result = await FacebookAuth.instance.login();

      if (result.status == LoginStatus.success) {
        final AccessToken accessToken = result.accessToken!;
        final OAuthCredential credential =
            FacebookAuthProvider.credential(accessToken.token);

        // ล็อกอินเข้า Firebase Authentication
        UserCredential userCredential =
            await FirebaseAuth.instance.signInWithCredential(credential);
        User? user = userCredential.user;

        if (user != null) {
          // ตรวจสอบและบันทึกข้อมูลลง Firestore (คอลเลกชัน users) ถ้ายังไม่มี
          final userDocRef =
              FirebaseFirestore.instance.collection('users').doc(user.uid);
          final userDoc = await userDocRef.get();

          if (!userDoc.exists) {
            await userDocRef.set({
              'uid': user.uid,
              'email': user.email ?? '',
              'displayName': user.displayName ??
                  user.email?.split('@')[0] ??
                  'Facebook User',
              'isVip': false,
              'vipExpireDate': null,
              'selectedAvatar': 'avatar_1',
              'createdAt': FieldValue.serverTimestamp(),
            });
          }
        }

        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('เข้าสู่ระบบด้วย Facebook สำเร็จ')),
        );
      } else if (result.status == LoginStatus.cancelled) {
        print('ผู้ใช้ยกเลิกการเข้าสู่ระบบ');
      } else {
        print('เกิดข้อผิดพลาด: ${result.message}');
      }
    } catch (e) {
      print('เกิดข้อผิดพลาด: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: () => _handleFacebookLogin(context),
      icon: const Icon(Icons.facebook, color: Colors.white),
      label: const Text('เข้าสู่ระบบด้วย Facebook',
          style: TextStyle(color: Colors.white)),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF1877F2),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    );
  }
}
