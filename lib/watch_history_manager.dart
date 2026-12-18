import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'models.dart';

class WatchHistoryManager {
  static const int maxHistoryItems = 15;

  static String _getDocId(String videoUrl, String title) {
    final String uniqueTarget = videoUrl.isNotEmpty ? videoUrl : '$title-video';
    return uniqueTarget.hashCode.abs().toString();
  }

  static Future<void> addHistory(
    dynamic item, {
    int positionMillis = 0,
    bool trimAfterSave = false,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    if (item is SeriesGroup) return;

    try {
      String title = '';
      String imageUrl = '';
      String videoUrl = '';
      String referer = '';
      String userAgent = '';

      if (item is Map) {
        final bool hasGroupName = item.containsKey('groupName');
        final bool hasUrl = item.containsKey('url');
        final bool hasVideoUrl = item.containsKey('videoUrl');
        if (hasGroupName && !hasUrl && !hasVideoUrl) {
          return;
        }
        title = item['title']?.toString() ??
            item['groupName']?.toString() ??
            item['name']?.toString() ??
            '';
        imageUrl = item['imageUrl']?.toString() ??
            item['image']?.toString() ??
            item['groupImage']?.toString() ??
            item['thumbnail']?.toString() ??
            '';
        videoUrl =
            item['videoUrl']?.toString() ?? item['url']?.toString() ?? '';
        referer = item['referer']?.toString() ?? '';
        userAgent = item['userAgent']?.toString() ?? '';
      } else if (item is Station) {
        title = item.name;
        imageUrl = item.image;
        videoUrl = item.url;
        referer = item.referer;
        userAgent = item.userAgent;
      }

      if (title.isEmpty || videoUrl.isEmpty) return;

      final String safeDocId = _getDocId(videoUrl, title);

      final historyRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('watch_history')
          .doc(safeDocId);

      int finalPosition = positionMillis;
      if (finalPosition <= 1000) {
        final existingDoc = await historyRef.get();
        if (existingDoc.exists) {
          final data = existingDoc.data();
          final int oldPos = (data?['positionMillis'] as num?)?.toInt() ?? 0;
          if (oldPos > finalPosition) {
            finalPosition = oldPos;
          }
        }
      }

      await historyRef.set({
        'title': title,
        'imageUrl': imageUrl,
        'videoUrl': videoUrl,
        'referer': referer,
        'userAgent': userAgent,
        'positionMillis': finalPosition,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (trimAfterSave) {
        await _trimHistoryToLimit(user.uid);
      }
    } catch (e) {
      debugPrint('Error saving watch history: $e');
    }
  }

  static Future<int> getSavedPosition(String videoUrl, String title) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 0;
    if (title.isEmpty && videoUrl.isEmpty) return 0;

    try {
      final String safeDocId = _getDocId(videoUrl, title);
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('watch_history')
          .doc(safeDocId)
          .get();

      if (doc.exists && doc.data() != null) {
        return (doc.data()!['positionMillis'] as num?)?.toInt() ?? 0;
      }
    } catch (e) {
      debugPrint('Error getting saved position: $e');
    }
    return 0;
  }

  static Future<List<dynamic>> loadHistory({
    bool autoTrim = true,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('watch_history')
          .orderBy('updatedAt', descending: true)
          .limit(maxHistoryItems + 5)
          .get();

      final docs = snapshot.docs;

      if (autoTrim && docs.length > maxHistoryItems) {
        final WriteBatch batch = FirebaseFirestore.instance.batch();
        for (int i = maxHistoryItems; i < docs.length; i++) {
          batch.delete(docs[i].reference);
        }
        await batch.commit();
      }

      return docs.take(maxHistoryItems).map((doc) => doc.data()).toList();
    } catch (e) {
      debugPrint('Error loading watch history: $e');
      return [];
    }
  }

  static Future<void> _trimHistoryToLimit(String uid) async {
    try {
      final collection = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('watch_history');

      final snapshot = await collection
          .orderBy('updatedAt', descending: true)
          .limit(maxHistoryItems + 5)
          .get();

      if (snapshot.docs.length > maxHistoryItems) {
        final WriteBatch batch = FirebaseFirestore.instance.batch();
        for (int i = maxHistoryItems; i < snapshot.docs.length; i++) {
          batch.delete(snapshot.docs[i].reference);
        }
        await batch.commit();
      }
    } catch (e) {
      debugPrint('Error trimming history: $e');
    }
  }
}
