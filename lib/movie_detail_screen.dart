// lib/movie_detail_screen.dart
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'doh_helper.dart';
import 'episode_screen.dart';
import 'models.dart';
import 'stream_url_helper.dart';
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

  bool _isPure18PlusCategoryKey(String key) {
    final k = key.trim().toLowerCase();
    if (k.contains('20+') || k.contains('จอตั้ง') || k.contains('vertical')) {
      return false;
    }
    return k.contains('18+') ||
        k.contains('ผู้ใหญ่') ||
        k.contains('adult') ||
        k.contains('xxx') ||
        RegExp(r'(^|[^a-z])av([^a-z]|$)').hasMatch(k);
  }

  bool _isAdultCategoryKey(String key) {
    final k = key.trim().toLowerCase();
    final isVertical = k.contains('จอตั้ง') || k.contains('vertical');
    final isAdult = k.contains('18+') ||
        k.contains('ผู้ใหญ่') ||
        k.contains('adult') ||
        k.contains('xxx') ||
        RegExp(r'(^|[^a-z])av([^a-z]|$)').hasMatch(k);
    return isAdult && !isVertical;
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

  String _optimizeRecImageUrl(String originalUrl) {
    final trimmed = originalUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains('lh3.googleusercontent.com') &&
        !trimmed.contains('=')) {
      return '$trimmed=w400';
    }
    return trimmed;
  }

  String _imdbOf(dynamic item) {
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

  String _infoOf(dynamic item) {
    if (item is Station) return item.info.trim();
    if (item is SeriesGroup) {
      final groupInfo = item.info.trim();
      if (groupInfo.isNotEmpty) return groupInfo;
      if (item.stations.isNotEmpty) {
        return item.stations
            .take(6)
            .map((s) => s.info.trim())
            .where((s) => s.isNotEmpty)
            .join(' ');
      }
      return '';
    }
    if (item is Map) {
      return '${item['info'] ?? ''} ${item['audio'] ?? ''} ${item['lang'] ?? ''}'
          .trim();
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
        text.contains('ไทย ai') ||
        RegExp(r'เสียง\s*:\s*ไทย(?:\s|$)').hasMatch(text) ||
        RegExp(r'(^|[\s\(\[\-/|])พากย์($|[\s\)\]\-/|])').hasMatch(text) ||
        RegExp(r'(^|[\s\(\[\-/|])dub($|[\s\)\]\-/|])').hasMatch(text);
  }

  List<String> _detectDetailBadges(dynamic item,
      {bool includeCategory = true}) {
    final infoText = _infoOf(item).toLowerCase().trim();
    if (infoText.isEmpty) return const [];

    final hasSub = _isSubText(infoText);
    final hasDub = _isDubText(infoText);
    final badges = <String>[];

    if (hasSub && !hasDub) {
      badges.add('ซับไทย');
    } else if (hasDub && !hasSub) {
      badges.add('พากย์ไทย');
    } else if (hasSub && hasDub) {
      badges.add('ซับไทย');
      badges.add('พากย์ไทย');
    }

    if (infoText.contains('ยังไม่จบ')) {
      badges.add('ยังไม่จบ');
    } else if (infoText.contains('จบแล้ว')) {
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

  Map<String, String>? _headersOf(dynamic item) {
    final station = _primaryStationOf(item);
    if (station == null) return null;
    final headers = <String, String>{
      if (station.referer.trim().isNotEmpty) 'Referer': station.referer.trim(),
      if (station.userAgent.trim().isNotEmpty)
        'User-Agent': station.userAgent.trim(),
    };
    return headers.isEmpty ? null : headers;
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
    var finalUrl = rawUrl;
    final headers = <String, String>{
      if (station.referer.trim().isNotEmpty) 'Referer': station.referer.trim(),
      if (station.userAgent.trim().isNotEmpty)
        'User-Agent': station.userAgent.trim(),
    };

    if (StreamUrlHelper.shouldUseWebSniffer(rawUrl)) {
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
      Navigator.pushReplacement(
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
      Navigator.pushReplacement(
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

  Widget _buildFadedBackdrop(
    String imageUrl, {
    double height = 440,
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
              height: height,
              child: Opacity(
                opacity: 0.48,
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
                      bg.withValues(alpha: 0.14),
                      bg.withValues(alpha: 0.48),
                      bg,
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

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final title = _titleOf(widget.item);
    final image = _imageOf(widget.item);
    final mainHeaders = _headersOf(widget.item);
    final formattedImdb = _formatImdbBadge(_imdbOf(widget.item));
    final info = _infoOf(widget.item);
    final detailBadges =
        _detectDetailBadges(widget.item, includeCategory: true);
    final isPure18Plus = _isPure18PlusCategoryKey(widget.categoryKey);
    final isAdultRec = _isAdultCategoryKey(widget.categoryKey);
    final hasResume = !_loadingHistory &&
        _savedPositionMillis != null &&
        _savedPositionMillis! > 1000;
    final fav = widget.isFavorite?.call(widget.item) ?? false;

    return Scaffold(
      backgroundColor: widget.theme.backgroundColor,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          _buildFadedBackdrop(
            image,
            height: isPure18Plus ? 260 : 440,
            headers: mainHeaders,
          ),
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
                if (isPure18Plus) ...[
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 330),
                        child: AspectRatio(
                          aspectRatio: 3 / 2,
                          child: image.isNotEmpty
                              ? Image.network(
                                  image,
                                  headers: mainHeaders,
                                  fit: BoxFit.cover,
                                  alignment: Alignment.topCenter,
                                  errorBuilder: (_, __, ___) =>
                                      _buildPosterFallback(),
                                )
                              : _buildPosterFallback(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (formattedImdb.isNotEmpty)
                        _buildBadge(formattedImdb, Colors.amber.shade700),
                      _buildBadge(widget.categoryKey, widget.theme.cardColor),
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
                      color: widget.theme.textColor,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (info.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      info,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.theme.subtitleColor,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ] else ...[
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
                                  headers: mainHeaders,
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
                                if (formattedImdb.isNotEmpty)
                                  _buildBadge(
                                      formattedImdb, Colors.amber.shade700),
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
                                shadows:
                                    _outlinedTextShadows(strokeWidth: 1.15),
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
                                  shadows:
                                      _outlinedTextShadows(strokeWidth: 0.9),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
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
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: isAdultRec ? 2 : 3,
                      childAspectRatio: isAdultRec ? 1.22 : 0.56,
                      crossAxisSpacing: isAdultRec ? 8 : 10,
                      mainAxisSpacing: 12,
                    ),
                    itemBuilder: (context, index) {
                      final recItem = _recommended[index];
                      final recTitle = _titleOf(recItem);
                      final recImage = _optimizeRecImageUrl(_imageOf(recItem));
                      final recHeaders = _headersOf(recItem);
                      final recImdb = _formatImdbBadge(_imdbOf(recItem));
                      final recBadges =
                          _detectDetailBadges(recItem, includeCategory: false);

                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openTargetItem(recItem),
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
                                          fallback: _buildPosterFallback(),
                                          headers: recHeaders,
                                        ),
                                        if (recImdb.isNotEmpty)
                                          Positioned(
                                            top: 4,
                                            left: 4,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 5,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.black
                                                    .withValues(alpha: 0.8),
                                                borderRadius:
                                                    BorderRadius.circular(4),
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
                                            left: 4,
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
                                                        color:
                                                            _detailBadgeColor(b)
                                                                .withValues(
                                                                    alpha:
                                                                        0.92),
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
                          widget.onFavoriteToggle!(widget.item);
                          setState(() {});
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
                            fav ? Icons.favorite : Icons.favorite_border,
                            color:
                                fav ? Colors.redAccent : widget.theme.textColor,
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
