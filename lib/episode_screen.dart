// lib/episode_screen.dart
import 'dart:math';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'models.dart';
import 'movie_detail_screen.dart';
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

  @override
  void initState() {
    super.initState();
    _sequels = _buildSequelList();
    _recommended = _getRecommendedItems(_sequels);
  }

  bool get _isAdultCategory {
    final key = (widget.categoryKey ?? '').trim().toLowerCase();
    return key == '18+' || key.contains('18+');
  }

  String _getShortEpisodeNumber(String name, int index) {
    final explicitEpRegex =
        RegExp(r'(?:ep|ตอนที่?|e)\s*0*([0-9]+)', caseSensitive: false);
    final explicitMatch = explicitEpRegex.firstMatch(name);
    if (explicitMatch != null && explicitMatch.group(1) != null) {
      return int.tryParse(explicitMatch.group(1)!)?.toString() ??
          explicitMatch.group(1)!;
    }

    final regex = RegExp(r'\d+');
    final matches = regex.allMatches(name).toList();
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
        return int.tryParse(target)?.toString() ?? target;
      }
    }
    return '${index + 1}';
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

  String _itemImdb(dynamic item) {
    if (item is SeriesGroup) return item.imdb;
    if (item is Station) return item.imdb;
    if (item is Map) return (item['imdb'] ?? '').toString();
    return '';
  }

  String _collectInfoSourceText(dynamic item, {bool includeCategory = true}) {
    final buffer = StringBuffer();
    if (includeCategory && !_isAdultCategory) {
      if (widget.subCategory != null && widget.subCategory!.isNotEmpty) {
        buffer.write('${widget.subCategory} ');
      }
      if (widget.categoryKey != null && widget.categoryKey!.isNotEmpty) {
        buffer.write('${widget.categoryKey} ');
      }
    }
    if (item is SeriesGroup) {
      buffer.write('${item.groupName} ');
      for (final st in item.stations.take(5)) {
        buffer.write('${st.name} ${st.info} ');
      }
    } else if (item is Station) {
      buffer.write('${item.name} ${item.info} ');
    } else if (item is Map) {
      buffer.write(
        '${item['title'] ?? ''} ${item['name'] ?? ''} ${item['groupName'] ?? ''} ${item['info'] ?? ''} ${item['audio'] ?? ''} ${item['lang'] ?? ''} ${item['status'] ?? ''} ${item['category'] ?? ''} ${item['subCategory'] ?? ''} ',
      );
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
        RegExp(r'(^|[\s\(\[\-/|])พากย์($|[\s\)\]\-/|])').hasMatch(info) ||
        RegExp(r'(^|[\s\(\[\-/|])dub($|[\s\)\]\-/|])').hasMatch(info);
  }

  List<String> _detectInfoBadges(dynamic item, {bool includeCategory = true}) {
    final itemText =
        _collectInfoSourceText(item, includeCategory: false).toLowerCase();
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
    } else if (includeCategory && !_isAdultCategory) {
      final activeSub = (widget.subCategory ?? '').trim();
      if (activeSub == 'ซับไทย') {
        badges.add('ซับไทย');
      } else if (activeSub == 'พากย์ไทย') {
        badges.add('พากย์ไทย');
      }
    }

    if (itemText.contains('ยังไม่จบ')) {
      badges.add('ยังไม่จบ');
    } else if (itemText.contains('จบแล้ว')) {
      badges.add('จบแล้ว');
    }

    return badges;
  }

  Color _badgeColor(String badge) {
    if (badge == 'พากย์ไทย') return Colors.teal.shade600;
    if (badge == 'ซับไทย') return Colors.indigo.shade500;
    if (badge == 'จบแล้ว') return Colors.blueGrey.shade600;
    if (badge == 'ยังไม่จบ') return Colors.orange.shade700;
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
    final epNum = _getShortEpisodeNumber(station.name, index);

    final rawUrl = station.url.trim();
    if (rawUrl.isEmpty) return;

    final lower = rawUrl.toLowerCase();
    final isDirectStream = lower.contains('.m3u8') || lower.contains('.mp4');

    String finalUrl = rawUrl;
    final headers = <String, String>{
      if (station.referer.trim().isNotEmpty) 'Referer': station.referer.trim(),
      if (station.userAgent.trim().isNotEmpty)
        'User-Agent': station.userAgent.trim(),
    };

    if (!isDirectStream) {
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
          movieTitle: '${widget.group.groupName} - ตอนที่ $epNum',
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
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EpisodeScreen(
            group: recItem,
            theme: widget.theme,
            categoryKey: widget.categoryKey,
            subCategory: null,
            categoryItems: widget.categoryItems,
            allItems: widget.allItems,
            isFavorite: widget.isFavorite,
            onFavoriteToggle: widget.onFavoriteToggle,
          ),
        ),
      );
    } else {
      Navigator.push(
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

  Widget _buildFadedBackdrop(String imageUrl) {
    if (imageUrl.isEmpty) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 400,
              child: ShaderMask(
                shaderCallback: (rect) {
                  return const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white,
                      Colors.white70,
                      Colors.transparent,
                    ],
                    stops: [0.0, 0.65, 1.0],
                  ).createShader(rect);
                },
                blendMode: BlendMode.dstIn,
                child: Opacity(
                  opacity: 0.42,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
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
                      widget.theme.backgroundColor.withValues(alpha: 0.12),
                      widget.theme.backgroundColor.withValues(alpha: 0.65),
                      widget.theme.backgroundColor,
                    ],
                    stops: const [0.0, 0.38, 0.68],
                  ),
                ),
              ),
            ),
          ],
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

    final backdropImage = widget.group.groupImage.isNotEmpty
        ? widget.group.groupImage
        : (widget.group.stations.isNotEmpty
            ? widget.group.stations.first.image
            : '');
    final firstEpNumber = widget.group.stations.isNotEmpty
        ? _getShortEpisodeNumber(widget.group.stations.first.name, 0)
        : '1';
    final infoText = widget.group.stations.isNotEmpty
        ? widget.group.stations.first.info
        : '';
    final infoBadges = _detectInfoBadges(widget.group, includeCategory: true);

    return Scaffold(
      backgroundColor: widget.theme.backgroundColor,
      appBar: AppBar(
        backgroundColor: widget.theme.backgroundColor.withValues(alpha: 0.92),
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: widget.theme.textColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'กลับ',
          style: TextStyle(color: widget.theme.textColor, fontSize: 16),
        ),
      ),
      body: Stack(
        children: [
          _buildFadedBackdrop(backdropImage),
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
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
                              if (widget.group.imdb.isNotEmpty)
                                _buildTag('★ ${widget.group.imdb}',
                                    Colors.amber.shade700, Colors.black),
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
                        'เล่นตอนที่ $firstEpNumber',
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
                    childAspectRatio: 1.55,
                  ),
                  itemBuilder: (context, index) {
                    final epLabel = _getShortEpisodeNumber(
                        widget.group.stations[index].name, index);
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _openEpisodeAt(context, index),
                      child: Container(
                        decoration: BoxDecoration(
                          color: widget.theme.cardColor,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: widget.theme.subtitleColor
                                .withValues(alpha: 0.2),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          epLabel,
                          style: TextStyle(
                            color: widget.theme.textColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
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
                                  subCategory: null,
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
                    'เรื่องที่คุณน่าจะชอบ',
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
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      childAspectRatio: 0.56,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 12,
                    ),
                    itemBuilder: (context, index) {
                      final recItem = _recommended[index];
                      final recTitle = _itemTitle(recItem);
                      final recImage = _itemImage(recItem);
                      final recImdb = _itemImdb(recItem);
                      final recBadges =
                          _detectInfoBadges(recItem, includeCategory: false);

                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _openRecommendedItem(context, recItem),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox.expand(
                                      child: recImage.isNotEmpty
                                          ? Image.network(
                                              recImage,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  _buildPlaceholder(),
                                            )
                                          : _buildPlaceholder(),
                                    ),
                                  ),
                                  if (recImdb.isNotEmpty)
                                    Positioned(
                                      top: 5,
                                      left: 5,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.75),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          '★ $recImdb',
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
                                      bottom: 5,
                                      left: 5,
                                      child: Wrap(
                                        spacing: 3,
                                        runSpacing: 3,
                                        children: recBadges
                                            .take(2)
                                            .map(
                                              (b) => Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: _badgeColor(b)
                                                      .withValues(alpha: 0.92),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  b,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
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
                            const SizedBox(height: 5),
                            Text(
                              recTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: widget.theme.textColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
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
