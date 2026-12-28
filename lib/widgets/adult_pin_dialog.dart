// lib/widgets/adult_pin_dialog.dart
import 'dart:math';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_theme.dart';
import '../services/adult_lock_service.dart';

enum AdultPinDialogMode {
  unlock,
  setup,
  change,
}

class AdultPinDialog {
  static String resolveBadge(String? categoryKey) {
    final normalized = (categoryKey ?? '').trim().toLowerCase();
    if (normalized.contains('20+')) {
      return '20+';
    }
    return '18+';
  }

  static Future<bool> show({
    required BuildContext context,
    required AppThemeOption theme,
    AdultPinDialogMode? mode,
    String? categoryKey,
  }) async {
    final bool hasExistingPin = await AdultLockService.hasPin();
    if (!context.mounted) return false;

    final AdultPinDialogMode resolvedMode = mode ??
        (hasExistingPin ? AdultPinDialogMode.unlock : AdultPinDialogMode.setup);
    final String badge = resolveBadge(categoryKey);

    final bool? result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.36),
      builder: (dialogContext) {
        return _LockScreenPinDialog(
          theme: theme,
          mode: resolvedMode,
          badgeLabel: badge,
        );
      },
    );

    return result == true;
  }
}

class _LockScreenPinDialog extends StatefulWidget {
  final AppThemeOption theme;
  final AdultPinDialogMode mode;
  final String badgeLabel;

  const _LockScreenPinDialog({
    required this.theme,
    required this.mode,
    required this.badgeLabel,
  });

  @override
  State<_LockScreenPinDialog> createState() => _LockScreenPinDialogState();
}

class _LockScreenPinDialogState extends State<_LockScreenPinDialog>
    with SingleTickerProviderStateMixin {
  static const int _pinLength = 4;

  // 0 = เดิม (โหมด change), 1 = รหัสหลัก/ปลดล็อก, 2 = ยืนยันรหัส
  int _step = 1;
  String _firstPin = '';
  String _currentInput = '';
  String? _errorText;
  bool _isSubmitting = false;

  late final AnimationController _shakeController;

  @override
  void initState() {
    super.initState();
    _step = widget.mode == AdultPinDialogMode.change ? 0 : 1;
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  void _triggerShake() {
    _shakeController.forward(from: 0);
  }

  String get _ageNumber {
    return widget.badgeLabel.replaceAll('+', '').trim().isEmpty
        ? '18'
        : widget.badgeLabel.replaceAll('+', '').trim();
  }

  String get _title {
    if (widget.mode == AdultPinDialogMode.unlock) {
      return 'ปลดล็อกหมวด ${widget.badgeLabel}';
    }
    if (widget.mode == AdultPinDialogMode.change) {
      if (_step == 0) return 'กรอกรหัสผ่านเดิม';
      if (_step == 1) return 'ตั้งรหัสผ่านใหม่';
      return 'ยืนยันรหัสผ่านใหม่';
    }
    return _step == 1
        ? 'ตั้งรหัสผ่านหมวด ${widget.badgeLabel}'
        : 'ยืนยันรหัสผ่านอีกครั้ง';
  }

  String get _subtitle {
    if (widget.mode == AdultPinDialogMode.unlock) {
      return 'กรอกรหัส 4 หลักเพื่อเข้าชมเนื้อหา';
    }
    if (widget.mode == AdultPinDialogMode.change) {
      if (_step == 0) return 'ยืนยันรหัสเดิมก่อนเปลี่ยนรหัส';
      if (_step == 1) return 'กำหนดรหัสตัวเลข 4 หลัก';
      return 'กรอกรหัสเดิมซ้ำอีกครั้ง';
    }
    return _step == 1
        ? 'กำหนดรหัสตัวเลข 4 หลักสำหรับล็อกหมวด ${widget.badgeLabel}'
        : 'กรอกรหัสเดิมซ้ำอีกครั้งเพื่อบันทึก';
  }

  void _onDigitTap(String digit) {
    if (_isSubmitting || _currentInput.length >= _pinLength) return;

    setState(() {
      _errorText = null;
      _currentInput += digit;
    });

    if (_currentInput.length == _pinLength) {
      _handleCompletedPin(_currentInput);
    }
  }

  void _onBackspace() {
    if (_isSubmitting || _currentInput.isEmpty) return;
    setState(() {
      _errorText = null;
      _currentInput = _currentInput.substring(0, _currentInput.length - 1);
    });
  }

  Future<void> _handleCompletedPin(String pin) async {
    setState(() => _isSubmitting = true);

    if (widget.mode == AdultPinDialogMode.unlock) {
      final valid = await AdultLockService.verifyPin(pin);
      if (!mounted) return;
      if (valid) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _isSubmitting = false;
          _currentInput = '';
          _errorText = 'รหัสผ่านไม่ถูกต้อง';
        });
        _triggerShake();
      }
      return;
    }

    if (widget.mode == AdultPinDialogMode.change && _step == 0) {
      final valid = await AdultLockService.verifyPin(pin);
      if (!mounted) return;
      if (valid) {
        setState(() {
          _step = 1;
          _currentInput = '';
          _isSubmitting = false;
        });
      } else {
        setState(() {
          _isSubmitting = false;
          _currentInput = '';
          _errorText = 'รหัสผ่านเดิมไม่ถูกต้อง';
        });
        _triggerShake();
      }
      return;
    }

    if (_step == 1) {
      setState(() {
        _firstPin = pin;
        _step = 2;
        _currentInput = '';
        _isSubmitting = false;
      });
      return;
    }

    if (pin != _firstPin) {
      setState(() {
        _step = 1;
        _firstPin = '';
        _currentInput = '';
        _isSubmitting = false;
        _errorText = 'รหัสไม่ตรงกัน กรุณาตั้งใหม่อีกครั้ง';
      });
      _triggerShake();
      return;
    }

    await AdultLockService.setPin(pin);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _openVpnStoreOrWeb(BuildContext targetContext) async {
    const androidPackageName = 'com.cloudflare.onedotonedotonedotone';
    const iosAppId = '1423538627';

    final storeSchemes = <Uri>[
      if (defaultTargetPlatform == TargetPlatform.android) ...[
        Uri.parse('market://details?id=$androidPackageName'),
        Uri.parse(
          'https://play.google.com/store/apps/details?id=$androidPackageName',
        ),
      ] else if (defaultTargetPlatform == TargetPlatform.iOS) ...[
        Uri.parse('itms-apps://apps.apple.com/app/id$iosAppId'),
        Uri.parse(
          'https://apps.apple.com/app/1-1-1-1-faster-internet/id$iosAppId',
        ),
      ],
      Uri.parse(
        'https://play.google.com/store/apps/details?id=$androidPackageName',
      ),
      Uri.parse('https://1.1.1.1/'),
    ];

    for (final uri in storeSchemes) {
      try {
        final canOpen = uri.scheme == 'market' || uri.scheme == 'itms-apps'
            ? await canLaunchUrl(uri)
            : true;
        if (!canOpen) continue;

        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (launched) return;
      } catch (_) {
        // ลอง URI ถัดไปในรายการ
      }
    }

    if (!targetContext.mounted) return;
    ScaffoldMessenger.of(targetContext).showSnackBar(
      const SnackBar(
        content: Text(
          'ไม่สามารถเปิดลิงก์ 1.1.1.1 ได้ กรุณาค้นหาด้วยตนเอง',
        ),
      ),
    );
  }

  void _showVpnGuideSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF18181B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.vpn_key_rounded,
                      color: widget.theme.accentColor,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'วิธีเปิด & โหลด VPN',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  '• VPN / DNS ช่วยเปลี่ยนเส้นทางการเชื่อมต่อเมื่อผู้ให้บริการเครือข่ายบล็อกรูปปกหรือวิดีโอ\n'
                  '• วิธีใช้: ติดตั้งแอป 1.1.1.1 เปิดสวิตช์ให้เชื่อมต่อสำเร็จ แล้วค่อยกลับเข้าแอป\n'
                  '• หมายเหตุ: ตอนนี้แอปยังไม่เปิด 1.1.1.1 อัตโนมัติ ต้องกดเปิดเองในแอปภายนอก',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13.5,
                    height: 1.48,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.theme.accentColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _openVpnStoreOrWeb(context);
                    },
                    icon: const Icon(Icons.shop_rounded, size: 19),
                    label: Text(
                      defaultTargetPlatform == TargetPlatform.iOS
                          ? 'เปิด App Store (1.1.1.1)'
                          : 'เปิด Google Play (1.1.1.1)',
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNoticeBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: Colors.amber.withValues(alpha: 0.35),
          width: 0.85,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Colors.amber,
                size: 15.5,
              ),
              const SizedBox(width: 5.5),
              Expanded(
                child: Text(
                  'เนื้อหานี้สำหรับผู้มีอายุ $_ageNumber ปีขึ้นไป',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.vpn_key_rounded,
                color: widget.theme.accentColor,
                size: 14.5,
              ),
              const SizedBox(width: 5.5),
              const Expanded(
                child: Text(
                  'คำแนะนำ: หากรูปปกไม่แสดงหรือเล่นวิดีโอไม่ได้ กรุณาเปิด VPN ก่อนใช้งาน',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: _showVpnGuideSheet,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9.5, vertical: 5),
                decoration: BoxDecoration(
                  color: widget.theme.accentColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: widget.theme.accentColor.withValues(alpha: 0.45),
                    width: 0.85,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.touch_app_rounded,
                      color: widget.theme.accentColor,
                      size: 13.5,
                    ),
                    const SizedBox(width: 4.5),
                    Text(
                      'คลิก · วิธีเปิด & โหลด VPN',
                      style: TextStyle(
                        color: widget.theme.accentColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDots() {
    return AnimatedBuilder(
      animation: _shakeController,
      builder: (context, child) {
        final t = _shakeController.value;
        final decay = 1.0 - t;
        final dx = sin(t * pi * 3.5) * 9.0 * decay;
        final isShaking = _shakeController.isAnimating;

        return Transform.translate(
          offset: Offset(dx, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_pinLength, (index) {
              final filled = index < _currentInput.length;
              const dotColor = Colors.redAccent;
              final borderColor = isShaking
                  ? Colors.redAccent
                  : (filled
                      ? Colors.redAccent
                      : Colors.white.withValues(alpha: 0.65));

              return AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                margin: const EdgeInsets.symmetric(horizontal: 7),
                width: filled ? 13 : 12,
                height: filled ? 13 : 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (filled || isShaking) ? dotColor : Colors.transparent,
                  border: Border.all(
                    color: borderColor,
                    width: 1.6,
                  ),
                  boxShadow: (filled || isShaking)
                      ? [
                          BoxShadow(
                            color: Colors.redAccent.withValues(alpha: 0.55),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
              );
            }),
          ),
        );
      },
    );
  }

  Widget _buildKeyButton(String label, {VoidCallback? onTap, Widget? child}) {
    return SizedBox(
      width: 46,
      height: 46,
      child: Material(
        color: Colors.white.withValues(alpha: 0.10),
        shape: CircleBorder(
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.18),
            width: 0.8,
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Center(
            child: child ??
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                  ),
                ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypad() {
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];

    return Column(
      children: [
        for (final row in rows) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: row
                .map((digit) => _buildKeyButton(
                      digit,
                      onTap: () => _onDigitTap(digit),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            SizedBox(
              width: 46,
              height: 46,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: const Text(
                  'ยกเลิก',
                  style: TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
              ),
            ),
            _buildKeyButton('0', onTap: () => _onDigitTap('0')),
            _buildKeyButton(
              '',
              onTap: _onBackspace,
              child: const Icon(
                Icons.backspace_outlined,
                color: Colors.white,
                size: 17,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 52, vertical: 44),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            constraints: const BoxConstraints(
              maxWidth: 272,
              maxHeight: 540,
            ),
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.22),
                width: 1,
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.20),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.lock_rounded,
                      color: Colors.redAccent,
                      size: 18,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildNoticeBox(),
                  const SizedBox(height: 10),
                  _buildDots(),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 16,
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.redAccent,
                            ),
                          )
                        : Text(
                            _errorText ?? '',
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                  const SizedBox(height: 4),
                  _buildKeypad(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
