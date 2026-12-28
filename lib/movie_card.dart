// lib/movie_card.dart
import 'dart:ui';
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
  final String adultBadge;
  final bool isLandscape;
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
    this.adultBadge = '18+',
    this.isLandscape = false,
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
      return (widget.item['image'] ?? widget.item['groupImage'] ?? '')
          .toString();
    }
    return '';
  }

  String _extractImdb() {
    if (widget.item is SeriesGroup) {
      return (widget.item as SeriesGroup).imdb;
    } else if (widget.item is Station) {
      return (widget.item as Station).imdb;
    } else if (widget.item is Map) {
      return (widget.item['imdb'] ?? '').toString();
    }
    return '';
  }

  bool _isSingleEpisodeOrMovie() {
    final item = widget.item;
    if (item is Station) return true;
    if (item is SeriesGroup) return item.stations.length <= 1;
    if (item is Map && item['stations'] is List) {
      return (item['stations'] as List).length <= 1;
    }
    return true;
  }

  String _extractCompletionBadge() {
    if (_isSingleEpisodeOrMovie()) return '';

    final buffer = StringBuffer();
    final item = widget.item;

    if (item is SeriesGroup) {
      buffer.write('${item.groupName} ${item.status} ');
      for (final st in item.stations.take(6)) {
        buffer.write('${st.name} ${st.info} ');
      }
    } else if (item is Station) {
      buffer.write('${item.name} ${item.info} ');
    } else if (item is Map) {
      buffer.write(
        '${item['title'] ?? ''} ${item['name'] ?? ''} ${item['groupName'] ?? ''} ${item['info'] ?? ''} ${item['status'] ?? ''} ',
      );
    }

    final text = buffer.toString().toLowerCase();
    if (text.contains('ยังไม่จบ') ||
        text.contains('ongoing') ||
        text.contains('airing')) {
      return 'ยังไม่จบ';
    }
    if (text.contains('จบแล้ว') ||
        text.contains('completed') ||
        text.contains('ended')) {
      return 'จบแล้ว';
    }
    return '';
  }

  String _extractAudioBadge() {
    final item = widget.item;
    String infoText = '';
    String titleText = '';

    if (item is Station) {
      infoText = item.info.trim();
      titleText = item.name.trim();
    } else if (item is SeriesGroup) {
      infoText = item.info.trim().isNotEmpty
          ? item.info.trim()
          : item.stations
              .take(10)
              .map((s) => s.info.trim())
              .where((s) => s.isNotEmpty)
              .join(' ');
      titleText = item.groupName.trim();
    } else if (item is Map) {
      infoText =
          '${item['info'] ?? ''} ${item['audio'] ?? ''} ${item['lang'] ?? ''} ${item['dub'] ?? ''} ${item['sub'] ?? ''}'
              .trim();
      titleText =
          (item['title'] ?? item['name'] ?? item['groupName'] ?? '').toString();
    }

    final source = '$infoText $titleText'.toLowerCase().trim();
    if (source.isEmpty) return '';

    final hasSub = source.contains('ซับไทย') ||
        source.contains('ซับ ไทย') ||
        source.contains('subthai') ||
        source.contains('sub thai') ||
        source.contains('ซาวแทร็กซ์') ||
        source.contains('soundtrack') ||
        RegExp(r'(^|[\s\(\[\-/|.,])ซับ($|[\s\)\]\-/|.,])').hasMatch(source) ||
        RegExp(r'(^|[\s\(\[\-/|.,])subs?($|[\s\)\]\-/|.,])').hasMatch(source);

    final hasDub = !hasSub &&
        (source.contains('พากย์ไทย') ||
            source.contains('พากย์ ไทย') ||
            source.contains('เสียงไทย') ||
            source.contains('เสียงโรง') ||
            source.contains('ไทย ai') ||
            source.contains('พากย์') ||
            source.contains('zoom') ||
            source.contains('ซูม') ||
            RegExp(r'เสียง\s*[:：]?\s*ไทย(?:\s|$)').hasMatch(source) ||
            RegExp(r'(^|[\s\(\[\-/|.,])(dub|thai|th)($|[\s\)\]\-/|.,])')
                .hasMatch(source));

    if (hasSub && hasDub) return 'ซับ/พากย์';
    if (hasSub) return 'ซับไทย';
    if (hasDub) return 'พากย์ไทย';
    return '';
  }

  String _extractLatestEpisodeBadge() {
    if (_isSingleEpisodeOrMovie()) return '';

    final item = widget.item;

    ({double? labeled, double? rangeMax, double? other}) extractParts(
        String raw) {
      final text = raw.trim();
      if (text.isEmpty) {
        return (labeled: null, rangeMax: null, other: null);
      }

      final cleaned = text.replaceAll(
        RegExp(
          r'\b(?:s(?:eason)?\s*\d+|ss\s*\d+|20\d{2}|19\d{2}|4k|2k|1080p|720p|480p|hd|fhd|uhd|18\+|20+)\b',
          caseSensitive: false,
        ),
        ' ',
      );

      double? bestLabeled;
      for (final m in RegExp(
        r'(?:ep\.?|ตอนที่|ตอน|episode|^e)\s*[:#\-_.]?\s*([0-9]+(?:\.[0-9]+)?)',
        caseSensitive: false,
      ).allMatches(cleaned)) {
        final v = double.tryParse(m.group(1)!);
        if (v != null && (bestLabeled == null || v > bestLabeled)) {
          bestLabeled = v;
        }
      }

      double? bestRangeMax;
      for (final m in RegExp(
        r'(?<!\d)(\d+(?:\.\d+)?)\s*[-–~ถึง]\s*(\d+(?:\.\d+)?)(?!\d)',
      ).allMatches(cleaned)) {
        final endVal = double.tryParse(m.group(2)!);
        if (endVal != null && (bestRangeMax == null || endVal > bestRangeMax)) {
          bestRangeMax = endVal;
        }
      }

      double? bestNumber;
      for (final m in RegExp(r'(?<!\d)([0-9]+(?:\.[0-9]+)?)(?!\d)')
          .allMatches(cleaned)) {
        final v = double.tryParse(m.group(1)!);
        if (v != null && (bestNumber == null || v > bestNumber)) {
          bestNumber = v;
        }
      }

      return (labeled: bestLabeled, rangeMax: bestRangeMax, other: bestNumber);
    }

    String formatEp(double val) {
      if (val == val.truncateToDouble()) {
        return 'EP.${val.toInt()}';
      }
      return 'EP.$val';
    }

    List<String> names = [];
    int totalStations = 0;

    if (item is SeriesGroup) {
      totalStations = item.stations.length;
      names = item.stations.map((s) => s.name).toList();
      if (names.isEmpty && item.groupName.isNotEmpty) {
        names = [item.groupName];
      }
    } else if (item is Station) {
      totalStations = 1;
      names = [item.name];
    } else if (item is Map) {
      if (item['stations'] is List) {
        final list = item['stations'] as List;
        totalStations = list.length;
        names =
            list.whereType().map((s) => s['name']?.toString() ?? '').toList();
      }
      if (names.isEmpty) {
        final singleName =
            (item['name'] ?? item['title'] ?? item['groupName'] ?? '')
                .toString()
                .trim();
        if (singleName.isNotEmpty) {
          totalStations = 1;
          names = [singleName];
        }
      }
    }

    if (names.isEmpty) return '';

    double? maxLabeled;
    double? maxRange;
    double? maxOther;

    for (final raw in names) {
      final targets = <String>[raw];
      final dashMatch = RegExp(r'\s[-–—]\s').allMatches(raw);
      if (dashMatch.isNotEmpty) {
        targets.add(raw.substring(dashMatch.last.end).trim());
      }

      for (final t in targets) {
        final p = extractParts(t);
        if (p.labeled != null &&
            (maxLabeled == null || p.labeled! > maxLabeled)) {
          maxLabeled = p.labeled;
        }
        if (p.rangeMax != null &&
            (maxRange == null || p.rangeMax! > maxRange)) {
          maxRange = p.rangeMax;
        }
        if (p.other != null && (maxOther == null || p.other! > maxOther)) {
          maxOther = p.other;
        }
      }
    }

    if (maxRange != null && (maxLabeled == null || maxRange >= maxLabeled)) {
      return formatEp(maxRange);
    }

    if (maxLabeled != null) {
      return formatEp(maxLabeled);
    }

    if (maxOther != null) {
      return formatEp(maxOther);
    }

    return totalStations > 0 ? '$totalStations ตอน' : '';
  }

  Widget _buildGoldBadge({
    required Widget child,
    required Color backgroundColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: Colors.amber.withValues(alpha: 0.92),
          width: 1.0,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final img = _extractImageUrl();
    final imdbValue = _extractImdb();
    final completionBadge = _extractCompletionBadge();
    final audioBadge = _extractAudioBadge();
    final latestEpisodeBadge = _extractLatestEpisodeBadge();
    String txt = '';
    String subtitle = '';

    if (widget.item is SeriesGroup) {
      txt = (widget.item as SeriesGroup).groupName;
      subtitle = "มี ${(widget.item as SeriesGroup).stations.length} ตอน";
    } else if (widget.item is Station) {
      txt = (widget.item as Station).name;
      subtitle = (widget.item as Station).info;
    } else if (widget.item is Map) {
      txt = (widget.item['name'] ?? widget.item['groupName'] ?? 'ไม่มีชื่อ')
          .toString();
      subtitle = (widget.item['info'] ?? 'ซีรีส์').toString();
    }

    final cardBgColor = widget.theme?.cardColor ?? Colors.grey.shade900;
    final textColor = widget.theme?.textColor ?? Colors.white;
    final subtitleColor = widget.theme?.subtitleColor ?? Colors.grey.shade400;
    final accentColor = widget.theme?.accentColor ?? Colors.blue;

    final bool shouldBlur = widget.isAdult;
    final bool isLandscape = widget.isLandscape;
    final String badge =
        widget.adultBadge.trim().isEmpty ? '18+' : widget.adultBadge.trim();
    final String displayTitle =
        shouldBlur ? 'เนื้อหาสำหรับผู้ใหญ่ ($badge)' : txt;
    final String displaySubtitle =
        shouldBlur ? 'แตะเพื่อกรอก PIN ปลดล็อก' : subtitle;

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
                  // 1. ส่วนรูปภาพ: 3:2 สำหรับหมวด 18+/20+ (isLandscape) / 2:3 สำหรับหมวดอื่น
                  AspectRatio(
                    aspectRatio: isLandscape ? 3 / 2 : 2 / 3,
                    child: ClipRRect(
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(12)),
                      child: Container(
                        color: accentColor.withValues(alpha: 0.15),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ImageFiltered(
                              imageFilter: ImageFilter.blur(
                                sigmaX: shouldBlur ? 12 : 0,
                                sigmaY: shouldBlur ? 12 : 0,
                              ),
                              child: CachedNetworkImage(
                                imageUrl: _getOptimizedImageUrl(img),
                                fit:
                                    isLandscape ? BoxFit.cover : BoxFit.contain,
                                alignment: Alignment.center,
                                memCacheWidth: shouldBlur
                                    ? 120
                                    : (isLandscape ? 330 : 300),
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
                                errorWidget: (context, url, error) =>
                                    const Icon(
                                  Icons.broken_image,
                                  color: Colors.grey,
                                ),
                              ),
                            ),

                            // เลเยอร์สำหรับเนื้อหาผู้ใหญ่ (Adult Blur)
                            if (shouldBlur)
                              Container(
                                color: Colors.black.withValues(alpha: 0.55),
                                child: Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.lock_rounded,
                                          color: Colors.amber, size: 32),
                                      const SizedBox(height: 4),
                                      Text(
                                        "$badge\nแตะเพื่อปลดล็อก",
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                            // แถวล่าง: รวมป้ายสถานะ/เสียง และตอนล่าสุดใน Row เดียวกัน ไม่ให้ซ้อนกัน
                            if (!shouldBlur &&
                                (completionBadge.isNotEmpty ||
                                    audioBadge.isNotEmpty ||
                                    latestEpisodeBadge.isNotEmpty))
                              Positioned(
                                left: 6,
                                right: 6,
                                bottom: 6,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: Wrap(
                                        spacing: 4,
                                        runSpacing: 4,
                                        children: [
                                          if (completionBadge.isNotEmpty)
                                            _buildGoldBadge(
                                              backgroundColor:
                                                  completionBadge == 'ยังไม่จบ'
                                                      ? const Color(0xFFB45309)
                                                          .withValues(
                                                              alpha: 0.92)
                                                      : const Color(0xFF065F46)
                                                          .withValues(
                                                              alpha: 0.92),
                                              child: Text(
                                                completionBadge,
                                                maxLines: 1,
                                                softWrap: false,
                                                overflow: TextOverflow.fade,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          if (audioBadge.isNotEmpty)
                                            _buildGoldBadge(
                                              backgroundColor: audioBadge ==
                                                      'ซับไทย'
                                                  ? Colors.indigo.shade600
                                                      .withValues(alpha: 0.94)
                                                  : Colors.teal.shade700
                                                      .withValues(alpha: 0.94),
                                              child: Text(
                                                audioBadge,
                                                maxLines: 1,
                                                softWrap: false,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (latestEpisodeBadge.isNotEmpty) ...[
                                      const SizedBox(width: 4),
                                      _buildGoldBadge(
                                        backgroundColor: const Color(0xFFDC2626)
                                            .withValues(alpha: 0.94),
                                        child: Text(
                                          latestEpisodeBadge,
                                          maxLines: 1,
                                          softWrap: false,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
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
                          displayTitle,
                          maxLines: isLandscape ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: textColor,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          displaySubtitle,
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
                    color: cardBgColor.withValues(alpha: 0.8),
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
                      _buildGoldBadge(
                        backgroundColor: Colors.amber.shade400,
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
                          border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.92),
                            width: 1.0,
                          ),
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
                      _buildGoldBadge(
                        backgroundColor: Colors.black.withValues(alpha: 0.88),
                        child: Text(
                          () {
                            final cleaned = imdbValue
                                .split('/')
                                .first
                                .replaceAll(RegExp(r'[^0-9.]'), '');
                            final val = double.tryParse(cleaned);
                            if (val != null) {
                              final formatted = val
                                  .toString()
                                  .replaceFirst(RegExp(r'\.?0+$'), '');
                              return '★ $formatted';
                            }
                            return '★ $imdbValue';
                          }(),
                          style: const TextStyle(
                            color: Colors.amber,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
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
