import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class VipStatusResult {
  final bool isVip;
  final DateTime? expireDate;

  const VipStatusResult({
    required this.isVip,
    this.expireDate,
  });
}

class VipService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static Future<VipStatusResult> getVipStatus() async {
    final User? user = _auth.currentUser;
    if (user == null) {
      return const VipStatusResult(isVip: false);
    }

    try {
      final DocumentSnapshot userDoc =
          await _firestore.collection('users').doc(user.uid).get();

      final dynamic rawData = userDoc.data();
      if (!userDoc.exists || rawData is! Map) {
        return const VipStatusResult(isVip: false);
      }

      bool vip = rawData['isVip'] == true;
      final dynamic rawExpiry = rawData['vipExpireDate'];
      final DateTime? expiryDate =
          rawExpiry is Timestamp ? rawExpiry.toDate() : null;

      if (vip) {
        if (expiryDate == null) {
          return const VipStatusResult(isVip: false);
        }

        final DateTime now = DateTime.now();
        if (now.isAfter(expiryDate)) {
          vip = false;
          await _firestore.collection('users').doc(user.uid).update({
            'isVip': false,
          });
        }
      }

      return VipStatusResult(
        isVip: vip,
        expireDate: expiryDate,
      );
    } catch (e) {
      debugPrint('VipService Error: $e');
      return const VipStatusResult(isVip: false);
    }
  }

  static Future<bool> checkAndUpdateVipStatus() async {
    final result = await getVipStatus();
    return result.isVip;
  }
}
