// lib/episode_screen.dart
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'doh_helper.dart';
import 'models.dart';
import 'movie_detail_screen.dart';
import 'stream_url_helper.dart';
import 'video_player_screen.dart';
import 'web_video_sniffer.dart';

class EpisodeScreen extends StatefulWidget {
  final SeriesGroup group;
  final AppThemeOption theme;
  final String? categoryKey;
  final String? subCategory;
  final List<dynamic>? categoryItems;
  final List<dynamic>? allItems;
  final bool Function(dynamic)? isFavorite;
  final Function(dynamic)? onFavoriteToggle;

  const EpisodeScreen({
    super.key,
    required this.group,
    required this.theme,
    this.categoryKey,
    this.subCategory,
    this.categoryItems,
    this.allItems,
    this.isFavorite,
    this.onFavoriteToggle,
  });

  @override
  State<EpisodeScreen> createState() => _EpisodeScreenState();
}

class _EpisodeScreenState extends State<EpisodeScreen> {
  final Random _random = Random();
  late List<dynamic> _sequels;
  late List<dynamic> _recommended;
  bool? _localFavOverride;

  @override
  void initState() {
    super.initState();
    _sequels = _buildSequelList();
    _recommended = _getRecommendedItems(_sequels);
  }

  @override
  void didUpdateWidget(covariant EpisodeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group != widget.group) {
      _localFavOverride = null;
      _sequels = _buildSequelList();
      _recommended = _getRecommendedItems(_sequels);
    }
  }

  bool get _isAdultCategory {
    final key = (widget.categoryKey ?? '').trim().toLowerCase();
    final sub = (widget.subCategory ?? '').trim().toLowerCase();
    final combined = '$key $sub';
    final isVertical =
        combined.contains('จอตั้ง') || combined.contains('vertical');
    final isAdult = combined.contains('18+') ||
        combined.contains('ผู้ใหญ่') ||
        combined.contains('adult') ||
        combined.contains('xxx') ||
        RegExp(r'(^|[^a-z])av([^a-z]|$)').hasMatch(combined);
    return isAdult && !isVertical;
  }

  Map<String, String>? _headersFromStation(Station? station) {
    if (station == null) return null;
    final headers = <String, String>{
      if (station.referer.trim().isNotEmpty) 'Referer': station.referer.trim(),
      if (station.userAgent.trim().isNotEmpty)
        'User-Agent': station.userAgent.trim(),
    };
    return headers.isEmpty ? null : headers;
  }

  Map<String, String>? _headersOfItem(dynamic item) {
    if (item is Station) return _headersFromStation(item);
    if (item is SeriesGroup && item.stations.isNotEmpty) {
      return _headersFromStation(item.stations.first);
    }
    return null;
  }

  String _formatEpisodeLabel(String rawName, int fallbackIndex) {
    final cleaned = rawName.trim();
    if (cleaned.isEmpty || cleaned == 'ไม่มีชื่อ') {
      return 'EP ${fallbackIndex + 1}';
    }

    final epToken = RegExp(
      r'(?:ตอน(?:ที่)?|ep\.?|episode)\s*0*([0-9]+)(?!\s*[-–—~ถึง]\s*\d+)',
      caseSensitive: false,
    );
    final rangeToken = RegExp(
      r'(?:ตอน(?:ที่)?|ep\.?|episode)\s*0*([0-9]+)\s*[-–—~ถึง]\s*0*([0-9]+)',
      caseSensitive: false,
    );

    final dashSplit = cleaned.split(RegExp(r'\s+-\s+'));
    if (dashSplit.length >= 2) {
      final tailMatch = epToken.allMatches(dashSplit.last).toList();
      if (tailMatch.isNotEmpty) {
        final numVal = int.tryParse(tailMatch.last.group(1)!);
        return 'EP ${numVal ?? tailMatch.last.group(1)!}';
      }
    }

    final rangeMatch = rangeToken.firstMatch(cleaned);
    if (rangeMatch != null) {
      final startVal = int.tryParse(rangeMatch.group(1)!)?.toString() ??
          rangeMatch.group(1)!;
      final endVal = int.tryParse(rangeMatch.group(2)!)?.toString() ??
          rangeMatch.group(2)!;
      return 'EP $startVal-$endVal';
    }

    final singleMatches = epToken.allMatches(cleaned).toList();
    if (singleMatches.isNotEmpty) {
      final rawNum = singleMatches.last.group(1)!;
      return 'EP ${int.tryParse(rawNum) ?? rawNum}';
    }

    final matches = RegExp(r'\d+').allMatches(cleaned).toList();
    if (matches.isNotEmpty) {
      final validNumbers = matches
          .map((m) => m.group(0) ?? '')
          .where((numStr) =>
              numStr.isNotEmpty &&
              !(numStr.length == 4 &&
                  (numStr.startsWith('19') || numStr.startsWith('20'))))
          .toList();
      if (validNumbers.isNotEmpty) {
        final target =
            validNumbers.length > 1 ? validNumbers.last : validNumbers.first;
        return 'EP ${int.tryParse(target) ?? target}';
      }
    }

    return 'EP ${fallbackIndex + 1}';
  }

  String _itemTitle(dynamic item) {
    if (item is SeriesGroup) return item.groupName;
    if (item is Station) return item.name;
    if (item is Map) {
      return (item['title'] ?? item['name'] ?? item['groupName'] ?? '')
          .toString();
    }
    return '';
  }

  String _itemImage(dynamic item) {
    if (item is SeriesGroup) return item.groupImage;
    if (item is Station) return item.image;
    if (item is Map) {
      return (item['image'] ?? item['imageUrl'] ?? item['groupImage'] ?? '')
          .toString();
    }
    return '';
  }

  String _optimizeRecImageUrl(String originalUrl) {
    final trimmed = originalUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains('lh3.googleusercontent.com') &&
        !trimmed.contains('=')) {
      return '$trimmed=w400';
    }
    return trimmed;
  }

  String _itemImdb(dynamic item) {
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

  String _matchCompletionKeyword(String raw) {
    final text = raw.toLowerCase().trim();
    if (text.isEmpty) return '';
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

  String _detectCompletionStatus(dynamic item) {
    final candidates = <String>[];

    if (item is SeriesGroup) {
      candidates.add(item.status);
      candidates.add(item.info);
      for (final st in item.stations.take(6)) {
        candidates.add(st.info);
      }
      candidates.add(item.groupName);
      for (final st in item.stations.take(6)) {
        candidates.add(st.name);
      }
    } else if (item is Station) {
      candidates.add(item.info);
      candidates.add(item.name);
    } else if (item is Map) {
      candidates.add((item['status'] ?? '').toString());
      candidates.add((item['info'] ?? '').toString());
      candidates.add(
        '${item['title'] ?? ''} ${item['name'] ?? ''} ${item['groupName'] ?? ''}',
      );
    }

    for (final candidate in candidates) {
      final matched = _matchCompletionKeyword(candidate);
      if (matched.isNotEmpty) return matched;
    }

    return '';
  }

  String _collectInfoSourceText(dynamic item, {bool includeCategory = true}) {
    final buffer = StringBuffer();

    if (item is SeriesGroup) {
      final groupInfo = item.info.trim();
      if (groupInfo.isNotEmpty) {
        buffer.write('$groupInfo ');
      } else {
        for (final st in item.stations.take(6)) {
          final stInfo = st.info.trim();
          if (stInfo.isNotEmpty) {
            buffer.write('$stInfo ');
          }
        }
      }
    } else if (item is Station) {
      final stInfo = item.info.trim();
      if (stInfo.isNotEmpty) {
        buffer.write('$stInfo ');
      }
    } else if (item is Map) {
      buffer.write(
        '${item['info'] ?? ''} ${item['audio'] ?? ''} ${item['lang'] ?? ''} ',
      );
    }

    if (includeCategory && !_isAdultCategory && buffer.isEmpty) {
      if (widget.subCategory != null && widget.subCategory!.isNotEmpty) {
        buffer.write('${widget.subCategory} ');
      }
    }

    return buffer.toString();
  }

  bool _isSubCategoryInfo(String info) {
    return info.contains('ซับไทย') ||
        info.contains('ซับ ไทย') ||
        info.contains('subthai') ||
        info.contains('sub thai') ||
        info.contains('ซาวแทร็กซ์') ||
        info.contains('soundtrack') ||
        RegExp(r'(^|[\s\(\[\-/|])ซับ($|[\s\)\]\-/|])').hasMatch(info) ||
        RegExp(r'(^|[\s\(\[\-/|])subs?($|[\s\)\]\-/|])').hasMatch(info);
  }

  bool _isDubCategoryInfo(String info) {
    if (_isSubCategoryInfo(info) ||
        info.contains('ซูม') ||
        info.contains('zoom')) {
      return false;
    }
    return info.contains('พากย์ไทย') ||
        info.contains('พากย์ ไทย') ||
        info.contains('เสียงไทย') ||
        info.contains('เสียงโรง') ||
        info.contains('ไทย ai') ||
        RegExp(r'เสียง\s*:\s*ไทย(?:\s|$)').hasMatch(info) ||
        RegExp(r'(^|[\s\(\[\-/|])พากย์($|[\s\)\]\-/|])').hasMatch(info) ||
        RegExp(r'(^|[\s\(\[\-/|])dub($|[\s\)\]\-/|])').hasMatch(info);
  }

  List<String> _detectInfoBadges(dynamic item, {bool includeCategory = true}) {
    final itemText =
        _collectInfoSourceText(item, includeCategory: includeCategory)
            .toLowerCase();
    final hasSubInItem = _isSubCategoryInfo(itemText);
    final hasDubInItem = _isDubCategoryInfo(itemText);

    final badges = <String>[];

    if (hasSubInItem && !hasDubInItem) {
      badges.add('ซับไทย');
    } else if (hasDubInItem && !hasSubInItem) {
      badges.add('พากย์ไทย');
    } else if (hasSubInItem && hasDubInItem) {
      badges.add('ซับไทย');
      badges.add('พากย์ไทย');
    }

    final completion = _detectCompletionStatus(item);
    if (completion.isNotEmpty) {
      badges.add(completion);
    }

    return badges;
  }

  Color _badgeColor(String badge) {
    if (badge == 'พากย์ไทย') return Colors.teal.shade600;
    if (badge == 'ซับไทย') return Colors.indigo.shade500;
    if (badge == 'จบแล้ว') return const Color(0xFF065F46);
    if (badge == 'ยังไม่จบ') return const Color(0xFFB45309);
    return Colors.deepPurple.shade500;
  }

  String _cleanTitleForSequel(String raw) {
    var s = raw.toLowerCase().trim();
    s = s.replaceAll(
      RegExp(
        r'[\s\-–:|/]*(ภาค|part|season|ซีซั่น|ตอน|vol\.?|volume|ep)\s*\.?\s*[0-9ivx]+.*$',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(RegExp(r'[\s\-–:|/]*[\(\[\{].*?[\)\]\}]'), ' ');
    s = s.replaceAll(RegExp(r'[\s\-–:|/]*\b(19|20|25)\d{2}\b.*$'), '');
    s = s.replaceAll(RegExp(r'[\s\-–:|/]+\d+$'), '');
    s = s.replaceAll(RegExp(r'[^\w\u0E00-\u0E7F]+'), '');
    return s.isEmpty ? raw.toLowerCase().trim() : s;
  }

  int _extractPartOrder(String title) {
    final match = RegExp(
      r'(?:ภาค|part|season|s|ซีซั่น|vol\.?|volume)\s*\.?\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(title);
    if (match != null) {
      return int.tryParse(match.group(1) ?? '') ?? 999;
    }
    final trailingNum = RegExp(r'(\d+)\s*$').firstMatch(title.trim());
    if (trailingNum != null) {
      final numVal = int.tryParse(trailingNum.group(1) ?? '') ?? 999;
      if (numVal < 1900 || numVal > 2100) return numVal;
    }
    return 1;
  }

  bool _isSameSequelGroup(String baseCurrent, String baseOther) {
    if (baseCurrent.isEmpty || baseOther.isEmpty) return false;
    if (baseOther == baseCurrent) return true;
    if (baseCurrent.length >= 5 && baseOther.startsWith(baseCurrent)) {
      return true;
    }
    if (baseOther.length >= 5 && baseCurrent.startsWith(baseOther)) {
      return true;
    }
    return false;
  }

  bool _isCurrentItem(dynamic item) {
    if (identical(item, widget.group)) return true;
    if (item is SeriesGroup) {
      return item.groupName.trim() == widget.group.groupName.trim() &&
          item.groupImage.trim() == widget.group.groupImage.trim() &&
          item.stations.length == widget.group.stations.length;
    }
    return false;
  }

  List<dynamic> _buildSequelList() {
    final pool = <dynamic>[
      if (widget.allItems != null) ...widget.allItems!,
      if (widget.categoryItems != null) ...widget.categoryItems!,
    ];
    final baseCurrent = _cleanTitleForSequel(widget.group.groupName);

    final result = <dynamic>[];
    for (final item in pool) {
      final t = _itemTitle(item).trim();
      if (t.isEmpty) continue;
      final baseOther = _cleanTitleForSequel(t);

      final isSame = _isCurrentItem(item) ||
          (item is SeriesGroup &&
              item.groupName.trim() == widget.group.groupName.trim()) ||
          _isSameSequelGroup(baseCurrent, baseOther);

      final alreadyAdded = result.any((e) {
        if (identical(e, item)) return true;
        if (e is SeriesGroup && item is SeriesGroup) {
          return e.groupName.trim() == item.groupName.trim() &&
              e.groupImage.trim() == item.groupImage.trim() &&
              e.stations.length == item.stations.length;
        }
        return _itemTitle(e).trim() == t;
      });

      if (isSame && !alreadyAdded) {
        result.add(item);
      }
    }

    if (result.isEmpty) {
      result.add(widget.group);
    }

    result.sort((a, b) => _extractPartOrder(_itemTitle(a))
        .compareTo(_extractPartOrder(_itemTitle(b))));
    return result;
  }

  List<dynamic> _getRecommendedItems(List<dynamic> sequels) {
    final list = widget.categoryItems ?? widget.allItems ?? const [];
    final seenTitles = <String>{};
    final result = <dynamic>[];

    for (final other in list) {
      final t = _itemTitle(other).trim();
      if (t.isEmpty) continue;
      if (_isCurrentItem(other)) continue;
      if (other is SeriesGroup &&
          other.groupName.trim() == widget.group.groupName.trim()) {
        continue;
      }
      if (sequels
          .any((s) => identical(s, other) || _itemTitle(s).trim() == t)) {
        continue;
      }
      if (seenTitles.contains(t)) continue;
      seenTitles.add(t);
      result.add(other);
    }

    result.shuffle(_random);
    return result;
  }

  Future<void> _openEpisodeAt(BuildContext context, int index) async {
    if (index < 0 || index >= widget.group.stations.length) return;
    final station = widget.group.stations[index];
    final epLabel = _formatEpisodeLabel(station.name, index);

    final rawUrl = station.url.trim();
    if (rawUrl.isEmpty) return;

    var finalUrl = rawUrl;
    final headers = <String, String>{
      if (station.referer.trim().isNotEmpty) 'Referer': station.referer.trim(),
      if (station.userAgent.trim().isNotEmpty)
        'User-Agent': station.userAgent.trim(),
    };

    if (StreamUrlHelper.shouldUseWebSniffer(rawUrl)) {
      final sniffed = await WebVideoSnifferScreen.sniff(context, rawUrl);
      if (sniffed == null || !context.mounted) return;
      finalUrl = sniffed.videoUrl;
      headers.addAll(sniffed.headers);
    }

    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          videoUrl: finalUrl,
          movieTitle: '${widget.group.groupName} - $epLabel',
          imageUrl: widget.group.groupImage.isNotEmpty
              ? widget.group.groupImage
              : station.image,
          headers: headers.isEmpty ? null : headers,
          episodes: widget.group.stations,
          currentEpisodeIndex: index,
          seriesGroupName: widget.group.groupName,
          sequelItems: _sequels,
          recommendedItems: _recommended,
          theme: widget.theme,
        ),
      ),
    );
  }

  void _openRecommendedItem(BuildContext context, dynamic recItem) {
    if (recItem is SeriesGroup && recItem.stations.length > 1) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => EpisodeScreen(
            group: recItem,
            theme: widget.theme,
            categoryKey: widget.categoryKey,
            subCategory: widget.subCategory,
            categoryItems: widget.categoryItems,
            allItems: widget.allItems,
            isFavorite: widget.isFavorite,
            onFavoriteToggle: widget.onFavoriteToggle,
          ),
        ),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => MovieDetailScreen(
            item: recItem,
            categoryKey: widget.categoryKey ?? '',
            categoryItems: widget.categoryItems ?? const [],
            allItems: widget.allItems,
            theme: widget.theme,
            isFavorite: widget.isFavorite,
            onFavoriteToggle: widget.onFavoriteToggle,
          ),
        ),
      );
    }
  }

  Widget _buildFadedBackdrop(
    String imageUrl, {
    Map<String, String>? headers,
  }) {
    if (imageUrl.isEmpty) return const SizedBox.shrink();
    final bg = widget.theme.backgroundColor;
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 440,
              child: Opacity(
                opacity: 0.45,
                child: Image.network(
                  imageUrl,
                  headers: headers,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      bg.withValues(alpha: 0.18),
                      bg.withValues(alpha: 0.55),
                      bg,
                    ],
                    stops: const [0.0, 0.36, 0.65],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingBackPill(BuildContext context, Color bg, Color fg) {
    return Material(
      color: bg.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(999),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => Navigator.pop(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.theme.subtitleColor.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back, color: fg, size: 18),
              const SizedBox(width: 5),
              Text(
                'กลับ',
                style: TextStyle(
                  color: fg,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    int episodeColumns = 5;
    if (screenWidth > 1200) {
      episodeColumns = 10;
    } else if (screenWidth > 900) {
      episodeColumns = 8;
    } else if (screenWidth > 600) {
      episodeColumns = 6;
    }

    final firstStation =
        widget.group.stations.isNotEmpty ? widget.group.stations.first : null;
    final mainHeaders = _headersFromStation(firstStation);
    final backdropImage = widget.group.groupImage.isNotEmpty
        ? widget.group.groupImage
        : (firstStation?.image ?? '');
    final firstEpLabel = firstStation != null
        ? _formatEpisodeLabel(firstStation.name, 0)
        : 'EP 1';
    final infoText = widget.group.info.trim().isNotEmpty
        ? widget.group.info.trim()
        : (firstStation?.info ?? '');
    final formattedImdb = _formatImdbBadge(widget.group.imdb);
    final infoBadges = _detectInfoBadges(widget.group, includeCategory: true);
    final isAdultRec = _isAdultCategory;
    final bool isFav =
        _localFavOverride ?? (widget.isFavorite?.call(widget.group) ?? false);

    return Scaffold(
      backgroundColor: widget.theme.backgroundColor,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          _buildFadedBackdrop(backdropImage, headers: mainHeaders),
          SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.of(context).padding.top + 56,
              16,
              28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 112,
                        height: 164,
                        child: widget.group.groupImage.isNotEmpty
                            ? Image.network(
                                widget.group.groupImage,
                                headers: mainHeaders,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _buildPlaceholder(),
                              )
                            : _buildPlaceholder(),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (formattedImdb.isNotEmpty)
                                _buildTag(formattedImdb, Colors.amber.shade700,
                                    Colors.black),
                              _buildTag(
                                  '${widget.group.stations.length} ตอน',
                                  widget.theme.cardColor,
                                  widget.theme.textColor),
                              ...infoBadges.map(
                                (badge) => _buildTag(
                                  badge,
                                  _badgeColor(badge),
                                  Colors.white,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.group.groupName,
                            style: TextStyle(
                              color: widget.theme.textColor,
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (infoText.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              infoText,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: widget.theme.subtitleColor,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (widget.group.stations.isNotEmpty)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _openEpisodeAt(context, 0),
                      icon: const Icon(Icons.play_arrow_rounded, size: 22),
                      label: Text(
                        'เล่น $firstEpLabel',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  'เลือกตอนรับชม (${widget.group.stations.length} ตอน)',
                  style: TextStyle(
                    color: widget.theme.textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: widget.group.stations.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: episodeColumns,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: episodeColumns >= 6 ? 1.8 : 1.75,
                  ),
                  itemBuilder: (context, index) {
                    final epLabel = _formatEpisodeLabel(
                        widget.group.stations[index].name, index);
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _openEpisodeAt(context, index),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: widget.theme.cardColor,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: widget.theme.subtitleColor
                                .withValues(alpha: 0.2),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            epLabel,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              color: widget.theme.textColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 22),
                Text(
                  'ภาคต่อ / ซีซั่นทั้งหมด (${_sequels.length} ภาค)',
                  style: TextStyle(
                    color: widget.theme.textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _sequels.map((seqItem) {
                    final isCurrent = _isCurrentItem(seqItem);
                    final seqTitle = _itemTitle(seqItem).trim();
                    final seqBadges =
                        _detectInfoBadges(seqItem, includeCategory: isCurrent);
                    final chipLabel = seqBadges.isEmpty
                        ? (seqTitle.isEmpty ? 'ไม่ระบุชื่อ' : seqTitle)
                        : '${seqTitle.isEmpty ? 'ไม่ระบุชื่อ' : seqTitle} (${seqBadges.join(' / ')})';

                    return ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: screenWidth - 32),
                      child: ChoiceChip(
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 0),
                        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                        label: Text(
                          chipLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, height: 1.2),
                        ),
                        selected: isCurrent,
                        selectedColor: Colors.amber,
                        backgroundColor: widget.theme.cardColor,
                        labelStyle: TextStyle(
                          color:
                              isCurrent ? Colors.black : widget.theme.textColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 11.5,
                        ),
                        onSelected: (_) {
                          if (isCurrent) return;
                          if (seqItem is SeriesGroup &&
                              seqItem.stations.length > 1) {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (_) => EpisodeScreen(
                                  group: seqItem,
                                  theme: widget.theme,
                                  categoryKey: widget.categoryKey,
                                  subCategory: widget.subCategory,
                                  categoryItems: widget.categoryItems,
                                  allItems: widget.allItems,
                                  isFavorite: widget.isFavorite,
                                  onFavoriteToggle: widget.onFavoriteToggle,
                                ),
                              ),
                            );
                          } else {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MovieDetailScreen(
                                  item: seqItem,
                                  categoryKey: widget.categoryKey ?? '',
                                  categoryItems:
                                      widget.categoryItems ?? const [],
                                  allItems: widget.allItems,
                                  theme: widget.theme,
                                  isFavorite: widget.isFavorite,
                                  onFavoriteToggle: widget.onFavoriteToggle,
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    );
                  }).toList(),
                ),
                if (_recommended.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    (widget.categoryKey ?? '').trim().isEmpty
                        ? 'เรื่องที่คุณน่าจะชอบ'
                        : 'เรื่องอื่นใน${widget.categoryKey}',
                    style: TextStyle(
                      color: widget.theme.textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount:
                        _recommended.length > 12 ? 12 : _recommended.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: isAdultRec ? 2 : 3,
                      childAspectRatio: isAdultRec ? 1.22 : 0.62,
                      crossAxisSpacing: isAdultRec ? 8 : 10,
                      mainAxisSpacing: 12,
                    ),
                    itemBuilder: (context, index) {
                      final recItem = _recommended[index];
                      final recTitle = _itemTitle(recItem);
                      final recImage =
                          _optimizeRecImageUrl(_itemImage(recItem));
                      final recHeaders = _headersOfItem(recItem);
                      final recImdb = _formatImdbBadge(_itemImdb(recItem));
                      final recBadges =
                          _detectInfoBadges(recItem, includeCategory: false);

                      if (kDebugMode) {
                        debugPrint(
                            'REC_IMG[$index][adult=$isAdultRec]: $recTitle => $recImage');
                      }

                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openRecommendedItem(context, recItem),
                        child: Container(
                          decoration: BoxDecoration(
                            color: widget.theme.cardColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(12),
                                  ),
                                  child: Container(
                                    color: widget.theme.accentColor
                                        .withValues(alpha: 0.15),
                                    alignment: Alignment.center,
                                    padding: EdgeInsets.zero,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        SmartPosterImage(
                                          imageUrl: recImage,
                                          isAdult: isAdultRec,
                                          fallback: _buildPlaceholder(),
                                          headers: recHeaders,
                                        ),
                                        if (recImdb.isNotEmpty)
                                          Positioned(
                                            top: 4,
                                            left: 6,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2.5),
                                              decoration: BoxDecoration(
                                                color: Colors.black
                                                    .withValues(alpha: 0.85),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                recImdb,
                                                style: const TextStyle(
                                                  color: Colors.amber,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (recBadges.isNotEmpty)
                                          Positioned(
                                            bottom: 4,
                                            left: 6,
                                            child: Wrap(
                                              spacing: 3,
                                              runSpacing: 3,
                                              children: recBadges
                                                  .take(2)
                                                  .map(
                                                    (b) => Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 5,
                                                          vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: _badgeColor(b)
                                                            .withValues(
                                                                alpha: 0.92),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(4),
                                                      ),
                                                      child: Text(
                                                        b,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 9,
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
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
                                child: Text(
                                  recTitle,
                                  maxLines: isAdultRec ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: widget.theme.textColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildFloatingBackPill(
                    context,
                    widget.theme.cardColor,
                    widget.theme.textColor,
                  ),
                  if (widget.onFavoriteToggle != null)
                    Material(
                      color: widget.theme.cardColor.withValues(alpha: 0.72),
                      shape: const CircleBorder(),
                      elevation: 2,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          final nextFav = !isFav;
                          setState(() => _localFavOverride = nextFav);
                          widget.onFavoriteToggle!(widget.group);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: widget.theme.subtitleColor
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                          child: Icon(
                            isFav ? Icons.favorite : Icons.favorite_border,
                            color: isFav
                                ? Colors.redAccent
                                : widget.theme.textColor,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTag(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      color: widget.theme.cardColor,
      child: Center(
        child: Icon(
          Icons.movie_creation_outlined,
          color: widget.theme.subtitleColor,
        ),
      ),
    );
  }
}

class SmartPosterImage extends StatefulWidget {
  final String imageUrl;
  final bool isAdult;
  final Widget fallback;
  final Map<String, String>? headers;

  const SmartPosterImage({
    super.key,
    required this.imageUrl,
    required this.isAdult,
    required this.fallback,
    this.headers,
  });

  @override
  State<SmartPosterImage> createState() => _SmartPosterImageState();
}

class _SmartPosterImageState extends State<SmartPosterImage> {
  bool? _isLandscapeImage;
  ImageStream? _imageStream;
  ImageStreamListener? _listener;
  String? _resolvedUrl;
  bool _triedIpFallback = false;

  @override
  void initState() {
    super.initState();
    _resolvedUrl = widget.imageUrl.trim();
    _resolveImageOrientation();
  }

  @override
  void didUpdateWidget(covariant SmartPosterImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl ||
        oldWidget.headers != widget.headers) {
      _removeListener();
      _isLandscapeImage = null;
      _triedIpFallback = false;
      _resolvedUrl = widget.imageUrl.trim();
      _resolveImageOrientation();
    }
  }

  Future<void> _tryDoHFallbackIfNeeded(String failedUrl) async {
    if (_triedIpFallback) return;
    _triedIpFallback = true;

    final uri = Uri.tryParse(failedUrl.trim());
    if (uri == null || uri.host.isEmpty) return;

    final ips = await DoHHelper.resolveIPv4(uri.host);
    if (ips.isEmpty || !mounted) return;

    if (uri.scheme.toLowerCase() == 'http') {
      final built = await DoHHelper.buildIpUri(failedUrl);
      if (built != null && mounted) {
        _removeListener();
        setState(() => _resolvedUrl = built.uri.toString());
        _attachStream(_resolvedUrl!, allowRetry: false);
      }
    }
  }

  void _attachStream(String url, {required bool allowRetry}) {
    final provider = NetworkImage(url, headers: widget.headers);
    final stream = provider.resolve(const ImageConfiguration());
    final listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        final w = info.image.width;
        final h = info.image.height;
        if (mounted && h > 0) {
          final landscape = w > h * 1.12;
          if (_isLandscapeImage != landscape) {
            setState(() => _isLandscapeImage = landscape);
          }
        }
      },
      onError: (_, __) {
        if (!mounted) return;
        setState(() => _isLandscapeImage = false);
        if (allowRetry) {
          _tryDoHFallbackIfNeeded(url);
        }
      },
    );

    _imageStream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _resolveImageOrientation() {
    final url = (_resolvedUrl ?? widget.imageUrl).trim();
    if (url.isEmpty) return;
    _attachStream(url, allowRetry: true);
  }

  void _removeListener() {
    if (_imageStream != null && _listener != null) {
      _imageStream!.removeListener(_listener!);
    }
    _imageStream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _removeListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = (_resolvedUrl ?? widget.imageUrl).trim();
    if (url.isEmpty) return widget.fallback;

    final bool useContain = widget.isAdult || (_isLandscapeImage ?? false);

    return Image.network(
      url,
      headers: widget.headers,
      key: ValueKey(url),
      fit: useContain ? BoxFit.contain : BoxFit.cover,
      alignment: useContain ? Alignment.center : Alignment.topCenter,
      errorBuilder: (_, __, ___) {
        if (!_triedIpFallback) {
          _tryDoHFallbackIfNeeded(url);
        }
        return widget.fallback;
      },
    );
  }
}
