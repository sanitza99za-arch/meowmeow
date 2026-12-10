// lib/widgets/theme_selector_sheet.dart
import 'package:flutter/material.dart';
import '../app_theme.dart';

class ThemeSelectorSheet extends StatelessWidget {
  final AppThemeOption currentTheme;
  final Function(AppThemeOption) onThemeChanged;

  const ThemeSelectorSheet({
    super.key,
    required this.currentTheme,
    required this.onThemeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: currentTheme.backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment
                .spaceBetween, // 👈 แก้จาก between เป็น spaceBetween
            children: [
              Text(
                'เลือกธีมและสีสันแอป',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: currentTheme.textColor,
                ),
              ),
              IconButton(
                icon: Icon(Icons.close, color: currentTheme.textColor),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: currentTheme.textColor.withOpacity(0.2)),
          const SizedBox(height: 10),

          // ใช้ AppThemeOption.themes แทน AppTheme.themes
          Expanded(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: AppThemeOption.themes.length, // 👈 แก้ตรงนี้
              itemBuilder: (context, index) {
                final themeOption =
                    AppThemeOption.themes[index]; // 👈 แก้ตรงนี้
                final isSelected = themeOption.id == currentTheme.id;

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: themeOption.cardColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? themeOption.accentColor
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: themeOption.accentColor,
                      child: Icon(
                        isSelected ? Icons.check : Icons.palette,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      themeOption.name,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: themeOption.textColor,
                      ),
                    ),
                    subtitle: Text(
                      'ธีมพาสเทลสวยงามสบายตา',
                      style: TextStyle(
                        color: themeOption.subtitleColor,
                        fontSize: 12,
                      ),
                    ),
                    trailing: isSelected
                        ? Icon(Icons.radio_button_checked,
                            color: themeOption.accentColor)
                        : Icon(Icons.radio_button_off,
                            color: themeOption.subtitleColor),
                    onTap: () {
                      // 1. ส่งค่าธีมใหม่กลับไปอัปเดตแอป
                      onThemeChanged(themeOption);

                      // 2. ปิด BottomSheet ทันทีเพื่อให้หน้าจอปัจจุบันรีเฟรช
                      Navigator.pop(context);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
