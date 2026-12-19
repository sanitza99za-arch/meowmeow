// lib/movie_detail_screen.dart
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'episode_screen.dart';
import 'models.dart';
import 'video_player_screen.dart';
import 'watch_history_manager.dart';
import 'web_video_sniffer.dart';

class MovieDetailScreen extends StatefulWidget {
  final dynamic item;
  final String categoryKey;
  final List<dynamic> categoryItems;
  final List<dynamic>? allItems;
  final AppThemeOption theme;
  final bool Function(dynamic)? isFavorite;
  final Function(dynamic)? onFavoriteToggle;

  const MovieDetailScreen({
    super.key,
    required this.item,
    required this.categoryKey,
    required this.categoryItems,
    this.allItems,
    required this.theme,
    this.isFavorite,
    this.onFavoriteToggle,
  });

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  final Random _random = Random();
  int? _savedPositionMillis;
  bool _loadingHistory = true;
  late List<dynamic> _sequels;
  late List<dynamic> _recommended;

  @override
  void initState() {
    super.initState();
    _sequels = _getSequels(widget.item);
    _recommended = _getOtherCategoryItems(widget.item, _sequels);
    _loadSavedPosition();
  }

  bool _isAdultCategoryKey(String key) {
    final k = key.trim().toLowerCase();
    return k == '18+' || k.contains('18+');
  }

  String _titleOf(dynamic item) {
    if (item is SeriesGroup) return item.groupName;
    if (item is Station) return item.name;
    if (item is Map) return (item['title'] ?? item['name'] ?? '').toString();
    return '';
  }

  String _imageOf(dynamic item) {
    if (item is SeriesGroup) return item.groupImage;
    if (item is Station) return item.image;
    if (item is Map) {
      return (item['image'] ?? item['imageUrl'] ?? '').toString();
    }
    return '';
  }

  String _imdbOf(dynamic item) {
    if (item is SeriesGroup) return item.imdb;
    if (item is Station) return item.imdb;
    if (item is Map) return (item['imdb'] ?? '').toString();
    return '';
  }

  String _infoOf(dynamic item) {
    if (item is Station) return item.info;
    if (item is SeriesGroup && item.stations.isNotEmpty) {
      final infos =
          item.stations.take(5).map((s) => '${s.name} ${s.info}').join(' ');
      return infos;
    }
    if (item is Map) {
      return '${item['info'] ?? ''} ${item['audio'] ?? ''} ${item['lang'] ?? ''} ${item['status'] ?? ''}';
    }
    return '';
  }

  bool _isSubText(String text) {
    return text.contains('ซับไทย') ||
        text.contains('ซับ ไทย') ||
        text.contains('subthai') ||
        text.contains('sub thai') ||
        text.contains('ซาวแทร็กซ์') ||
        text.contains('soundtrack') ||
        RegExp(r'(^|[\s\(\[\-/|])ซับ($|[\s\)\]\-/|])').hasMatch(text) ||
        RegExp(r'(^|[\s\(\[\-/|])subs?($|[\s\)\]\-/|])').hasMatch(text);
  }

  bool _isDubText(String text) {
    if (_isSubText(text) || text.contains('ซูม') || text.contains('zoom')) {
      return false;
    }
    return text.contains('พากย์ไทย') ||
        text.contains('พากย์ ไทย') ||
        text.contains('เสียงไทย') ||
        text.contains('เสียงโรง') ||
        RegExp(r'(^|[\s\(\[\-/|])พากย์($|[\s\)\]\-/|])').hasMatch(text) ||
        RegExp(r'(^|[\s\(\[\-/|])dub($|[\s\)\]\-/|])').hasMatch(text);
  }

  List<String> _detectDetailBadges(dynamic item,
      {bool includeCategory = true}) {
    final itemText = '${_titleOf(item)} ${_infoOf(item)}'.toLowerCase().trim();
    final hasSub = _isSubText(itemText);
    final hasDub = _isDubText(itemText);
    final badges = <String>[];

    if (hasSub && !hasDub) {
      badges.add('ซับไทย');
    } else if (hasDub && !hasSub) {
      badges.add('พากย์ไทย');
    } else if (hasSub && hasDub) {
      badges.add('ซับไทย');
      badges.add('พากย์ไทย');
    } else if (includeCategory && !_isAdultCategoryKey(widget.categoryKey)) {
      final catLower = widget.categoryKey.toLowerCase();
      if (_isSubText(catLower)) {
        badges.add('ซับไทย');
      } else if (_isDubText(catLower)) {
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

  Color _detailBadgeColor(String badge) {
    if (badge == 'พากย์ไทย') return Colors.teal.shade600;
    if (badge == 'ซับไทย') return Colors.indigo.shade500;
    if (badge == 'จบแล้ว') return Colors.blueGrey.shade600;
    if (badge == 'ยังไม่จบ') return Colors.orange.shade700;
    return Colors.deepPurple.shade500;
  }

  Station? _primaryStationOf(dynamic item) {
    if (item is Station) return item;
    if (item is SeriesGroup && item.stations.isNotEmpty) {
      return item.stations.first;
    }
    return null;
  }

  String _normalizeBaseTitle(String title) {
    var cleaned = title.toLowerCase().trim();
    cleaned = cleaned.replaceAll(
      RegExp(
        r'(ภาค|part|season|s|ซีซั่น|ตอน|vol\.?|volume)\s*\.?\s*\d+',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceAll(RegExp(r'[\(\[\{].*?[\)\]\}]'), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'\b(19|20|25)\d{2}\b'), '');
    cleaned = cleaned.replaceAll(RegExp(r'[^\w\u0E00-\u0E7F]+'), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'\b\d+\b'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    return cleaned.isEmpty ? title.toLowerCase().trim() : cleaned;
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

  bool _isCurrentItem(dynamic other) {
    if (identical(other, widget.item)) return true;
    if (other is SeriesGroup && widget.item is SeriesGroup) {
      return other.groupName.trim() == widget.item.groupName.trim() &&
          other.groupImage.trim() == widget.item.groupImage.trim() &&
          other.stations.length == widget.item.stations.length;
    }
    return _titleOf(other).trim().isNotEmpty &&
        _titleOf(other).trim() == _titleOf(widget.item).trim();
  }

  List<dynamic> _getSequels(dynamic currentItem) {
    final pool = <dynamic>[
      if (widget.allItems != null) ...widget.allItems!,
      ...widget.categoryItems,
    ];
    final currentTitle = _titleOf(currentItem).trim();
    final base = _normalizeBaseTitle(currentTitle);
    if (base.isEmpty) return [currentItem];

    final matches = <dynamic>[];
    for (final other in pool) {
      final otherTitle = _titleOf(other).trim();
      if (otherTitle.isEmpty) continue;
      final otherBase = _normalizeBaseTitle(otherTitle);
      final isSame = identical(other, currentItem) ||
          otherBase == base ||
          (base.length >= 5 && otherBase.startsWith(base)) ||
          (otherBase.length >= 5 && base.startsWith(otherBase));

      final alreadyAdded = matches.any((e) {
        if (identical(e, other)) return true;
        if (e is SeriesGroup && other is SeriesGroup) {
          return e.groupName.trim() == other.groupName.trim() &&
              e.groupImage.trim() == other.groupImage.trim() &&
              e.stations.length == other.stations.length;
        }
        return _titleOf(e).trim() == otherTitle;
      });

      if (isSame && !alreadyAdded) {
        matches.add(other);
      }
    }

    if (matches.isEmpty) {
      return [currentItem];
    }

    matches.sort((a, b) => _extractPartOrder(_titleOf(a))
        .compareTo(_extractPartOrder(_titleOf(b))));
    return matches;
  }

  List<dynamic> _getOtherCategoryItems(
      dynamic currentItem, List<dynamic> sequels) {
    final seenTitles = <String>{};
    final result = <dynamic>[];

    for (final other in widget.categoryItems) {
      final t = _titleOf(other).trim();
      if (t.isEmpty) continue;
      if (_isCurrentItem(other)) continue;
      if (sequels.any((s) => identical(s, other) || _titleOf(s).trim() == t)) {
        continue;
      }
      if (seenTitles.contains(t)) continue;
      seenTitles.add(t);
      result.add(other);
    }

    result.shuffle(_random);
    return result;
  }

  Future<void> _loadSavedPosition() async {
    final station = _primaryStationOf(widget.item);
    final user = FirebaseAuth.instance.currentUser;
    if (station == null || station.url.isEmpty || user == null) {
      if (mounted) setState(() => _loadingHistory = false);
      return;
    }

    try {
      final docId = station.url.hashCode.abs().toString();
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('watch_history')
          .doc(docId)
          .get();

      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        final rawPos = data['positionMillis'] ??
            data['position'] ??
            data['time'] ??
            data['currentTime'];
        final pos = rawPos is num
            ? rawPos.toInt()
            : int.tryParse(rawPos?.toString() ?? '') ?? 0;
        if (pos > 1000 && mounted) {
          _savedPositionMillis = pos;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _loadingHistory = false);
    }
  }

  String _formatDuration(int millis) {
    final totalSeconds = (millis / 1000).floor();
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _openPlayerForItem(
    dynamic targetItem, {
    int? startPositionMillis,
  }) async {
    final station = _primaryStationOf(targetItem);
    if (station == null || station.url.isEmpty) return;

    final title = _titleOf(targetItem);
    final image = _imageOf(targetItem);

    final rawUrl = station.url.trim();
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
      if (sniffed == null || !mounted) return;
      finalUrl = sniffed.videoUrl;
      headers.addAll(sniffed.headers);
    }

    WatchHistoryManager.addHistory(targetItem);

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          videoUrl: finalUrl,
          movieTitle: title,
          imageUrl: image,
          initialPositionMillis: startPositionMillis,
          headers: headers.isEmpty ? null : headers,
          theme: widget.theme,
        ),
      ),
    );

    if (mounted) {
      await _loadSavedPosition();
    }
  }

  void _openTargetItem(dynamic targetItem) {
    if (targetItem is SeriesGroup && targetItem.stations.length > 1) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EpisodeScreen(
            group: targetItem,
            theme: widget.theme,
            categoryKey: widget.categoryKey,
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
            item: targetItem,
            categoryKey: widget.categoryKey,
            categoryItems: widget.categoryItems,
            allItems: widget.allItems,
            theme: widget.theme,
            isFavorite: widget.isFavorite,
            onFavoriteToggle: widget.onFavoriteToggle,
          ),
        ),
      );
    }
  }

  List<Shadow> _outlinedTextShadows({double strokeWidth = 1.15}) {
    final strokeColor = Colors.white.withValues(alpha: 0.95);
    return [
      Shadow(offset: Offset(-strokeWidth, -strokeWidth), color: strokeColor),
      Shadow(offset: Offset(strokeWidth, -strokeWidth), color: strokeColor),
      Shadow(offset: Offset(-strokeWidth, strokeWidth), color: strokeColor),
      Shadow(offset: Offset(strokeWidth, strokeWidth), color: strokeColor),
      Shadow(
        offset: const Offset(0, 0),
        blurRadius: 3.5,
        color: Colors.white.withValues(alpha: 0.75),
      ),
    ];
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
              height: 440,
              child: ShaderMask(
                shaderCallback: (rect) {
                  return const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white,
                      Colors.white,
                      Colors.white54,
                      Colors.transparent,
                    ],
                    stops: [0.0, 0.45, 0.78, 1.0],
                  ).createShader(rect);
                },
                blendMode: BlendMode.dstIn,
                child: Opacity(
                  opacity: 0.62,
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
                      widget.theme.backgroundColor.withValues(alpha: 0.04),
                      widget.theme.backgroundColor.withValues(alpha: 0.42),
                      widget.theme.backgroundColor,
                    ],
                    stops: const [0.0, 0.42, 0.72],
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
    final title = _titleOf(widget.item);
    final image = _imageOf(widget.item);
    final imdb = _imdbOf(widget.item);
    final info = _infoOf(widget.item);
    final detailBadges =
        _detectDetailBadges(widget.item, includeCategory: true);
    final hasResume = !_loadingHistory &&
        _savedPositionMillis != null &&
        _savedPositionMillis! > 1000;
    final fav = widget.isFavorite?.call(widget.item) ?? false;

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
        actions: [
          if (widget.onFavoriteToggle != null)
            IconButton(
              icon: Icon(
                fav ? Icons.favorite : Icons.favorite_border,
                color: fav ? Colors.redAccent : widget.theme.textColor,
              ),
              onPressed: () {
                widget.onFavoriteToggle!(widget.item);
                setState(() {});
              },
            ),
        ],
      ),
      body: Stack(
        children: [
          _buildFadedBackdrop(image),
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 140,
                        height: 210,
                        child: image.isNotEmpty
                            ? Image.network(
                                image,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _buildPosterFallback(),
                              )
                            : _buildPosterFallback(),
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
                              if (imdb.isNotEmpty)
                                _buildBadge('★ $imdb', Colors.amber.shade700),
                              _buildBadge(
                                  widget.categoryKey, widget.theme.cardColor),
                              ...detailBadges.map(
                                (b) => _buildBadge(b, _detailBadgeColor(b),
                                    textColor: Colors.white),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            title,
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              shadows: _outlinedTextShadows(strokeWidth: 1.15),
                            ),
                          ),
                          if (info.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              info,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                shadows: _outlinedTextShadows(strokeWidth: 0.9),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _openPlayerForItem(
                          widget.item,
                          startPositionMillis:
                              hasResume ? _savedPositionMillis : 0,
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 22),
                        label: Text(
                          hasResume
                              ? 'ดูต่อ (${_formatDuration(_savedPositionMillis!)})'
                              : 'รับชมเต็มเรื่อง',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (hasResume) ...[
                      const SizedBox(width: 10),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: widget.theme.textColor,
                          side: BorderSide(
                            color: widget.theme.subtitleColor
                                .withValues(alpha: 0.4),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _openPlayerForItem(widget.item,
                            startPositionMillis: 0),
                        child: const Text(
                          'เริ่มใหม่',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ],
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
                    final seqTitle = _titleOf(seqItem).trim();
                    final seqBadges = _detectDetailBadges(seqItem,
                        includeCategory: isCurrent);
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
                                  categoryKey: widget.categoryKey,
                                  categoryItems: widget.categoryItems,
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
                    'เรื่องอื่นใน${widget.categoryKey}',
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
                      final recTitle = _titleOf(recItem);
                      final recImage = _imageOf(recItem);
                      final recImdb = _imdbOf(recItem);
                      final recBadges =
                          _detectDetailBadges(recItem, includeCategory: false);

                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _openTargetItem(recItem),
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
                                                  _buildPosterFallback(),
                                            )
                                          : _buildPosterFallback(),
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
                                                  color: _detailBadgeColor(b)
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

  Widget _buildBadge(String label, Color bgColor, {Color? textColor}) {
    final resolvedTextColor = textColor ??
        (bgColor == Colors.amber.shade700
            ? Colors.black
            : widget.theme.textColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: resolvedTextColor,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildPosterFallback() {
    return Container(
      color: widget.theme.cardColor,
      alignment: Alignment.center,
      child: Icon(
        Icons.movie_outlined,
        color: widget.theme.subtitleColor,
        size: 32,
      ),
    );
  }
}
