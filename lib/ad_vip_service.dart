// lib/ad_vip_service.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unity_ads_plugin/unity_ads_plugin.dart';
import 'package:url_launcher/url_launcher.dart';

class AdVipClaimResult {
  final bool success;
  final String message;
  final DateTime? newExpireDate;

  const AdVipClaimResult({
    required this.success,
    required this.message,
    this.newExpireDate,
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

class AdVipRemoteConfig {
  final String smartlinkUrl;
  final String unityGameId;
  final String unityPlacementId;
  final bool enableSdkVideo;
  final bool unityTestMode;

  const AdVipRemoteConfig({
    required this.smartlinkUrl,
    required this.unityGameId,
    required this.unityPlacementId,
    required this.enableSdkVideo,
    required this.unityTestMode,
  });
}

class AdVipService {
  static const int step1TargetCount = 15;
  static const int step2TargetCount = 30;
  static const int maxDailyWatchCount = step2TargetCount;
  static const int rewardHoursPerStep = 3;

  static const String _keyWatchCountPrefix = 'ad_vip_today_watch_count_';
  static const String _keyWatchDatePrefix = 'ad_vip_today_watch_date_';
  static const String _keyClaimedStep1DatePrefix = 'ad_vip_claimed_step1_date_';
  static const String _keyClaimedStep2DatePrefix = 'ad_vip_claimed_step2_date_';

  static const String _fallbackSmartlinkUrl = '';
  static const String _defaultUnityGameId = '800523539';
  static const String _defaultUnityPlacementId = 'BP_Rewarded_Android';

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static bool _isUnityInitialized = false;
  static String? _initializedGameId;
  static Future<void>? _initFuture;

  static String _userScopeKey() {
    final String? uid = _auth.currentUser?.uid;
    return (uid != null && uid.isNotEmpty) ? uid : 'guest';
  }

  static String _formatDateKey(DateTime date) {
    final String y = date.year.toString().padLeft(4, '0');
    final String m = date.month.toString().padLeft(2, '0');
    final String d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// ดึงการตั้งค่าโฆษณาจาก Firestore (app_config/ad_vip_config)
  static Future<AdVipRemoteConfig> getRemoteConfig() async {
    String smartlinkUrl = _fallbackSmartlinkUrl;
    String unityGameId = _defaultUnityGameId;
    String unityPlacementId = _defaultUnityPlacementId;
    bool enableSdkVideo = true;
    bool unityTestMode = false;

    try {
      final DocumentSnapshot doc =
          await _firestore.collection('app_config').doc('ad_vip_config').get();
      final dynamic rawData = doc.data();
      if (doc.exists && rawData is Map) {
        final String remoteSmartlink =
            (rawData['smartlink_url'] as String? ?? '').trim();
        if (remoteSmartlink.isNotEmpty) {
          smartlinkUrl = remoteSmartlink;
        }

        final String remoteGameId =
            (rawData['unity_game_id'] as String? ?? '').trim();
        if (remoteGameId.isNotEmpty) {
          unityGameId = remoteGameId;
        }

        final String remotePlacementId =
            (rawData['unity_placement_id'] as String? ?? '').trim();
        if (remotePlacementId.isNotEmpty) {
          unityPlacementId = remotePlacementId;
        }

        if (rawData['enable_sdk_video'] is bool) {
          enableSdkVideo = rawData['enable_sdk_video'] as bool;
        }

        if (rawData['unity_test_mode'] is bool) {
          unityTestMode = rawData['unity_test_mode'] as bool;
        }
      }
    } catch (e) {
      debugPrint('AdVip getRemoteConfig error: $e');
    }

    return AdVipRemoteConfig(
      smartlinkUrl: smartlinkUrl,
      unityGameId: unityGameId,
      unityPlacementId: unityPlacementId,
      enableSdkVideo: enableSdkVideo,
      unityTestMode: unityTestMode,
    );
  }

  /// ดึง Smartlink URL จาก Firestore (app_config/ad_vip_config -> smartlink_url)
  static Future<String> getSmartlinkUrl() async {
    final AdVipRemoteConfig config = await getRemoteConfig();
    return config.smartlinkUrl;
  }

  /// เตรียมความพร้อม Unity Ads SDK
  static Future<bool> ensureUnityInitialized({
    required String gameId,
    required bool testMode,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    if (gameId.trim().isEmpty) return false;

    if (_isUnityInitialized && _initializedGameId == gameId) {
      return true;
    }

    if (_initFuture != null) {
      await _initFuture;
      return _isUnityInitialized && _initializedGameId == gameId;
    }

    final Completer<void> completer = Completer<void>();
    _initFuture = completer.future;

    try {
      await UnityAds.init(
        gameId: gameId,
        testMode: testMode,
        onComplete: () {
          _isUnityInitialized = true;
          _initializedGameId = gameId;
          debugPrint(
              'UnityAds init complete (gameId=$gameId, testMode=$testMode)');
          if (!completer.isCompleted) completer.complete();
        },
        onFailed: (error, message) {
          _isUnityInitialized = false;
          debugPrint('UnityAds init failed: $error - $message');
          if (!completer.isCompleted) completer.complete();
        },
      );
    } catch (e) {
      _isUnityInitialized = false;
      debugPrint('UnityAds init exception: $e');
      if (!completer.isCompleted) completer.complete();
    }

    await completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        debugPrint('UnityAds init timeout');
      },
    );
    _initFuture = null;

    return _isUnityInitialized && _initializedGameId == gameId;
  }

  /// โหลดและเล่น Rewarded Video แบบเต็มจอทับหน้าปัจจุบัน
  /// คืนค่า true เมื่อผู้ใช้ดูจบจริง, คืนค่า false หากโหลดไม่ขึ้นหรือปิดก่อนจบ
  static Future<bool> _showUnityRewardedOverlay({
    required String gameId,
    required String placementId,
    required bool testMode,
  }) async {
    final bool initialized = await ensureUnityInitialized(
      gameId: gameId,
      testMode: testMode,
    );
    if (!initialized) return false;

    final Completer<bool> resultCompleter = Completer<bool>();
    bool rewardEarned = false;

    void finishOnce(bool value) {
      if (!resultCompleter.isCompleted) {
        resultCompleter.complete(value);
      }
    }

    try {
      await UnityAds.load(
        placementId: placementId,
        onComplete: (loadedPlacementId) {
          debugPrint('UnityAds load complete: $loadedPlacementId');
          UnityAds.showVideoAd(
            placementId: loadedPlacementId,
            onComplete: (completedPlacementId) {
              rewardEarned = true;
              finishOnce(true);
            },
            onSkipped: (skippedPlacementId) {
              finishOnce(false);
            },
            onFailed: (failedPlacementId, error, message) {
              debugPrint(
                'UnityAds showVideoAd failed: $failedPlacementId | $error - $message',
              );
              finishOnce(false);
            },
            onStart: (startedPlacementId) {},
            onClick: (clickedPlacementId) {},
          );
        },
        onFailed: (failedPlacementId, error, message) {
          debugPrint(
            'UnityAds load failed: $failedPlacementId | $error - $message',
          );
          finishOnce(false);
        },
      );
    } catch (e) {
      debugPrint('UnityAds load/showVideoAd exception: $e');
      finishOnce(false);
    }

    return resultCompleter.future.timeout(
      const Duration(seconds: 75),
      onTimeout: () => rewardEarned,
    );
  }

  /// เปิด Smartlink ของ Adsterra
  static Future<bool> launchAdSmartlink() async {
    final String rawUrl = await getSmartlinkUrl();
    final Uri? uri = Uri.tryParse(rawUrl);
    if (uri == null || !uri.hasScheme) return false;

    return launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
  }

  /// โฟลว์หลักสำหรับปุ่มดูโฆษณา:
  /// 1) เช็กโควตาและสถานะ step2Claimed (จากหน่วยความจำของหน้าจอ ไม่ยิงอ่าน Firestore ซ้ำ)
  /// 2) เล่น Unity Rewarded Video ก่อน -> หากดูจบจะบวกยอด +1 ทันที
  /// 3) หากวิดีโอไม่โหลดหรือปิดระบบ SDK ไว้ -> เปิด Smartlink โดยยังไม่บวกยอด (ให้ UI นับถอยหลัง 10 วิแล้วบวก +1 ครั้งเดียว)
  static Future<AdVipWatchResult> watchAdWithFallback({
    bool isStep2Claimed = false,
  }) async {
    final int currentCount = await getTodayWatchCount();
    if (currentCount >= maxDailyWatchCount) {
      return AdVipWatchResult(
        watched: false,
        usedFallbackSmartlink: false,
        watchCount: currentCount,
        message:
            'ครบโควตาดูโฆษณาวันนี้แล้ว ($maxDailyWatchCount/$maxDailyWatchCount ครั้ง)',
      );
    }

    if (isStep2Claimed) {
      return AdVipWatchResult(
        watched: false,
        usedFallbackSmartlink: false,
        watchCount: currentCount,
        message:
            'วันนี้แลกสิทธิ์ VIP ครบทั้ง 2 รอบแล้ว รีเซ็ตหลังเที่ยงคืนครับ',
      );
    }

    final AdVipRemoteConfig config = await getRemoteConfig();

    if (config.enableSdkVideo) {
      final bool completedVideo = await _showUnityRewardedOverlay(
        gameId: config.unityGameId,
        placementId: config.unityPlacementId,
        testMode: config.unityTestMode,
      );

      if (completedVideo) {
        final int updatedCount = await incrementTodayWatchCount();
        return AdVipWatchResult(
          watched: true,
          usedFallbackSmartlink: false,
          watchCount: updatedCount,
          message:
              'ดูวิดีโอจบแล้ว! สะสมเพิ่มเป็น $updatedCount/$maxDailyWatchCount ครั้ง',
        );
      }
    }

    // Fallback ไปใช้ Smartlink ของ Adsterra เมื่อวิดีโอ SDK ไม่พร้อมหรือถูกปิดอยู่
    // หมายเหตุ: ยังไม่บวกยอดตรงนี้ เพื่อให้ ProfileScreen นับถอยหลัง 10 วิแล้วบวก +1 ครั้งเดียว
    final bool launchedSmartlink = await launchAdSmartlink();
    if (launchedSmartlink) {
      return AdVipWatchResult(
        watched: true,
        usedFallbackSmartlink: true,
        watchCount: currentCount,
        message: 'เปิดโฆษณาสำรองแล้ว กรุณารอ 10 วินาทีเพื่อรับยอดสะสม',
      );
    }

    return AdVipWatchResult(
      watched: false,
      usedFallbackSmartlink: true,
      watchCount: currentCount,
      message: 'ไม่สามารถโหลดโฆษณาได้ในขณะนี้ กรุณาลองใหม่อีกครั้ง',
    );
  }

  /// อ่านยอดดูโฆษณาของวันนี้ (สูงสุด 30 ครั้ง, รีเซ็ตเมื่อขึ้นวันใหม่)
  static Future<int> getTodayWatchCount() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String scope = _userScopeKey();
    final String countKey = '$_keyWatchCountPrefix$scope';
    final String dateKey = '$_keyWatchDatePrefix$scope';

    final String todayKey = _formatDateKey(DateTime.now());
    final String? savedDate = prefs.getString(dateKey);

    if (savedDate != todayKey) {
      await prefs.setString(dateKey, todayKey);
      await prefs.setInt(countKey, 0);
      return 0;
    }

    final int count = prefs.getInt(countKey) ?? 0;
    return count.clamp(0, maxDailyWatchCount);
  }

  /// บวกยอดดูโฆษณาเพิ่ม 1 ครั้ง (สูงสุด 30 ครั้ง/วัน)
  static Future<int> incrementTodayWatchCount() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String scope = _userScopeKey();
    final String countKey = '$_keyWatchCountPrefix$scope';
    final String dateKey = '$_keyWatchDatePrefix$scope';

    final String todayKey = _formatDateKey(DateTime.now());
    final String? savedDate = prefs.getString(dateKey);

    int current = 0;
    if (savedDate == todayKey) {
      current = prefs.getInt(countKey) ?? 0;
    }

    if (current >= maxDailyWatchCount) {
      await prefs.setString(dateKey, todayKey);
      await prefs.setInt(countKey, maxDailyWatchCount);
      return maxDailyWatchCount;
    }

    final int nextCount = current + 1;
    await prefs.setString(dateKey, todayKey);
    await prefs.setInt(countKey, nextCount);
    return nextCount;
  }

  /// ตรวจสถานะการแลกขั้นที่ 1 (15/15) และขั้นที่ 2 (30/30) ของวันนี้
  static Future<({bool step1Claimed, bool step2Claimed})>
      getTodayClaimStatus() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String scope = _userScopeKey();
    final String step1Key = '$_keyClaimedStep1DatePrefix$scope';
    final String step2Key = '$_keyClaimedStep2DatePrefix$scope';
    final String todayKey = _formatDateKey(DateTime.now());

    bool step1 = prefs.getString(step1Key) == todayKey;
    bool step2 = prefs.getString(step2Key) == todayKey;

    final User? user = _auth.currentUser;
    if (user != null) {
      try {
        final DocumentSnapshot doc =
            await _firestore.collection('users').doc(user.uid).get();
        final dynamic raw = doc.data();
        if (doc.exists && raw is Map) {
          if (raw['lastAdStep1Date'] == todayKey) {
            step1 = true;
            await prefs.setString(step1Key, todayKey);
          }
          if (raw['lastAdStep2Date'] == todayKey) {
            step2 = true;
            await prefs.setString(step2Key, todayKey);
          }
        }
      } catch (_) {}
    }

    return (step1Claimed: step1, step2Claimed: step2);
  }

  /// แลก VIP +3 ชม. ตามขั้น (step: 1 = 15 ครั้ง, step: 2 = 30 ครั้ง)
  static Future<AdVipClaimResult> claimVipStep({required int step}) async {
    if (step != 1 && step != 2) {
      return const AdVipClaimResult(
        success: false,
        message: 'ลำดับขั้นการแลกสิทธิ์ไม่ถูกต้อง',
      );
    }

    final User? user = _auth.currentUser;
    if (user == null) {
      return const AdVipClaimResult(
        success: false,
        message: 'กรุณาเข้าสู่ระบบก่อนแลกสิทธิ์ VIP',
      );
    }

    final String scope = user.uid;
    final int requiredCount = step == 1 ? step1TargetCount : step2TargetCount;
    final String dateField = step == 1 ? 'lastAdStep1Date' : 'lastAdStep2Date';
    final String prefKey = step == 1
        ? '$_keyClaimedStep1DatePrefix$scope'
        : '$_keyClaimedStep2DatePrefix$scope';

    final int watchCount = await getTodayWatchCount();
    if (watchCount < requiredCount) {
      return AdVipClaimResult(
        success: false,
        message:
            'ต้องดูโฆษณาให้ครบ $requiredCount ครั้งก่อนครับ (ปัจจุบันดูแล้ว $watchCount/$requiredCount ครั้ง)',
      );
    }

    final String todayKey = _formatDateKey(DateTime.now());
    final DocumentReference userRef =
        _firestore.collection('users').doc(user.uid);

    try {
      final DateTime newExpireDate =
          await _firestore.runTransaction((tx) async {
        final DocumentSnapshot snapshot = await tx.get(userRef);
        final Map<String, dynamic> data =
            snapshot.data() is Map<String, dynamic>
                ? snapshot.data() as Map<String, dynamic>
                : <String, dynamic>{};

        if (data[dateField] == todayKey) {
          throw StateError('ALREADY_CLAIMED_STEP');
        }

        final DateTime now = DateTime.now();
        final dynamic rawExpiry = data['vipExpireDate'];
        final DateTime? currentExpiry =
            rawExpiry is Timestamp ? rawExpiry.toDate() : null;

        final DateTime baseTime =
            (currentExpiry != null && currentExpiry.isAfter(now))
                ? currentExpiry
                : now;

        final DateTime updatedExpiry =
            baseTime.add(const Duration(hours: rewardHoursPerStep));

        tx.set(
          userRef,
          {
            'isVip': true,
            'vipExpireDate': Timestamp.fromDate(updatedExpiry),
            dateField: todayKey,
            'lastAdClaimAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        return updatedExpiry;
      });

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKey, todayKey);

      return AdVipClaimResult(
        success: true,
        message:
            'แลกสิทธิ์ VIP ขั้นที่ $step (+$rewardHoursPerStep ชม.) สำเร็จแล้ว!',
        newExpireDate: newExpireDate,
      );
    } on StateError catch (e) {
      if (e.message == 'ALREADY_CLAIMED_STEP') {
        return AdVipClaimResult(
          success: false,
          message:
              'ขั้นที่ $step ของวันนี้ถูกแลกไปแล้ว รีเซ็ตหลังเที่ยงคืนครับ',
        );
      }
      return const AdVipClaimResult(
        success: false,
        message: 'ไม่สามารถแลกสิทธิ์ได้ในขณะนี้',
      );
    } catch (_) {
      return const AdVipClaimResult(
        success: false,
        message: 'เกิดข้อผิดพลาดในการเชื่อมต่อระบบ',
      );
    }
  }
}
