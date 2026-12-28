// lib/widgets/category_chooser_view.dart
import 'package:flutter/material.dart';
import '../api_service.dart';
import '../app_theme.dart';

class CategoryChooserView extends StatelessWidget {
  final Map<String, List<dynamic>> rawData;
  final AppThemeOption theme;
  final int selectedCategoryIndex;
  final ValueChanged<int> onSelectCategory;

  const CategoryChooserView({
    super.key,
    required this.rawData,
    required this.theme,
    required this.selectedCategoryIndex,
    required this.onSelectCategory,
  });

  bool _isAdultCategory(String categoryKey) {
    final k = categoryKey.trim().toLowerCase();
    return k.contains('18+') ||
        k.contains('20+') ||
        k.contains('ผู้ใหญ่') ||
        k.contains('adult') ||
        k.contains('xxx') ||
        RegExp(r'(^|[^a-z])av([^a-z]|$)').hasMatch(k);
  }

  String? _adultBadge(String categoryKey) {
    final k = categoryKey.trim().toLowerCase();
    if (k.contains('20+')) return '20+';
    if (_isAdultCategory(categoryKey)) return '18+';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final categories = ApiService.categoryUrls.keys.toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        Text(
          'เลือกหมวดหมู่ทั้งหมด',
          style: TextStyle(
            color: theme.textColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'กดเลือกหมวดที่ต้องการเพื่อเปิดดูรายการทันที',
          style: TextStyle(
            color: theme.subtitleColor,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 14),
        ...List.generate(categories.length, (idx) {
          final categoryName = categories[idx];
          final count = (rawData[categoryName] ?? const []).length;
          final isCurrentTab = selectedCategoryIndex == idx;
          final isAdult = _isAdultCategory(categoryName);
          final badge = _adultBadge(categoryName);

          final borderColor = isAdult
              ? Colors.redAccent.withValues(alpha: isCurrentTab ? 0.9 : 0.45)
              : (isCurrentTab
                  ? theme.accentColor
                  : theme.textColor.withValues(alpha: 0.1));

          final iconColor = isAdult
              ? Colors.redAccent
              : (isCurrentTab ? theme.accentColor : theme.subtitleColor);

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onSelectCategory(idx),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: borderColor,
                      width: isCurrentTab ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isAdult
                            ? Icons.lock_outline_rounded
                            : Icons.folder_open_rounded,
                        color: iconColor,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                categoryName,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: theme.textColor,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (badge != null) ...[
                              const SizedBox(width: 7),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color:
                                      Colors.redAccent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color:
                                        Colors.redAccent.withValues(alpha: 0.5),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  badge,
                                  style: const TextStyle(
                                    color: Colors.redAccent,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (count > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color:
                                (isAdult ? Colors.redAccent : theme.accentColor)
                                    .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '$count รายการ',
                            style: TextStyle(
                              color: isAdult
                                  ? Colors.redAccent
                                  : theme.accentColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Icon(
                        Icons.chevron_right_rounded,
                        color: theme.subtitleColor,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
