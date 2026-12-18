import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'models.dart';

class FavoriteManager {
  // บันทึกรายการโปรดลง Firestore (จำกัดสูงสุด 30 รายการต่อ 1 ยูสเซอร์)
  static Future<void> saveFavorites(List<dynamic> favoriteItems) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return; // ถ้าไม่ได้ล็อกอิน ไม่บันทึกลงคลาวด์

    try {
      final favRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('favorites');

      final snapshot = await favRef.orderBy('savedAt', descending: true).get();

      Set<String> incomingIds = {};
      List<Map<String, dynamic>> itemsToSave = [];

      // วนลูปเฉพาะ 30 รายการแรกสุดที่ผู้ใช้อัปเดตล่าสุด เพื่อคุมโควต้าไม่ให้เกิน 30 ตั้งแต่ต้นทาง
      final limitedItems = favoriteItems.length > 30
          ? favoriteItems.sublist(0, 30)
          : favoriteItems;

      for (var item in limitedItems) {
        String id = '';
        String type = '';
        String name = '';
        String imageUrl = '';

        if (item is SeriesGroup) {
          id = 'group:${item.groupName}';
          type = 'group';
          name = item.groupName;
          imageUrl = item.groupImage;
        } else if (item is Station) {
          id = 'station:${item.name}';
          type = 'station';
          name = item.name;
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

      WriteBatch batch = FirebaseFirestore.instance.batch();

      // ลบรายการที่ถูกผู้ใช้กดยกเลิกออกจาก Favorites บนคลาวด์
      for (var doc in snapshot.docs) {
        final data = doc.data();
        if (data.containsKey('id')) {
          String docId = data['id']?.toString() ?? '';
          if (docId.isNotEmpty && !incomingIds.contains(docId)) {
            batch.delete(doc.reference);
          }
        }
      }

      // เพิ่มหรืออัปเดตรายการใหม่ที่ยังไม่มีในฐานข้อมูล
      for (var itemData in itemsToSave) {
        var existingDoc = snapshot.docs.where((doc) {
          final data = doc.data();
          return data['id'] == itemData['id'];
        });

        if (existingDoc.isEmpty) {
          var newDocRef = favRef.doc();
          batch.set(newDocRef, itemData);
        }
      }

      // จัดการลบส่วนที่เกิน 30 รายการเก่าสุดทิ้งทันทีในรอบนี้ (ไม่ต้อง query ซ้ำซ้อน)
      if (snapshot.docs.length >= 30) {
        // คำนวณส่วนที่เกินจากสแนปชอตเดิมมารวมกับของใหม่ แล้วตัดทิ้ง
        final allDocsSnapshot =
            await favRef.orderBy('savedAt', descending: true).get();
        if (allDocsSnapshot.docs.length > 30) {
          for (int i = 30; i < allDocsSnapshot.docs.length; i++) {
            batch.delete(allDocsSnapshot.docs[i].reference);
          }
        }
      }

      await batch.commit();
    } catch (e) {
      debugPrint("Save Favorites Error: $e");
    }
  }

  // โหลดรายการโปรดจาก Firestore และจับคู่กับข้อมูลดิบ
  static Future<List<dynamic>> loadAndMatchFavorites(
      Map<String, List<dynamic>> rawData) async {
    List<dynamic> loadedFavs = [];
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return [];

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('favorites')
          .get();

      // 🛡️ ป้องกันเคสข้อมูลใน Document ไม่มีฟิลด์ id หรือเป็น null
      List<String> favIds = snapshot.docs
          .map((doc) {
            final data = doc.data();
            return data.containsKey('id') && data['id'] != null
                ? data['id'].toString()
                : '';
          })
          .where((id) => id.isNotEmpty)
          .toList();

      if (favIds.isNotEmpty && rawData.isNotEmpty) {
        for (var list in rawData.values) {
          for (var item in list) {
            if (item is SeriesGroup &&
                favIds.contains('group:${item.groupName}')) {
              if (!loadedFavs.contains(item)) {
                loadedFavs.add(item);
              }
            } else if (item is Station &&
                favIds.contains('station:${item.name}')) {
              if (!loadedFavs.contains(item)) {
                loadedFavs.add(item);
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint("Load Favorites Error: $e");
    }
    return loadedFavs;
  }
}
