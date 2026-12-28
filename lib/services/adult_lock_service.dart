// lib/services/adult_lock_service.dart
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AdultLockService {
  static const _hashKey = 'adult_pin_hash_v1';
  static const _saltKey = 'adult_pin_salt_v1';

  static String _hashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }

  static Future<bool> hasPin() async {
    final prefs = await SharedPreferences.getInstance();
    final hash = prefs.getString(_hashKey);
    return hash != null && hash.isNotEmpty;
  }

  static Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final salt = DateTime.now().microsecondsSinceEpoch.toString();
    final hash = _hashPin(pin.trim(), salt);
    await prefs.setString(_saltKey, salt);
    await prefs.setString(_hashKey, hash);
  }

  static Future<bool> verifyPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final salt = prefs.getString(_saltKey);
    final savedHash = prefs.getString(_hashKey);
    if (salt == null || savedHash == null) return false;
    return _hashPin(pin.trim(), salt) == savedHash;
  }

  static Future<void> clearPin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_saltKey);
    await prefs.remove(_hashKey);
  }
}
