// lib/widgets/app_bottom_nav.dart
import 'package:flutter/material.dart';
import '../app_theme.dart';

class AppBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final AppThemeOption? theme;
  final bool visible;

  const AppBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.theme,
    this.visible = true,
  });

  static const _navItems = [
    (
      label: 'หน้าแรก',
      activeIcon: Icons.home,
      inactiveIcon: Icons.home_outlined,
    ),
    (
      label: 'สตรีมมิ่งทีวี',
      activeIcon: Icons.smart_display,
      inactiveIcon: Icons.smart_display_outlined,
    ),
    (
      label: 'หมวดหมู่',
      activeIcon: Icons.folder,
      inactiveIcon: Icons.folder_outlined,
    ),
    (
      label: 'โปรโมต',
      activeIcon: Icons.sports_esports,
      inactiveIcon: Icons.sports_esports_outlined,
    ),
    (
      label: 'Short',
      activeIcon: Icons.bolt,
      inactiveIcon: Icons.bolt_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();

    final activeTheme = theme ?? AppThemeOption.themes.first;
    final safeIndex = currentIndex.clamp(0, _navItems.length - 1);
    final barBgColor = activeTheme.cardColor;
    final borderColor = activeTheme.textColor.withValues(alpha: 0.12);
    final selectedColor = activeTheme.accentColor;
    final unselectedColor = activeTheme.subtitleColor;

    return Container(
      decoration: BoxDecoration(
        color: barBgColor,
        border: Border(
          top: BorderSide(color: borderColor, width: 0.8),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(_navItems.length, (index) {
              final item = _navItems[index];
              final isSelected = safeIndex == index;
              final color = isSelected ? selectedColor : unselectedColor;

              return Expanded(
                child: InkWell(
                  onTap: () => onTap(index),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSelected ? item.activeIcon : item.inactiveIcon,
                        color: color,
                        size: 22,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class BottomSecondaryTabView extends StatelessWidget {
  final AppThemeOption theme;
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const BottomSecondaryTabView({
    super.key,
    required this.theme,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: theme.subtitleColor),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                color: theme.textColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.subtitleColor,
                fontSize: 13,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.accentColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
