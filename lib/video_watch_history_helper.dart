// lib/video_watch_history_helper.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'watch_history_manager.dart';

class VideoWatchHistoryHelper {
  static const int minMoveDeltaMillis = 30000;
  static const Duration saveCooldown = Duration(seconds: 60);

  int? lastSavedPositionMillis;
  DateTime? lastSavedAt;
  bool isSaving = false;

  void resetForNewEpisode() {
    lastSavedPositionMillis = null;
    lastSavedAt = null;
  }

  Future<int> loadInitialPosition({
    required String videoUrl,
    int? explicitInitialMillis,
    required bool isSwitchingEpisode,
  }) async {
    int targetPosition =
        (!isSwitchingEpisode ? explicitInitialMillis : null) ?? 0;
    final user = FirebaseAuth.instance.currentUser;

    if (targetPosition <= 0 && user != null) {
      try {
        final String cleanUrl = videoUrl.trim();
        if (cleanUrl.isEmpty) return targetPosition;

        final String docId = cleanUrl.hashCode.abs().toString();
        final docSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('watch_history')
            .doc(docId)
            .get();

        if (docSnapshot.exists) {
          final data = docSnapshot.data();
          final rawPos = data?['positionMillis'] ??
              data?['position'] ??
              data?['time'] ??
              data?['currentTime'] ??
              data?['durationMillis'];

          if (rawPos != null) {
            targetPosition = (rawPos is num)
                ? rawPos.toInt()
                : int.tryParse(rawPos.toString()) ?? 0;
          }
        }
      } catch (e) {
        debugPrint('🔥 FIRESTORE QUERY ERROR: $e');
      }
    }

    return targetPosition;
  }

  bool shouldSkipSave({
    required int positionMillis,
    required bool isRestoringPosition,
    required Duration currentPosition,
    required Duration totalDuration,
  }) {
    if (isRestoringPosition) return true;
    if (positionMillis <= 1000) return true;

    if (totalDuration.inSeconds > 0 &&
        (totalDuration - currentPosition).inSeconds <= 3) {
      return true;
    }

    if (lastSavedPositionMillis != null) {
      final int movedMillis = (positionMillis - lastSavedPositionMillis!).abs();
      if (movedMillis < minMoveDeltaMillis) {
        return true;
      }
    }

    if (lastSavedAt != null) {
      final elapsed = DateTime.now().difference(lastSavedAt!);
      if (elapsed < saveCooldown) {
        return true;
      }
    }

    return false;
  }

  Future<void> saveHistory({
    required int positionMillis,
    required bool isRestoringPosition,
    required Duration currentPosition,
    required Duration totalDuration,
    required String title,
    required String imageUrl,
    required String videoUrl,
    bool trimAfterSave = false,
  }) async {
    if (shouldSkipSave(
      positionMillis: positionMillis,
      isRestoringPosition: isRestoringPosition,
      currentPosition: currentPosition,
      totalDuration: totalDuration,
    )) {
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null || isSaving) return;

    final String cleanTitle = title.trim();
    final String cleanImageUrl = imageUrl.trim();
    final String cleanVideoUrl = videoUrl.trim();

    final bool isFallbackTitle = cleanTitle.isEmpty ||
        cleanTitle.toLowerCase() == 'meowseries' ||
        cleanTitle == 'ไม่ระบุชื่อเรื่อง';
    if (isFallbackTitle || cleanVideoUrl.isEmpty) {
      return;
    }

    isSaving = true;
    try {
      await WatchHistoryManager.addHistory(
        {
          'title': cleanTitle,
          'image': cleanImageUrl,
          'imageUrl': cleanImageUrl,
          'videoUrl': cleanVideoUrl,
          'type': 'station',
        },
        positionMillis: positionMillis,
        trimAfterSave: trimAfterSave,
      );
      lastSavedPositionMillis = positionMillis;
      lastSavedAt = DateTime.now();
    } catch (e) {
      debugPrint('🔥 FIRESTORE SAVE ERROR: $e');
    } finally {
      isSaving = false;
    }
  }
}
