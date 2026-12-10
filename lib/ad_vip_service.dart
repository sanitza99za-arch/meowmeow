import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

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

  /// ดึง Smartlink URL จาก Firestore (app_config/ad_vip_config -> smartlink_url)
  static Future<String> getSmartlinkUrl() async {
    try {
      final DocumentSnapshot doc =
          await _firestore.collection('app_config').doc('ad_vip_config').get();
      final dynamic rawData = doc.data();
      if (doc.exists && rawData is Map) {
        final String url = (rawData['smartlink_url'] as String? ?? '').trim();
        if (url.isNotEmpty) return url;
      }
    } catch (_) {}
    return _fallbackSmartlinkUrl;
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
