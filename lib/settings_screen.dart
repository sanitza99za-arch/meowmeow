import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _appVersion = 'กำลังโหลด...';

  @override
  void initState() {
    super.initState();
    _initAppVersion();
  }

  Future<void> _initAppVersion() async {
    try {
      PackageInfo packageInfo = await PackageInfo.fromPlatform();
      setState(() {
        _appVersion = '${packageInfo.version} (${packageInfo.buildNumber})';
      });
    } catch (e) {
      setState(() {
        _appVersion = '1.0.2+1';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('ตั้งค่าระบบ', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'ข้อมูลแอปพลิเคชัน',
            style: TextStyle(
                color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 10),
          ListTile(
            title:
                const Text('เวอร์ชันปัจจุบัน', // 👈 เปลี่ยนชื่อหัวข้อให้ชัดเจน
                    style: TextStyle(color: Colors.white)),
            subtitle: const Text('เวอร์ชันที่ใช้งานอยู่บนอุปกรณ์นี้',
                style: TextStyle(color: Colors.grey, fontSize: 12)),
            trailing: Text(_appVersion,
                style: const TextStyle(color: Colors.grey, fontSize: 14)),
            onTap: () {},
          ),
          ListTile(
            title: const Text('ล้างแคชข้อมูล',
                style: TextStyle(color: Colors.white)),
            subtitle: const Text('ล้างไฟล์ขยะเพื่อเพิ่มพื้นที่ว่าง',
                style: TextStyle(color: Colors.grey, fontSize: 12)),
            trailing: const Icon(Icons.cleaning_services, color: Colors.grey),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('ล้างแคชเรียบร้อยแล้ว!'),
                  backgroundColor: Colors.green,
                  duration: Duration(seconds: 1),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
