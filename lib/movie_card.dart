// lib/movie_card.dart
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'models.dart';
import 'app_theme.dart';

class MovieCard extends StatefulWidget {
  final dynamic item;
  final bool isVipItem;
  final bool isFavorite;
  final bool isNew;
  final bool isAdult;
  final VoidCallback onTap;
  final VoidCallback onFavoriteToggle;
  final AppThemeOption? theme;

  const MovieCard({
    super.key,
    required this.item,
    required this.isVipItem,
    required this.isFavorite,
    required this.isNew,
    this.isAdult = false,
    required this.onTap,
    required this.onFavoriteToggle,
    this.theme,
  });

  @override
  State<MovieCard> createState() => _MovieCardState();
}

class _MovieCardState extends State<MovieCard> {
  bool _hasFocus = false;

  String _getOptimizedImageUrl(String originalUrl) {
    final trimmed = originalUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains('lh3.googleusercontent.com') &&
        !trimmed.contains('=')) {
      return '$trimmed=w400';
    }
    return trimmed;
  }

  String _extractImageUrl() {
    if (widget.item is SeriesGroup) {
      return (widget.item as SeriesGroup).groupImage;
    } else if (widget.item is Station) {
      return (widget.item as Station).image;
    } else if (widget.item is Map) {
      return widget.item['image'] ?? widget.item['groupImage'] ?? '';
    }
    return '';
  }

  String _extractImdb() {
    if (widget.item is SeriesGroup) {
      return (widget.item as SeriesGroup).imdb;
    } else if (widget.item is Station) {
      return (widget.item as Station).imdb;
    } else if (widget.item is Map) {
      return widget.item['imdb'] ?? '';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    String img = _extractImageUrl();
    String imdbValue = _extractImdb();
    String txt = '';
    String subtitle = '';

    if (widget.item is SeriesGroup) {
      txt = (widget.item as SeriesGroup).groupName;
      subtitle = "มี ${(widget.item as SeriesGroup).stations.length} ตอน";
    } else if (widget.item is Station) {
      txt = (widget.item as Station).name;
      subtitle = (widget.item as Station).info;
    } else if (widget.item is Map) {
      txt = widget.item['name'] ?? widget.item['groupName'] ?? 'ไม่มีชื่อ';
      subtitle = widget.item['info'] ?? 'ซีรีส์';
    }

    final cardBgColor = widget.theme?.cardColor ?? Colors.grey.shade900;
    final textColor = widget.theme?.textColor ?? Colors.white;
    final subtitleColor = widget.theme?.subtitleColor ?? Colors.grey.shade400;
    final accentColor = widget.theme?.accentColor ?? Colors.blue;

    bool shouldBlur = widget.isAdult;

    return Focus(
      onFocusChange: (hasFocus) {
        setState(() {
          _hasFocus = hasFocus;
        });
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          transform: Matrix4.identity().scaled(_hasFocus ? 1.05 : 1.0),
          decoration: BoxDecoration(
            color: cardBgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hasFocus ? accentColor : Colors.transparent,
              width: 3.0,
            ),
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. ส่วนรูปภาพ: ล็อกสัดส่วน 2:3
                  AspectRatio(
                    aspectRatio: 2 / 3,
                    child: ClipRRect(
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(12)),
                      child: Container(
                        color: accentColor.withOpacity(0.15),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CachedNetworkImage(
                              imageUrl: _getOptimizedImageUrl(img),
                              fit: BoxFit.contain,
                              alignment: Alignment.center,
                              memCacheWidth: 300,
                              placeholder: (context, url) => Container(
                                color: cardBgColor,
                                child: Center(
                                  child: SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: accentColor,
                                    ),
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) => const Icon(
                                Icons.broken_image,
                                color: Colors.grey,
                              ),
                            ),

                            // เลเยอร์สำหรับเนื้อหา 18+ (Adult Blur)
                            if (shouldBlur)
                              Container(
                                color: Colors.black.withOpacity(0.7),
                                child: const Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.lock,
                                          color: Colors.amber, size: 32),
                                      SizedBox(height: 4),
                                      Text(
                                        "18+\nแตะเพื่อปลดล็อก",
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 2. ส่วนข้อความชื่อเรื่องด้านล่าง
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          txt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: textColor,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: subtitleColor,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // ปุ่มกดชื่นชอบ (Favorite) มุมขวาบน
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  decoration: BoxDecoration(
                    color: cardBgColor.withOpacity(0.8),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: Icon(
                      widget.isFavorite
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color:
                          widget.isFavorite ? Colors.redAccent : subtitleColor,
                      size: 24,
                    ),
                    constraints:
                        const BoxConstraints(minWidth: 42, minHeight: 42),
                    padding: EdgeInsets.zero,
                    onPressed: widget.onFavoriteToggle,
                  ),
                ),
              ),

              // กลุ่มป้ายประกาศ มุมซ้ายบน (VIP, NEW, IMDB)
              Positioned(
                top: 6,
                left: 6,
                right: 50,
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    if (widget.isVipItem)
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.amber.shade400,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2.5),
                        child: const Text(
                          "👑 VIP",
                          style: TextStyle(
                            color: Colors.black87,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    if (widget.isNew)
                      Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFFFF8C00),
                              Color(0xFFFF3366),
                            ],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2.5),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "✨",
                              style: TextStyle(fontSize: 9),
                            ),
                            SizedBox(width: 3),
                            Text(
                              "NEW",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (imdbValue.isNotEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2.5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              color: Colors.amber,
                              size: 13,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              () {
                                String cleaned = imdbValue.replaceAll(
                                    RegExp(r'[^0-9.]'), '');
                                double? val = double.tryParse(cleaned);
                                if (val != null) {
                                  return '${val.toStringAsFixed(2)}/10';
                                }
                                return imdbValue;
                              }(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
