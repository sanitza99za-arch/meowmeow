import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image/image.dart' as img;

class PaymentScreen extends StatefulWidget {
  final int selectedDays;

  const PaymentScreen({super.key, this.selectedDays = 30});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  File? _imageFile;
  Uint8List? _webImageBytes;
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = false;

  String _getQrCodeAsset() {
    switch (widget.selectedDays) {
      case 7:
        return 'assets/qr_7days.png';
      case 30:
        return 'assets/qr_30days.png';
      case 60:
        return 'assets/qr_60days.png';
      case 90:
        return 'assets/qr_90days.png';
      case 365:
        return 'assets/qr_365days.png';
      default:
        return 'assets/qr_30days.png';
    }
  }

  int _getPackagePrice() {
    switch (widget.selectedDays) {
      case 7:
        return 15;
      case 30:
        return 40;
      case 60:
        return 75;
      case 90:
        return 110;
      case 365:
        return 420;
      default:
        return 40;
    }
  }

  String _getPackageName() {
    final int price = _getPackagePrice();
    return 'แพ็กเกจ VIP ${widget.selectedDays} วัน (ราคา $price บาท)';
  }

  Future<void> _pickSlipImage() async {
    final XFile? pickedFile = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1000,
      maxHeight: 1000,
      imageQuality: 75,
    );

    if (pickedFile != null) {
      if (kIsWeb) {
        final bytes = await pickedFile.readAsBytes();
        if (!mounted) return;
        setState(() {
          _webImageBytes = bytes;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _imageFile = File(pickedFile.path);
        });
      }
    }
  }

  Future<String> _resolveDisplayName(User user) async {
    try {
      final DocumentSnapshot userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final dynamic rawData = userDoc.data();
      if (userDoc.exists && rawData is Map) {
        final dynamic username = rawData['username'];
        if (username is String && username.trim().isNotEmpty) {
          return username.trim();
        }
      }
    } catch (_) {}

    if (user.displayName != null && user.displayName!.trim().isNotEmpty) {
      return user.displayName!.trim();
    }
    if (user.email != null && user.email!.contains('@')) {
      return user.email!.split('@')[0];
    }
    return 'ไม่ระบุชื่อ';
  }

  Future<void> _submitPayment() async {
    if (_imageFile == null && _webImageBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาแนบรูปสลิปโอนเงินก่อนยืนยัน')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw Exception('ไม่ได้เข้าสู่ระบบ');
      }

      Uint8List? imageBytes =
          kIsWeb ? _webImageBytes : await _imageFile!.readAsBytes();

      if (imageBytes != null) {
        final img.Image? originalImage = img.decodeImage(imageBytes);
        if (originalImage != null) {
          final img.Image resizedImage =
              img.copyResize(originalImage, width: 600);
          imageBytes = Uint8List.fromList(
            img.encodeJpg(resizedImage, quality: 60),
          );
        }
      }

      if (imageBytes == null) {
        throw Exception('ไม่สามารถอ่านข้อมูลรูปภาพได้');
      }

      final String base64Image = base64Encode(imageBytes);
      final String displayName = await _resolveDisplayName(user);
      final int price = _getPackagePrice();

      await FirebaseFirestore.instance.collection('payments').add({
        'uid': user.uid,
        'email': user.email ?? 'no-email',
        'displayName': displayName,
        'slipBase64': base64Image,
        'days': widget.selectedDays,
        'amount': price,
        'packageName': _getPackageName(),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('ส่งสลิปสำเร็จ! กรุณารอแอดมินตรวจสอบสักครู่')),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เกิดข้อผิดพลาด: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasImage =
        kIsWeb ? (_webImageBytes != null) : (_imageFile != null);

    return Scaffold(
      appBar: AppBar(
        title: const Text('ชำระเงิน / สมัครสมาชิก VIP',
            style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      backgroundColor: Colors.grey[900],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Text(
              'สแกน QR Code เพื่อชำระเงิน',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(
              _getPackageName(),
              style: const TextStyle(color: Colors.amber, fontSize: 16),
            ),
            const SizedBox(height: 20),
            Container(
              height: 220,
              width: 220,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                image: DecorationImage(
                  image: AssetImage(_getQrCodeAsset()),
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 30),
            const Divider(color: Colors.grey),
            const SizedBox(height: 15),
            const Text(
              'แนบหลักฐานการโอนเงิน (สลิป)',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 15),
            hasImage
                ? Stack(
                    alignment: Alignment.topRight,
                    children: [
                      Container(
                        height: 250,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.amber),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: kIsWeb
                            ? Image.memory(_webImageBytes!, fit: BoxFit.contain)
                            : Image.file(_imageFile!, fit: BoxFit.contain),
                      ),
                      IconButton(
                        icon: const Icon(Icons.cancel,
                            color: Colors.red, size: 30),
                        onPressed: () {
                          setState(() {
                            _imageFile = null;
                            _webImageBytes = null;
                          });
                        },
                      ),
                    ],
                  )
                : OutlinedButton.icon(
                    onPressed: _pickSlipImage,
                    icon: const Icon(Icons.image, color: Colors.amber),
                    label: const Text('เลือกรูปสลิปจากอัลบั้ม',
                        style: TextStyle(color: Colors.amber)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.amber),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                    ),
                  ),
            const SizedBox(height: 30),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submitPayment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.black)
                    : const Text('ยืนยันการแจ้งชำระเงิน',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
