// lib/ad_vip_service.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:unity_ads_plugin/unity_ads_plugin.dart';

class AdVipClaimStatus {
  final bool step1Claimed;
  final bool step2Claimed;

  const AdVipClaimStatus({
    required this.step1Claimed,
    required this.step2Claimed,
  });
}

class AdVipWatchResult {
  final bool watched;
  final bool usedFallbackSmartlink;
  final int watchCount;
  final String message;

  const AdVipWatchResult({
    required this.watched,
    required this.usedFallbackSmartlink,
    required this.watchCount,
    required this.message,
  });
}

class AdVipClaimResult {
  final bool success;
  final String message;

  const AdVipClaimResult({
    required this.success,
    required this.message,
  });
}

class AdVipConfig {
  final bool enableRewardedSdk;
  final String smartlinkUrl;
  final String unityGameIdAndroid;
  final String unityGameIdIos;
  final String unityRewardedPlacementId;
  final bool unityTestMode;

  const AdVipConfig({
    required this.enableRewardedSdk,
    required this.smartlinkUrl,
    required this.unityGameIdAndroid,
    required this.unityGameIdIos,
    required this.unityRewardedPlacementId,
    required this.unityTestMode,
  });

  factory AdVipConfig.fromMap(Map<String, dynamic>? data) {
    final map = data ?? const <String, dynamic>{};

    final bool sdkEnabled =
        (map['enable_sdk_video'] ?? map['enableRewardedSdk']) == true;
    final String smartlink =
        (map['smartlink_url'] ?? map['smartlinkUrl'] ?? '').toString().trim();
    final String androidGameId =
        (map['unity_game_id'] ?? map['unityGameIdAndroid'] ?? '')
            .toString()
            .trim();
    final String iosGameId =
        (map['unity_game_id_ios'] ?? map['unityGameIdIos'] ?? '')
            .toString()
            .trim();
    final String placementId = (map['unity_placement_id'] ??
            map['unityRewardedPlacementId'] ??
            'Rewarded_Android')
        .toString()
        .trim();
    final bool testMode =
        (map['unity_test_mode'] ?? map['unityTestMode']) == true;

    return AdVipConfig(
      enableRewardedSdk: sdkEnabled,
      smartlinkUrl: smartlink,
      unityGameIdAndroid: androidGameId,
      unityGameIdIos: iosGameId,
      unityRewardedPlacementId: placementId,
      unityTestMode: testMode,
    );
  }
}

class AdVipService {
  static const int maxDailyWatchCount = 30;
  static const int step1TargetCount = 15;
  static const int step2TargetCount = 30;
  static const int rewardHoursPerStep = 1;

  static const String _prefDateKey = 'ad_vip_watch_date_v1';
  static const String _prefCountKey = 'ad_vip_watch_count_v1';

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static bool _unityInitialized = false;
  static String? _initializedGameId;

  static String _formatLocalDateKey(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static Future<SharedPreferences> _getPrefs() async {
    return SharedPreferences.getInstance();
  }

  static Future<int> getTodayWatchCount() async {
    final prefs = await _getPrefs();
    final todayKey = _formatLocalDateKey(DateTime.now());
    final savedDate = prefs.getString(_prefDateKey);

    if (savedDate != todayKey) {
      await prefs.setString(_prefDateKey, todayKey);
      await prefs.setInt(_prefCountKey, 0);
      return 0;
    }

    final count = prefs.getInt(_prefCountKey) ?? 0;
    return count < 0 ? 0 : count;
  }

  static Future<int> incrementTodayWatchCount() async {
    final prefs = await _getPrefs();
    final todayKey = _formatLocalDateKey(DateTime.now());
    final savedDate = prefs.getString(_prefDateKey);

    int current = 0;
    if (savedDate == todayKey) {
      current = prefs.getInt(_prefCountKey) ?? 0;
    }

    if (current >= maxDailyWatchCount) {
      await prefs.setString(_prefDateKey, todayKey);
      await prefs.setInt(_prefCountKey, maxDailyWatchCount);
      return maxDailyWatchCount;
    }

    final next = (current + 1).clamp(0, maxDailyWatchCount);
    await prefs.setString(_prefDateKey, todayKey);
    await prefs.setInt(_prefCountKey, next);
    return next;
  }

  static Future<AdVipConfig> getRemoteConfig() async {
    try {
      final snap =
          await _firestore.collection('app_config').doc('ad_vip_config').get();
      if (!snap.exists) {
        return AdVipConfig.fromMap(null);
      }
      return AdVipConfig.fromMap(snap.data());
    } catch (e) {
      debugPrint('AdVipService.getRemoteConfig error: $e');
      return AdVipConfig.fromMap(null);
    }
  }

  static Future<AdVipClaimStatus> getTodayClaimStatus() async {
    final user = _auth.currentUser;
    if (user == null) {
      return const AdVipClaimStatus(step1Claimed: false, step2Claimed: false);
    }

    try {
      final snap = await _firestore.collection('users').doc(user.uid).get();
      final data = snap.data();
      if (data == null) {
        return const AdVipClaimStatus(step1Claimed: false, step2Claimed: false);
      }

      final todayKey = _formatLocalDateKey(DateTime.now());
      final claimDate = (data['adVipClaimDate'] ?? '').toString();
      if (claimDate != todayKey) {
        return const AdVipClaimStatus(step1Claimed: false, step2Claimed: false);
      }

      return AdVipClaimStatus(
        step1Claimed: data['adVipStep1Claimed'] == true,
        step2Claimed: data['adVipStep2Claimed'] == true,
      );
    } catch (e) {
      debugPrint('AdVipService.getTodayClaimStatus error: $e');
      return const AdVipClaimStatus(step1Claimed: false, step2Claimed: false);
    }
  }

  static String? _resolveUnityGameId(AdVipConfig config) {
    if (kIsWeb) return null;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return config.unityGameIdAndroid.isNotEmpty
            ? config.unityGameIdAndroid
            : null;
      case TargetPlatform.iOS:
        return config.unityGameIdIos.isNotEmpty ? config.unityGameIdIos : null;
      default:
        return null;
    }
  }

  static Future<bool> _ensureUnityInitialized(AdVipConfig config) async {
    final gameId = _resolveUnityGameId(config);
    if (gameId == null) return false;

    if (_unityInitialized && _initializedGameId == gameId) {
      return true;
    }

    final completer = Completer<bool>();
    try {
      UnityAds.init(
        gameId: gameId,
        testMode: config.unityTestMode,
        onComplete: () {
          _unityInitialized = true;
          _initializedGameId = gameId;
          if (!completer.isCompleted) completer.complete(true);
        },
        onFailed: (error, message) {
          debugPrint('UnityAds.init failed: $error - $message');
          if (!completer.isCompleted) completer.complete(false);
        },
      );
    } catch (e) {
      debugPrint('UnityAds.init exception: $e');
      if (!completer.isCompleted) completer.complete(false);
    }

    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => _unityInitialized && _initializedGameId == gameId,
    );
  }

  static Future<bool> _showUnityRewardedAd(AdVipConfig config) async {
    final initialized = await _ensureUnityInitialized(config);
    if (!initialized) return false;

    final placementId = config.unityRewardedPlacementId.isNotEmpty
        ? config.unityRewardedPlacementId
        : 'Rewarded_Android';

    final loadCompleter = Completer<bool>();
    try {
      UnityAds.load(
        placementId: placementId,
        onComplete: (_) {
          if (!loadCompleter.isCompleted) loadCompleter.complete(true);
        },
        onFailed: (placement, error, message) {
          debugPrint('UnityAds.load failed ($placement): $error - $message');
          if (!loadCompleter.isCompleted) loadCompleter.complete(false);
        },
      );
    } catch (e) {
      debugPrint('UnityAds.load exception: $e');
      return false;
    }

    final loaded = await loadCompleter.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => false,
    );
    if (!loaded) return false;

    final showCompleter = Completer<bool>();
    try {
      UnityAds.showVideoAd(
        placementId: placementId,
        onComplete: (_) {
          if (!showCompleter.isCompleted) showCompleter.complete(true);
        },
        onFailed: (placement, error, message) {
          debugPrint('UnityAds.show failed ($placement): $error - $message');
          if (!showCompleter.isCompleted) showCompleter.complete(false);
        },
        onStart: (_) {},
        onClick: (_) {},
        onSkipped: (_) {
          if (!showCompleter.isCompleted) showCompleter.complete(false);
        },
      );
    } catch (e) {
      debugPrint('UnityAds.showVideoAd exception: $e');
      return false;
    }

    return showCompleter.future.timeout(
      const Duration(seconds: 90),
      onTimeout: () => false,
    );
  }

  static Future<bool> _launchSmartlink(String urlString) async {
    if (urlString.isEmpty) return false;
    final uri = Uri.tryParse(urlString);
    if (uri == null) return false;

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
      return await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (e) {
      debugPrint('Launch smartlink error: $e');
      return false;
    }
  }

  static Future<AdVipWatchResult> watchAdWithFallback({
    bool isStep2Claimed = false,
  }) async {
    final currentCount = await getTodayWatchCount();
    if (isStep2Claimed) {
      return AdVipWatchResult(
        watched: false,
        usedFallbackSmartlink: false,
        watchCount: currentCount,
        message:
            'วันนี้แลกสิทธิ์ VIP ครบทั้ง 2 รอบแล้ว รีเซ็ตหลังเที่ยงคืนครับ',
      );
    }

    if (currentCount >= maxDailyWatchCount) {
      return AdVipWatchResult(
        watched: false,
        usedFallbackSmartlink: false,
        watchCount: currentCount,
        message:
            'วันนี้ดูครบ $maxDailyWatchCount/$maxDailyWatchCount ครั้งแล้วครับ',
      );
    }

    final config = await getRemoteConfig();

    if (config.enableRewardedSdk) {
      final sdkWatched = await _showUnityRewardedAd(config);
      if (sdkWatched) {
        final nextCount = await incrementTodayWatchCount();
        return AdVipWatchResult(
          watched: true,
          usedFallbackSmartlink: false,
          watchCount: nextCount,
          message: 'ดูโฆษณาสำเร็จ ($nextCount/$maxDailyWatchCount ครั้ง)',
        );
      }
    }

    final openedSmartlink = await _launchSmartlink(config.smartlinkUrl);
    if (openedSmartlink) {
      return AdVipWatchResult(
        watched: true,
        usedFallbackSmartlink: true,
        watchCount: currentCount,
        message:
            'เปิดโฆษณาสำรองแล้ว ระบบจะนับยอดเพิ่มให้อัตโนมัติหลังครบ 10 วินาที',
      );
    }

    return AdVipWatchResult(
      watched: false,
      usedFallbackSmartlink: false,
      watchCount: currentCount,
      message: config.smartlinkUrl.isEmpty && !config.enableRewardedSdk
          ? 'ยังไม่ได้ตั้งค่าโฆษณาในระบบหลังบ้านครับ'
          : 'ไม่สามารถเปิดโฆษณาได้ในขณะนี้ กรุณาลองใหม่อีกครั้ง',
    );
  }

  static Future<AdVipClaimResult> claimVipStep({required int step}) async {
    if (step != 1 && step != 2) {
      return const AdVipClaimResult(
        success: false,
        message: 'รอบการแลกสิทธิ์ไม่ถูกต้อง',
      );
    }

    final user = _auth.currentUser;
    if (user == null) {
      return const AdVipClaimResult(
        success: false,
        message: 'กรุณาเข้าสู่ระบบก่อนแลกสิทธิ์ VIP',
      );
    }

    final requiredCount = step == 1 ? step1TargetCount : step2TargetCount;
    final watchCount = await getTodayWatchCount();
    if (watchCount < requiredCount) {
      return AdVipClaimResult(
        success: false,
        message:
            'ต้องดูโฆษณาให้ครบ $requiredCount ครั้งก่อนจึงจะแลกรอบที่ $step ได้',
      );
    }

    final todayKey = _formatLocalDateKey(DateTime.now());
    final nowLocal = DateTime.now();
    final userRef = _firestore.collection('users').doc(user.uid);

    try {
      return await _firestore.runTransaction<AdVipClaimResult>((tx) async {
        final snap = await tx.get(userRef);
        final data = snap.data() ?? const <String, dynamic>{};

        final savedDate = (data['adVipClaimDate'] ?? '').toString();
        final bool sameDay = savedDate == todayKey;
        final bool step1Done = sameDay && (data['adVipStep1Claimed'] == true);
        final bool step2Done = sameDay && (data['adVipStep2Claimed'] == true);

        if (step == 1 && step1Done) {
          return const AdVipClaimResult(
            success: false,
            message: 'วันนี้คุณแลกรอบที่ 1 (15 ครั้ง) ไปแล้วครับ',
          );
        }

        if (step == 2 && step2Done) {
          return const AdVipClaimResult(
            success: false,
            message: 'วันนี้คุณแลกรอบที่ 2 (30 ครั้ง) ไปแล้วครับ',
          );
        }

        if (step == 2 && !step1Done) {
          return const AdVipClaimResult(
            success: false,
            message: 'กรุณาแลกรอบที่ 1 (15 ครั้ง) ก่อนครับ',
          );
        }

        DateTime baseTime = nowLocal;
        final dynamic rawExpiry = data['vipExpireDate'];
        if (rawExpiry is Timestamp) {
          final existingExpiry = rawExpiry.toDate();
          if (existingExpiry.isAfter(nowLocal)) {
            baseTime = existingExpiry;
          }
        } else if (rawExpiry is DateTime) {
          if (rawExpiry.isAfter(nowLocal)) {
            baseTime = rawExpiry;
          }
        } else if (rawExpiry is String && rawExpiry.isNotEmpty) {
          final parsed = DateTime.tryParse(rawExpiry);
          if (parsed != null && parsed.isAfter(nowLocal)) {
            baseTime = parsed;
          }
        }

        final newExpiry =
            baseTime.add(const Duration(hours: rewardHoursPerStep));

        final updatePayload = <String, dynamic>{
          'isVip': true,
          'vipExpireDate': Timestamp.fromDate(newExpiry),
          'adVipClaimDate': todayKey,
          'adVipStep1Claimed': step == 1 ? true : step1Done,
          'adVipStep2Claimed': step == 2 ? true : step2Done,
          'updatedAt': FieldValue.serverTimestamp(),
        };

        if (snap.exists) {
          tx.update(userRef, updatePayload);
        } else {
          tx.set(userRef, updatePayload, SetOptions(merge: true));
        }

        return AdVipClaimResult(
          success: true,
          message:
              'แลก VIP รอบที่ $step สำเร็จ! ได้รับเพิ่ม +$rewardHoursPerStep ชม.',
        );
      });
    } catch (e) {
      debugPrint('AdVipService.claimVipStep error: $e');
      return const AdVipClaimResult(
        success: false,
        message: 'เกิดข้อผิดพลาดในการแลกสิทธิ์ VIP กรุณาลองใหม่',
      );
    }
  }
}
