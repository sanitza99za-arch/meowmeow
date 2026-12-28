// lib/device_manager.dart
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceManager {
  static const String _sessionKey = 'app_unique_device_token_v3';
  static const int _maxDevices = 4;

  static Future<String> _getSessionToken() async {
    final prefs = await SharedPreferences.getInstance();
    final String? existing = prefs.getString(_sessionKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final String created =
        'device_uuid_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(999999999)}';
    await prefs.setString(_sessionKey, created);
    return created;
  }

  static DocumentReference _getDeviceDocRef(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('device_control')
        .doc('session_info');
  }

  static Future<void> checkAndRegisterDevice() async {
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final String sessionToken = await _getSessionToken();
      final DocumentReference docRef = _getDeviceDocRef(user.uid);
      final DocumentSnapshot doc = await docRef.get();

      final List<String> devices = <String>[];
      if (doc.exists) {
        final dynamic rawData = doc.data();
        if (rawData is Map) {
          final dynamic rawList = rawData['active_devices'];
          if (rawList is List) {
            for (final item in rawList) {
              if (item is String &&
                  item.isNotEmpty &&
                  !devices.contains(item)) {
                devices.add(item);
              }
            }
          }
        }
      }

      if (devices.contains(sessionToken)) {
        return;
      }

      while (devices.length >= _maxDevices) {
        devices.removeAt(0);
      }

      devices.add(sessionToken);

      await docRef.set({
        'active_devices': devices,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('DeviceManager checkAndRegisterDevice error: $e');
    }
  }

  static Stream<bool> watchDeviceSession() async* {
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      yield true;
      return;
    }

    final String sessionToken = await _getSessionToken();
    final DocumentReference docRef = _getDeviceDocRef(user.uid);

    yield* docRef.snapshots().map((snapshot) {
      if (!snapshot.exists) return true;

      final dynamic rawData = snapshot.data();
      if (rawData is! Map) return true;

      final dynamic rawList = rawData['active_devices'];
      if (rawList is! List) return true;

      final List<String> devices =
          rawList.whereType<String>().where((id) => id.isNotEmpty).toList();

      if (devices.contains(sessionToken)) {
        return true;
      }

      if (devices.length < _maxDevices) {
        return true;
      }

      return false;
    });
  }
}
