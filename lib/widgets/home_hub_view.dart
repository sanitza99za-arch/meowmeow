// lib/widgets/home_hub_view.dart
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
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
    return k.contains('18+') ||
        k.contains('20+') ||
        k.contains('ผู้ใหญ่') ||
        k.contains('adult') ||
        k.contains('xxx') ||
        RegExp(r'(^|[^a-z])av([^a-z]|$)').hasMatch(k);
  }

  String _adultBadgeLabel(String categoryKey) {
    final k = categoryKey.trim().toLowerCase();
    if (k.contains('20+')) return '20+';
    return '18+';
  }

  int _categorySortPriority(String categoryKey) {
    if (!_isAdultCategory(categoryKey)) return 0;
    final trimmed = categoryKey.trim().toLowerCase();
    if (trimmed == '18+') return 102;
    if (trimmed.contains('20+')) return 101;
    return 100;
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

  String _formatImdbBadge(String rawImdb) {
    final trimmed = rawImdb.trim();
    if (trimmed.isEmpty) return '';

    final scorePart = trimmed.split('/').first.trim();
    final match = RegExp(r'\d+(?:\.\d+)?').firstMatch(scorePart);
    if (match != null) {
      final score = double.tryParse(match.group(0)!);
      if (score != null) {
        final clean = score.toString().replaceFirst(RegExp(r'\.?0+$'), '');
        return '★ $clean';
      }
    }

    return '★ $trimmed';
  }

  String _infoOfItem(dynamic item, {String categoryKey = ''}) {
    final parts = <String>[];

    if (item is Station) {
      if (item.info.trim().isNotEmpty) parts.add(item.info.trim());
      if (item.name.trim().isNotEmpty) parts.add(item.name.trim());
    } else if (item is SeriesGroup) {
      if (item.info.trim().isNotEmpty) parts.add(item.info.trim());
      if (item.groupName.trim().isNotEmpty) parts.add(item.groupName.trim());
      if (item.stations.isNotEmpty) {
        final stationText = item.stations
            .take(10)
            .map((s) => '${s.info} ${s.name}'.trim())
            .where((s) => s.isNotEmpty)
            .join(' ');
        if (stationText.isNotEmpty) parts.add(stationText);
      }
    } else if (item is Map) {
      for (final k in [
        'info',
        'audio',
        'lang',
        'dub',
        'sub',
        'status',
        'title',
        'name',
      ]) {
        final v = item[k]?.toString().trim() ?? '';
        if (v.isNotEmpty) parts.add(v);
      }
    }

    if (categoryKey.trim().isNotEmpty) {
      parts.add(categoryKey.trim());
    }

    return parts.join(' ').toLowerCase();
  }

  bool _hasAudioSub(String text) {
    final t = text.toLowerCase();
    return t.contains('ซับไทย') ||
        t.contains('ซับ ไทย') ||
        t.contains('subthai') ||
        t.contains('sub thai') ||
        t.contains('ซาวแทร็กซ์') ||
        t.contains('soundtrack') ||
        RegExp(r'(^|[\s\(\[\-/|.,])ซับ($|[\s\)\]\-/|.,])').hasMatch(t) ||
        RegExp(r'(^|[\s\(\[\-/|.,])subs?($|[\s\)\]\-/|.,])').hasMatch(t);
  }

  bool _hasAudioDub(String text) {
    final t = text.toLowerCase();
    if (_hasAudioSub(t)) return false;
    return t.contains('พากย์ไทย') ||
        t.contains('พากย์ ไทย') ||
        t.contains('เสียงไทย') ||
        t.contains('เสียงโรง') ||
        t.contains('ไทย ai') ||
        t.contains('พากย์') ||
        t.contains('zoom') ||
        t.contains('ซูม') ||
        RegExp(r'เสียง\s*[:：]?\s*ไทย(?:\s|$)').hasMatch(t) ||
        RegExp(r'(^|[\s\(\[\-/|.,])(dub|thai|th)($|[\s\)\]\-/|.,])')
            .hasMatch(t);
  }

  String _resolveAudioBadge(dynamic item) {
    final infoText = item is Station
        ? item.info.trim()
        : item is SeriesGroup
            ? (item.info.trim().isNotEmpty
                ? item.info.trim()
                : item.stations
                    .take(10)
                    .map((s) => s.info.trim())
                    .where((s) => s.isNotEmpty)
                    .join(' '))
            : item is Map
                ? '${item['info'] ?? ''} ${item['audio'] ?? ''} ${item['lang'] ?? ''} ${item['dub'] ?? ''} ${item['sub'] ?? ''}'
                    .trim()
                : '';

    final titleText = _titleOfItem(item).trim();
    final source = '$infoText $titleText'.trim();
    if (source.isEmpty) return '';

    final hasSub = _hasAudioSub(source);
    final hasDub = _hasAudioDub(source);

    if (hasSub && hasDub) return 'ซับ/พากย์';
    if (hasSub) return 'ซับไทย';
    if (hasDub) return 'พากย์ไทย';
    return '';
  }

  List<String> _detectCardBadges(dynamic item, {String categoryKey = ''}) {
    final isSingleMovie =
        item is Station || (item is SeriesGroup && item.stations.length <= 1);
    final combined = _infoOfItem(item, categoryKey: categoryKey).trim();
    final badges = <String>[];

    final audioBadge = _resolveAudioBadge(item);
    if (audioBadge.isNotEmpty) {
      badges.add(audioBadge);
    }

    if (!isSingleMovie) {
      final rawStatus = item is Map
          ? (item['status'] ?? '').toString().toLowerCase().trim()
          : '';
      if (rawStatus.contains('ยังไม่จบ') ||
          rawStatus.contains('ongoing') ||
          rawStatus.contains('airing') ||
          combined.contains('ยังไม่จบ') ||
          combined.contains('กำลังฉาย')) {
        badges.add('ยังไม่จบ');
      } else if (rawStatus.contains('จบแล้ว') ||
          rawStatus.contains('completed') ||
          rawStatus.contains('ended') ||
          combined.contains('จบแล้ว')) {
        badges.add('จบแล้ว');
      }
    }

    return badges.take(2).toList();
  }

  Color _badgeColor(String badge) {
    if (badge == 'ยังไม่จบ') return Colors.orange.shade700;
    if (badge == 'จบแล้ว') return Colors.blueGrey.shade600;
    if (badge == 'พากย์ไทย') return Colors.teal.shade600;
    if (badge == 'ซับไทย') return Colors.indigo.shade500;
    return Colors.deepPurple.shade500;
  }

  String _getOptimizedImageUrl(String originalUrl) {
    final trimmed = originalUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains('lh3.googleusercontent.com') &&
        !trimmed.contains('=')) {
      return '$trimmed=w400';
    }
    return trimmed;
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

  Widget _buildFallbackBox() {
    return Container(
      color: theme.cardColor,
      alignment: Alignment.center,
      child: Icon(
        Icons.movie_outlined,
        size: 20,
        color: theme.subtitleColor,
      ),
    );
  }

  Widget _buildPlaceholderBox() {
    return Container(
      color: theme.cardColor,
      alignment: Alignment.center,
      child: SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: theme.accentColor,
        ),
      ),
    );
  }

  Widget _buildPosterImage(String image, bool shouldBlur) {
    final optimizedUrl = _getOptimizedImageUrl(image);
    final int memCacheWidth = shouldBlur ? 120 : 300;

    final Widget imageWidget = optimizedUrl.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: optimizedUrl,
            fit: BoxFit.cover,
            memCacheWidth: memCacheWidth,
            placeholder: (_, __) => _buildPlaceholderBox(),
            errorWidget: (_, __, ___) => _buildFallbackBox(),
          )
        : _buildFallbackBox();

    if (!shouldBlur) {
      return SizedBox.expand(child: imageWidget);
    }

    return SizedBox.expand(
      child: RepaintBoundary(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: ColorFiltered(
            colorFilter: ColorFilter.mode(
              Colors.black.withValues(alpha: 0.5),
              BlendMode.darken,
            ),
            child: imageWidget,
          ),
        ),
      ),
    );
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
          final badgeLabel = _adultBadgeLabel(categoryKey);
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
                              child: Text(
                                badgeLabel,
                                style: const TextStyle(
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
                          ? 'เนื้อหาจำกัดอายุ $badgeLabel แตะเพื่อยืนยันและเข้าดูหมวดนี้'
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
                          ? 'เนื้อหาสำหรับผู้ใหญ่ ($badgeLabel)'
                          : _titleOfItem(item);
                      final image = _imageOfItem(item);
                      final formattedImdb = _formatImdbBadge(_imdbOfItem(item));
                      final cardBadges = shouldBlur
                          ? const <String>[]
                          : _detectCardBadges(item, categoryKey: categoryKey);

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
                                            Text(
                                              '$badgeLabel บล็อกไว้',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    else ...[
                                      if (formattedImdb.isNotEmpty)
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
                                              formattedImdb,
                                              style: const TextStyle(
                                                color: Colors.amber,
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (cardBadges.isNotEmpty)
                                        Positioned(
                                          bottom: 4,
                                          left: 4,
                                          child: Wrap(
                                            spacing: 3,
                                            runSpacing: 3,
                                            children: cardBadges
                                                .map(
                                                  (b) => Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 4.5,
                                                      vertical: 1.5,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: _badgeColor(b)
                                                          .withValues(
                                                              alpha: 0.92),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4),
                                                    ),
                                                    child: Text(
                                                      b,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 8.5,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ),
                                    ],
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
