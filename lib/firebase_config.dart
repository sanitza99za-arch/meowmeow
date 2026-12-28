// lib/firebase_config.dart
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    return web;
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCZ9IRYZSOpOgW-SWpHktkIaKDm63r7V5U',
    appId: '1:925208054118:web:aa86529dab045f504160a7',
    messagingSenderId: '925208054118',
    projectId: 'sreies-a4dc4',
    authDomain: 'sreies-a4dc4.firebaseapp.com',
    storageBucket: 'sreies-a4dc4.appspot.com',
    measurementId: 'G-KW2757Q11N',
  );
}

class FirebaseSetup {
  static Future<void> initialize() async {
    if (kIsWeb) {
      // สำหรับรันบนเว็บ (FlutLab) ใช้ options ที่กำหนดไว้
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } else {
      // สำหรับแพลตฟอร์มมือถือทั่วไป
      await Firebase.initializeApp();
    }
  }
}
