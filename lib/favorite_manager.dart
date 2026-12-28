import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'models.dart';

class FavoriteManager {
  static String itemId(dynamic item) {
    if (item is SeriesGroup) {
      final name = item.groupName.trim();
      return name.isEmpty ? '' : 'group:$name';
    }
    if (item is Station) {
      final name = item.name.trim();
      return name.isEmpty ? '' : 'station:$name';
    }
    return '';
  }

  static Future<void> saveFavorites(List<dynamic> favoriteItems) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final favRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('favorites');

      final snapshot = await favRef.orderBy('savedAt', descending: true).get();

      final incomingIds = <String>{};
      final itemsToSave = [];

      final limitedItems = favoriteItems.length > 30
          ? favoriteItems.sublist(0, 30)
          : favoriteItems;

      for (final item in limitedItems) {
        final id = itemId(item);
        String type = '';
        String name = '';
        String imageUrl = '';

        if (item is SeriesGroup) {
          type = 'group';
          name = item.groupName.trim();
          imageUrl = item.groupImage;
        } else if (item is Station) {
          type = 'station';
          name = item.name.trim();
          imageUrl = item.image;
        }

        if (id.isNotEmpty) {
          incomingIds.add(id);
          itemsToSave.add({
            'id': id,
            'type': type,
            'name': name,
            'imageUrl': imageUrl,
            'savedAt': FieldValue.serverTimestamp(),
          });
        }
      }

      final batch = FirebaseFirestore.instance.batch();

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final docId = (data['id'] ?? '').toString().trim();
        if (docId.isNotEmpty && !incomingIds.contains(docId)) {
          batch.delete(doc.reference);
        }
      }

      for (final itemData in itemsToSave) {
        final exists = snapshot.docs.any(
          (doc) => (doc.data()['id'] ?? '').toString().trim() == itemData['id'],
        );
        if (!exists) {
          batch.set(favRef.doc(), Map<String, dynamic>.from(itemData));
        }
      }

      if (snapshot.docs.length >= 30) {
        final allDocsSnapshot =
            await favRef.orderBy('savedAt', descending: true).get();
        for (int i = 30; i < allDocsSnapshot.docs.length; i++) {
          batch.delete(allDocsSnapshot.docs[i].reference);
        }
      }

      await batch.commit();
    } catch (e) {
      debugPrint('Save Favorites Error: $e');
    }
  }

  static Future<List<dynamic>> loadAndMatchFavorites(
      Map<String, List<dynamic>> rawData) async {
    final loadedFavs = <dynamic>[];
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return [];

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('favorites')
          .get();

      final favIds = snapshot.docs
          .map((doc) => (doc.data()['id'] ?? '').toString().trim())
          .where((id) => id.isNotEmpty)
          .toSet();

      if (favIds.isNotEmpty && rawData.isNotEmpty) {
        for (final list in rawData.values) {
          for (final item in list) {
            final id = itemId(item);
            if (id.isNotEmpty &&
                favIds.contains(id) &&
                !loadedFavs.contains(item)) {
              loadedFavs.add(item);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Load Favorites Error: $e');
    }
    return loadedFavs;
  }
}
