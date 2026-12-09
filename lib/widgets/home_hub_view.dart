// lib/widgets/home_hub_view.dart
import 'dart:ui';
import 'package:flutter/material.dart';
import '../api_service.dart';
import '../app_theme.dart';
import '../models.dart';

class HomeHubView extends StatelessWidget {
  final Map<String, List<dynamic>> rawData;
  final AppThemeOption theme;
  final bool isAdultUnlocked;
  final Future<void> Function() onRefresh;
  final void Function(String categoryKey, dynamic item) onItemTap;
  final void Function(String categoryKey) onViewAllCategory;
  final VoidCallback onAdultLockTriggered;

  const HomeHubView({
    super.key,
    required this.rawData,
    required this.theme,
    required this.isAdultUnlocked,
    required this.onRefresh,
    required this.onItemTap,
    required this.onViewAllCategory,
    required this.onAdultLockTriggered,
  });

  bool _isTvCategory(String categoryKey) {
    final trimmed = categoryKey.trim();
    final lower = trimmed.toLowerCase();
    return trimmed == 'TV' ||
        trimmed == 'ทีวี' ||
        lower == 'tv' ||
        trimmed.contains('ทีวี');
  }

  bool _isAdultCategory(String categoryKey) {
    final k = categoryKey.trim().toLowerCase();
    return k == '18+' || k.contains('18+');
  }

  int _categorySortPriority(String categoryKey) {
    final trimmed = categoryKey.trim().toLowerCase();
    if (trimmed.contains('18+') && trimmed != '18+') return 100;
    if (trimmed == '18+') return 101;
    return 0;
  }

  String _titleOfItem(dynamic item) {
    if (item is SeriesGroup) return item.groupName;
    if (item is Station) return item.name;
    if (item is Map) return (item['title'] ?? item['name'] ?? '').toString();
    return '';
  }

  String _imageOfItem(dynamic item) {
    if (item is SeriesGroup) return item.groupImage;
    if (item is Station) return item.image;
    if (item is Map) {
      return (item['image'] ?? item['imageUrl'] ?? '').toString();
    }
    return '';
  }

  String _imdbOfItem(dynamic item) {
    if (item is SeriesGroup) return item.imdb;
    if (item is Station) return item.imdb;
    if (item is Map) return (item['imdb'] ?? '').toString();
    return '';
  }

  void _handleItemPress(String categoryKey, dynamic item) {
    if (_isAdultCategory(categoryKey) && !isAdultUnlocked) {
      onAdultLockTriggered();
      return;
    }
    onItemTap(categoryKey, item);
  }

  void _handleViewAllPress(String categoryKey) {
    if (_isAdultCategory(categoryKey) && !isAdultUnlocked) {
      onAdultLockTriggered();
      return;
    }
    onViewAllCategory(categoryKey);
  }

  Widget _buildPosterImage(String image, bool shouldBlur) {
    if (shouldBlur) {
      final Widget blurredContent = image.isNotEmpty
          ? Image.network(
              image,
              fit: BoxFit.cover,
              cacheWidth: 120,
              errorBuilder: (_, __, ___) => Container(
                color: theme.cardColor,
                alignment: Alignment.center,
                child: Icon(
                  Icons.movie_outlined,
                  size: 20,
                  color: theme.subtitleColor,
                ),
              ),
            )
          : Container(
              color: theme.cardColor,
              alignment: Alignment.center,
              child: Icon(
                Icons.movie_outlined,
                size: 20,
                color: theme.subtitleColor,
              ),
            );

      return SizedBox.expand(
        child: RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: 0.5),
                BlendMode.darken,
              ),
              child: blurredContent,
            ),
          ),
        ),
      );
    }

    final Widget baseImage = image.isNotEmpty
        ? Image.network(
            image,
            fit: BoxFit.cover,
            cacheWidth: 300,
            errorBuilder: (_, __, ___) => Container(
              color: theme.cardColor,
              alignment: Alignment.center,
              child: Icon(
                Icons.movie_outlined,
                size: 20,
                color: theme.subtitleColor,
              ),
            ),
          )
        : Container(
            color: theme.cardColor,
            alignment: Alignment.center,
            child: Icon(
              Icons.movie_outlined,
              size: 20,
              color: theme.subtitleColor,
            ),
          );

    return SizedBox.expand(child: baseImage);
  }

  @override
  Widget build(BuildContext context) {
    final homeCategories = ApiService.categoryUrls.keys
        .where((key) => !_isTvCategory(key))
        .toList()
      ..sort((a, b) {
        final pa = _categorySortPriority(a);
        final pb = _categorySortPriority(b);
        if (pa != pb) return pa.compareTo(pb);
        return 0;
      });

    return RefreshIndicator(
      color: theme.accentColor,
      backgroundColor: theme.cardColor,
      onRefresh: onRefresh,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(0, 10, 0, 84),
        itemCount: homeCategories.length,
        itemBuilder: (context, catIndex) {
          final categoryKey = homeCategories[catIndex];
          final isAdult = _isAdultCategory(categoryKey);
          final shouldBlur = isAdult && !isAdultUnlocked;
          final items = rawData[categoryKey] ?? const [];
          final previewItems = items.take(10).toList();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
                child: Row(
                  children: [
                    Container(
                      width: 3.5,
                      height: 15,
                      decoration: BoxDecoration(
                        color: isAdult ? Colors.redAccent : theme.accentColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              categoryKey,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: theme.textColor,
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (isAdult) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color:
                                      Colors.redAccent.withValues(alpha: 0.5),
                                  width: 0.8,
                                ),
                              ),
                              child: const Text(
                                '18+',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor:
                            isAdult ? Colors.redAccent : theme.accentColor,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _handleViewAllPress(categoryKey),
                      icon: const Text(
                        'ดูทั้งหมด',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      label: const Icon(Icons.chevron_right_rounded, size: 16),
                    ),
                  ],
                ),
              ),
              if (previewItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: theme.cardColor.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: theme.textColor.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Text(
                      shouldBlur
                          ? 'เนื้อหาจำกัดอายุ 18+ แตะเพื่อยืนยันและเข้าดูหมวดนี้'
                          : 'ยังไม่มีรายการในหมวดนี้',
                      style: TextStyle(
                        color: theme.subtitleColor,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 184,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    scrollDirection: Axis.horizontal,
                    itemCount: previewItems.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, idx) {
                      final item = previewItems[idx];
                      final title = shouldBlur
                          ? 'เนื้อหาสำหรับผู้ใหญ่ (18+)'
                          : _titleOfItem(item);
                      final image = _imageOfItem(item);
                      final imdb = _imdbOfItem(item);

                      return SizedBox(
                        width: 102,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(7),
                          onTap: () => _handleItemPress(categoryKey, item),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(7),
                                      child: _buildPosterImage(
                                        image,
                                        shouldBlur,
                                      ),
                                    ),
                                    if (shouldBlur)
                                      Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: Colors.redAccent
                                                    .withValues(alpha: 0.25),
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: Colors.redAccent
                                                      .withValues(alpha: 0.7),
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.lock_rounded,
                                                color: Colors.redAccent,
                                                size: 16,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            const Text(
                                              '18+ บล็อกไว้',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    else if (imdb.isNotEmpty)
                                      Positioned(
                                        top: 4,
                                        left: 4,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4.5,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black
                                                .withValues(alpha: 0.75),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            '★ $imdb',
                                            style: const TextStyle(
                                              color: Colors.amber,
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4.5),
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: shouldBlur
                                      ? Colors.redAccent
                                      : theme.textColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 6),
            ],
          );
        },
      ),
    );
  }
}
