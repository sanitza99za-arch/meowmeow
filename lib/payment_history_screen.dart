import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentHistoryScreen extends StatelessWidget {
  const PaymentHistoryScreen({super.key});

  int _parseDays(dynamic rawDays) {
    if (rawDays is int) return rawDays;
    if (rawDays is num) return rawDays.toInt();
    if (rawDays is String) return int.tryParse(rawDays) ?? 0;
    return 0;
  }

  DateTime? _parseTimestamp(dynamic rawTs) {
    if (rawTs is Timestamp) return rawTs.toDate();
    return null;
  }

  String _formatDate(DateTime dt) {
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = dt.month.toString().padLeft(2, '0');
    final String year = (dt.year + 543).toString();
    final String hour = dt.hour.toString().padLeft(2, '0');
    final String minute = dt.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute น.';
  }

  @override
  Widget build(BuildContext context) {
    final User? user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: const Text('สถานะการเติมเงิน',
              style: TextStyle(color: Colors.white)),
          backgroundColor: Colors.black,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Text('กรุณาเข้าสู่ระบบก่อนดูประวัติการเติมเงิน',
              style: TextStyle(color: Colors.white)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('สถานะการเติมเงิน / ประวัติสลิป',
            style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('payments')
            .where('uid', isEqualTo: user.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.amber));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                'ยังไม่มีประวัติการส่งสลิปเติมเงิน',
                style: TextStyle(color: Colors.grey, fontSize: 16),
              ),
            );
          }

          final List<QueryDocumentSnapshot> docs = List.of(snapshot.data!.docs)
            ..sort((a, b) {
              final dynamic aMap = a.data();
              final dynamic bMap = b.data();
              final DateTime? aTime =
                  aMap is Map ? _parseTimestamp(aMap['createdAt']) : null;
              final DateTime? bTime =
                  bMap is Map ? _parseTimestamp(bMap['createdAt']) : null;
              if (aTime == null && bTime == null) return 0;
              if (aTime == null) return 1;
              if (bTime == null) return -1;
              return bTime.compareTo(aTime);
            });

          return ListView.builder(
            itemCount: docs.length,
            padding: const EdgeInsets.all(16),
            itemBuilder: (context, index) {
              final dynamic rawData = docs[index].data();
              if (rawData is! Map) return const SizedBox.shrink();

              final String status = (rawData['status'] ?? 'pending').toString();
              final int days = _parseDays(rawData['days']);
              final String slipBase64 =
                  (rawData['slipBase64'] ?? '').toString();
              final String? packageName = rawData['packageName'] is String
                  ? rawData['packageName'] as String
                  : null;

              Color statusColor;
              String statusText;
              IconData statusIcon;
              String subNote;

              if (status == 'approved') {
                statusColor = Colors.green;
                statusText = 'อนุมัติแล้ว (ได้รับสิทธิ์ VIP)';
                statusIcon = Icons.check_circle;
                final DateTime? approvedAt =
                    _parseTimestamp(rawData['approvedAt']);
                subNote = approvedAt != null
                    ? 'อนุมัติเมื่อ ${_formatDate(approvedAt)}'
                    : 'ระบบปรับสถานะ VIP ให้เรียบร้อยแล้ว';
              } else if (status == 'rejected') {
                statusColor = Colors.red;
                statusText = 'ถูกปฏิเสธ (สลิปไม่ถูกต้อง)';
                statusIcon = Icons.cancel;
                final DateTime? rejectedAt =
                    _parseTimestamp(rawData['rejectedAt']);
                subNote = rejectedAt != null
                    ? 'ตรวจสอบเมื่อ ${_formatDate(rejectedAt)} — สามารถทำรายการใหม่ได้'
                    : 'กรุณาตรวจสอบสลิปและทำรายการใหม่อีกครั้ง';
              } else {
                statusColor = Colors.amber;
                statusText = 'กำลังรอแอดมินตรวจสอบ...';
                statusIcon = Icons.hourglass_top;
                subNote = 'ระบบกำลังตรวจสอบสลิปภายใน 5-15 นาที';
              }

              Widget thumbnailWidget;
              if (slipBase64.isNotEmpty) {
                thumbnailWidget = Image.memory(
                  base64Decode(slipBase64),
                  width: 70,
                  height: 90,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: 70,
                    height: 90,
                    color: Colors.grey[850],
                    child: const Icon(Icons.broken_image, color: Colors.white),
                  ),
                );
              } else {
                thumbnailWidget = Container(
                  width: 70,
                  height: 90,
                  color: Colors.grey[850],
                  child: Icon(statusIcon, color: statusColor, size: 30),
                );
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 15),
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.grey[900],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: thumbnailWidget,
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            packageName ?? 'แพ็กเกจ VIP: $days วัน',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(statusIcon, color: statusColor, size: 16),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  statusText,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            subNote,
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
