// lib/profile_screen.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'widgets/line_service.dart';
import 'login_dialog.dart';
import 'register_dialog.dart';
import 'admin_panel_screen.dart';
import 'payment_history_screen.dart';
import 'watch_history_screen.dart';
import 'settings_screen.dart';
import 'select_avatar_screen.dart';
import 'app_theme.dart';
import 'vip_service.dart';
import 'widgets/profile_header.dart';
import 'widgets/vip_packages_sheet.dart';
import 'widgets/theme_selector_sheet.dart';
import 'widgets/profile_menu_tile.dart';
import 'widgets/edit_username_dialog.dart';
import 'widgets/change_password_dialog.dart';
import 'facebook_login_button.dart';

class ProfileScreen extends StatefulWidget {
  final bool isVip;
  final Function(bool) onVipChanged;
  final AppThemeOption currentTheme;
  final Function(AppThemeOption) onThemeChanged;
  final Map<String, List<dynamic>> rawData;

  const ProfileScreen({
    super.key,
    required this.isVip,
    required this.onVipChanged,
    required this.currentTheme,
    required this.onThemeChanged,
    required this.rawData,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  late bool _currentVip;
  late AppThemeOption _activeTheme;
  DateTime? _vipExpiryDate;
  String? _username;
  String? _selectedAvatar;
  bool _isLoadingData = true;

  @override
  void initState() {
    super.initState();
    _currentVip = widget.isVip;
    _activeTheme = widget.currentTheme;
    _checkCurrentUser();
  }

  Future<void> _checkCurrentUser() async {
    final User? user = _auth.currentUser;
    if (user != null) {
      if (mounted) {
        setState(() {
          _username = user.displayName ?? user.email?.split('@')[0] ?? 'Member';
        });
      }
      await _fetchVipStatus(user.uid);
    } else {
      if (mounted) {
        setState(() {
          _isLoadingData = false;
        });
      }
    }
  }

  Future<void> _fetchVipStatus(String uid) async {
    try {
      final VipStatusResult vipResult = await VipService.getVipStatus();
      final DocumentReference userDocRef =
          _firestore.collection('users').doc(uid);
      final DocumentSnapshot userDoc = await userDocRef.get();

      String? avatar;
      String? notifMessage;
      bool notifRead = true;

      if (userDoc.exists) {
        final dynamic rawData = userDoc.data();
        if (rawData is Map) {
          final dynamic rawAvatar = rawData['selectedAvatar'];
          if (rawAvatar is String && rawAvatar.isNotEmpty) {
            avatar = rawAvatar;
          }

          final dynamic rawNotif = rawData['notificationMessage'];
          if (rawNotif is String) {
            notifMessage = rawNotif;
          }
          notifRead = rawData['notificationRead'] == true;
        }
      }

      if (!mounted) return;
      setState(() {
        _currentVip = vipResult.isVip;
        _vipExpiryDate = vipResult.expireDate;
        if (avatar != null) {
          _selectedAvatar = avatar;
        }
        _isLoadingData = false;
      });
      widget.onVipChanged(vipResult.isVip);

      if (notifMessage != null && notifMessage.isNotEmpty && !notifRead) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(notifMessage!),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 5),
            ),
          );
          try {
            await userDocRef.update({'notificationRead': true});
          } catch (_) {}
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingData = false;
      });
    }
  }

  IconData _getAvatarIcon(String? avatarId) {
    switch (avatarId) {
      case 'avatar_1':
        return Icons.person;
      case 'avatar_2':
        return Icons.face;
      case 'avatar_3':
        return Icons.flash_on;
      case 'avatar_4':
        return Icons.sports_esports;
      case 'avatar_5':
        return Icons.local_fire_department;
      case 'avatar_6':
        return Icons.workspace_premium;
      default:
        return Icons.person;
    }
  }

  void _showRegisterDialog() {
    showDialog(
      context: context,
      builder: (context) => RegisterDialog(
        onRegisterSuccess: (username) {
          setState(() {
            _username = username;
          });
          _checkCurrentUser();
        },
      ),
    );
  }

  void _showLoginDialog() {
    showDialog(
      context: context,
      builder: (context) => LoginDialog(
        onLoginSuccess: () {
          _checkCurrentUser();
        },
      ),
    );
  }

  void _showVipPackagesDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => const VipPackagesSheet(),
    ).then((_) {
      if (mounted) {
        _checkCurrentUser();
      }
    });
  }

  void _showThemeSelector() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _activeTheme.backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => ThemeSelectorSheet(
        currentTheme: _activeTheme,
        onThemeChanged: (selectedTheme) {
          setState(() {
            _activeTheme = selectedTheme;
          });
          widget.onThemeChanged(selectedTheme);
          Navigator.pop(context);
        },
      ),
    );
  }

  void _showEditUsernameDialog() {
    showDialog(
      context: context,
      builder: (context) => EditUsernameDialog(
        currentUsername: _username ?? '',
        theme: _activeTheme,
        onNameUpdated: (newName) {
          setState(() {
            _username = newName;
          });
        },
      ),
    );
  }

  void _showChangePasswordDialog() {
    showDialog(
      context: context,
      builder: (context) => ChangePasswordDialog(theme: _activeTheme),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isAdmin = _auth.currentUser?.email == 'cuton23@hotmail.com';
    final textColor = _activeTheme.textColor;

    return Scaffold(
      backgroundColor: _activeTheme.backgroundColor,
      appBar: AppBar(
        title: Text(
          "โปรไฟล์สมาชิก",
          style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
        ),
        backgroundColor: _activeTheme.backgroundColor,
        elevation: 0,
        iconTheme: IconThemeData(color: textColor),
      ),
      body: _isLoadingData
          ? const Center(
              child: CircularProgressIndicator(color: Colors.redAccent))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                children: [
                  ProfileHeader(
                    username: _username,
                    currentVip: _currentVip,
                    vipExpiryDate: _vipExpiryDate,
                    selectedAvatar: _selectedAvatar,
                    avatarIcon: _getAvatarIcon(_selectedAvatar),
                    textColor: textColor,
                    onEditNameTap: _showEditUsernameDialog,
                    onAvatarTap: () async {
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const SelectAvatarScreen()),
                      );
                      if (result == true) {
                        _checkCurrentUser();
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_username == null) ...[
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey[850],
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: _showLoginDialog,
                            child: const Text('เข้าสู่ระบบ',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: _showRegisterDialog,
                            child: const Text('สมัครสมาชิก',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const FacebookLoginButton(),
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _showVipPackagesDialog,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.card_giftcard, size: 20),
                          SizedBox(width: 6),
                          Text('เติมเงิน / เลือกแพ็กเกจ VIP',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.amber),
                        foregroundColor: Colors.amber,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) =>
                                  const PaymentHistoryScreen()),
                        );
                      },
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.history, size: 18),
                          SizedBox(width: 6),
                          Text('ตรวจสอบสถานะการเติมเงิน / สลิปของฉัน',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_username != null)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(50, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () async {
                        await _auth.signOut();
                        if (!mounted) return;
                        setState(() {
                          _username = null;
                          _currentVip = false;
                          _vipExpiryDate = null;
                          _selectedAvatar = null;
                        });
                        widget.onVipChanged(false);
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('ออกจากระบบเรียบร้อยแล้ว')));
                      },
                      child: const Text('ออกจากระบบ',
                          style:
                              TextStyle(color: Colors.redAccent, fontSize: 13)),
                    ),
                  Divider(color: textColor.withValues(alpha: 0.3), height: 24),
                  ProfileMenuTile(
                    icon: Icons.palette,
                    iconColor: _activeTheme.accentColor,
                    textColor: textColor,
                    title: 'เปลี่ยนธีมและสีสันแอป',
                    subtitle: 'ธีมปัจจุบัน: ${_activeTheme.name}',
                    onTap: _showThemeSelector,
                  ),
                  if (_username != null)
                    ProfileMenuTile(
                      icon: Icons.lock_reset,
                      iconColor: Colors.orangeAccent,
                      textColor: textColor,
                      title: 'เปลี่ยนรหัสผ่าน',
                      subtitle: 'เปลี่ยนรหัสผ่านใหม่ด้วยรหัสผ่านเดิม',
                      onTap: _showChangePasswordDialog,
                    ),
                  ProfileMenuTile(
                    icon: Icons.history_edu,
                    textColor: textColor,
                    title: 'ประวัติการเข้าชม',
                    subtitle: 'ดูรายการหนังหรือซีรีส์ที่คุณเคยเปิดดู',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => WatchHistoryScreen(
                            theme: _activeTheme,
                            rawData: widget.rawData,
                          ),
                        ),
                      );
                    },
                  ),
                  ProfileMenuTile(
                    icon: Icons.chat_bubble_outline,
                    iconColor: Colors.green,
                    textColor: textColor,
                    title: 'ติดต่อแอดมิน / เข้ากลุ่ม LINE',
                    subtitle: 'สอบถามปัญหา หรือติดตามซีรีส์ใหม่ๆ',
                    onTap: () => LineService.launchGroup(context),
                  ),
                  if (isAdmin)
                    ProfileMenuTile(
                      icon: Icons.support_agent,
                      textColor: textColor,
                      title: 'จัดการระบบหลังบ้าน (Admin Panel)',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const AdminPanelScreen()),
                        );
                      },
                    ),
                  ProfileMenuTile(
                    icon: Icons.settings,
                    textColor: textColor,
                    title: 'ตั้งค่าระบบ',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const SettingsScreen()),
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }
}
