import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final Set<String> _processingDocIds = <String>{};

  int _parseDays(dynamic daysValue) {
    if (daysValue is int && daysValue > 0) return daysValue;
    if (daysValue is String) {
      final parsed = int.tryParse(daysValue);
      if (parsed != null && parsed > 0) return parsed;
    }
    return 30;
  }

  String _getPackageName(dynamic daysValue) {
    final int days = _parseDays(daysValue);
    if (days == 7) return 'VIP 7 วัน (15.-)';
    if (days == 30) return 'VIP 30 วัน (40.-)';
    if (days == 60) return 'VIP 60 วัน (75.-)';
    if (days == 90) return 'VIP 90 วัน (110.-)';
    if (days == 365) return 'VIP 365 วัน (420.-)';
    return 'VIP $days วัน';
  }

  void _showFullImage(BuildContext context, String slipBase64) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(10),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Center(
              child: InteractiveViewer(
                panEnabled: true,
                boundaryMargin: const EdgeInsets.all(20),
                minScale: 0.5,
                maxScale: 6.0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    base64Decode(slipBase64),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _approveVip(String docId, String uid, dynamic daysValue) async {
    if (_processingDocIds.contains(docId)) return;
    if (uid.trim().isEmpty) return;

    setState(() {
      _processingDocIds.add(docId);
    });

    try {
      final int days = _parseDays(daysValue);
      final FirebaseFirestore firestore = FirebaseFirestore.instance;
      final DocumentReference paymentRef =
          firestore.collection('payments').doc(docId);
      final DocumentReference userRef = firestore.collection('users').doc(uid);

      await firestore.runTransaction((transaction) async {
        final DocumentSnapshot paymentSnap = await transaction.get(paymentRef);
        final dynamic rawPayment = paymentSnap.data();
        if (!paymentSnap.exists || rawPayment is! Map) {
          throw Exception('ไม่พบรายการชำระเงินนี้');
        }

        final String status = (rawPayment['status'] ?? '').toString();
        if (status != 'pending') {
          throw Exception('รายการนี้ถูกดำเนินการไปแล้ว ($status)');
        }

        final DocumentSnapshot userSnap = await transaction.get(userRef);
        final DateTime now = DateTime.now();
        DateTime baseDate = now;

        final dynamic rawUser = userSnap.data();
        if (userSnap.exists && rawUser is Map) {
          final dynamic rawExpiry = rawUser['vipExpireDate'];
          if (rawExpiry is Timestamp) {
            final DateTime currentExpiry = rawExpiry.toDate();
            if (currentExpiry.isAfter(now)) {
              baseDate = currentExpiry;
            }
          }
        }

        final DateTime newExpiryDate = baseDate.add(Duration(days: days));

        transaction.set(
          userRef,
          {
            'isVip': true,
            'vipExpireDate': Timestamp.fromDate(newExpiryDate),
            'notificationMessage':
                '🎉 ยินดีด้วย! แอดมินอนุมัติสิทธิ์ VIP $days วันให้คุณเรียบร้อยแล้ว',
            'notificationRead': false,
          },
          SetOptions(merge: true),
        );

        transaction.update(paymentRef, {
          'status': 'approved',
          'slipBase64': FieldValue.delete(),
          'approvedAt': FieldValue.serverTimestamp(),
        });
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ อนุมัติ VIP สำเร็จ'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ เกิดข้อผิดพลาด: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _processingDocIds.remove(docId);
        });
      }
    }
  }

  Future<void> _rejectVip(String docId, String uid) async {
    if (_processingDocIds.contains(docId)) return;

    setState(() {
      _processingDocIds.add(docId);
    });

    try {
      final FirebaseFirestore firestore = FirebaseFirestore.instance;
      final DocumentReference paymentRef =
          firestore.collection('payments').doc(docId);

      await firestore.runTransaction((transaction) async {
        final DocumentSnapshot paymentSnap = await transaction.get(paymentRef);
        final dynamic rawPayment = paymentSnap.data();
        if (!paymentSnap.exists || rawPayment is! Map) {
          throw Exception('ไม่พบรายการชำระเงินนี้');
        }

        final String status = (rawPayment['status'] ?? '').toString();
        if (status != 'pending') {
          throw Exception('รายการนี้ถูกดำเนินการไปแล้ว ($status)');
        }

        transaction.update(paymentRef, {
          'status': 'rejected',
          'slipBase64': FieldValue.delete(),
          'rejectedAt': FieldValue.serverTimestamp(),
        });

        if (uid.trim().isNotEmpty) {
          transaction.set(
            firestore.collection('users').doc(uid),
            {
              'notificationMessage':
                  '❌ แจ้งเตือนการชำระเงิน: สลิปของคุณไม่ถูกต้อง กรุณาติดต่อแอดมิน',
              'notificationRead': false,
            },
            SetOptions(merge: true),
          );
        }
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🚫 ปฏิเสธรายการแล้ว'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ เกิดข้อผิดพลาด: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _processingDocIds.remove(docId);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('ตรวจสอบสลิป VIP',
            style: TextStyle(color: Colors.white, fontSize: 18)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('payments')
            .where('status', isEqualTo: 'pending')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.amber));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                'ไม่มีรายการรอตรวจสอบสลิปในขณะนี้ 👍',
                style: TextStyle(color: Colors.grey, fontSize: 16),
              ),
            );
          }

          final paymentDocs = snapshot.data!.docs;

          return ListView.builder(
            itemCount: paymentDocs.length,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            itemBuilder: (context, index) {
              final doc = paymentDocs[index];
              final dynamic rawData = doc.data();
              if (rawData is! Map) return const SizedBox.shrink();

              final String uid = (rawData['uid'] ?? '').toString();
              final String email =
                  (rawData['email'] ?? 'ไม่ระบุอีเมล').toString();
              final String slipBase64 =
                  (rawData['slipBase64'] ?? '').toString();
              final dynamic packageDays = rawData['days'] ?? 30;
              final String fallbackName =
                  (rawData['displayName'] ?? 'ไม่ระบุชื่อ').toString();
              final bool isBusy = _processingDocIds.contains(doc.id);

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey[900],
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber.withOpacity(0.3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (slipBase64.isNotEmpty) {
                          _showFullImage(context, slipBase64);
                        }
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          width: 95,
                          height: 130,
                          color: Colors.black,
                          child: slipBase64.isNotEmpty
                              ? Image.memory(
                                  base64Decode(slipBase64),
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const Center(
                                    child: Text('Error',
                                        style: TextStyle(
                                            color: Colors.red, fontSize: 11)),
                                  ),
                                )
                              : const Center(
                                  child: Text('ไม่มีรูป',
                                      style: TextStyle(
                                          color: Colors.red, fontSize: 11)),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  fallbackName,
                                  style: const TextStyle(
                                      color: Colors.amber,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                _getPackageName(packageDays),
                                style: const TextStyle(
                                    color: Colors.amberAccent,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(email,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12),
                              overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 4),
                          Text('UID: $uid',
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 10),
                              overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 36,
                                  child: ElevatedButton(
                                    onPressed: isBusy
                                        ? null
                                        : () => _approveVip(
                                            doc.id, uid, packageDays),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      padding: EdgeInsets.zero,
                                    ),
                                    child: isBusy
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white),
                                          )
                                        : const Text('อนุมัติ',
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: SizedBox(
                                  height: 36,
                                  child: ElevatedButton(
                                    onPressed: isBusy
                                        ? null
                                        : () => _rejectVip(doc.id, uid),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red[700],
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      padding: EdgeInsets.zero,
                                    ),
                                    child: const Text('ปฏิเสธ',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13)),
                                  ),
                                ),
                              ),
                            ],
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
