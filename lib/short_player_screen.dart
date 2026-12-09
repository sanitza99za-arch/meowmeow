// lib/short_player_screen.dart
import 'dart:math';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'models.dart';
import 'video_player_screen.dart';
import 'watch_history_manager.dart';

class ShortPlayerScreen extends StatefulWidget {
  final List<dynamic> pool;
  final AppThemeOption theme;

  const ShortPlayerScreen({
    super.key,
    required this.pool,
    required this.theme,
  });

  @override
  State<ShortPlayerScreen> createState() => _ShortPlayerScreenState();
}

class _ShortPlayerScreenState extends State<ShortPlayerScreen> {
  final PageController _pageController = PageController();
  final Random _random = Random();
  final List<_ShortEntry> _feed = [];
  bool _overlayVisible = true;

  @override
  void initState() {
    super.initState();
    _appendRandomItem();
    _appendRandomItem();
    if (_feed.isNotEmpty) {
      WatchHistoryManager.addHistory(_feed.first.rawItem);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Station? _resolveStation(dynamic item) {
    if (item is Station) {
      return item.url.trim().isNotEmpty ? item : null;
    }
    if (item is SeriesGroup && item.stations.isNotEmpty) {
      final valid =
          item.stations.where((s) => s.url.trim().isNotEmpty).toList();
      if (valid.isEmpty) return null;
      return valid[_random.nextInt(valid.length)];
    }
    return null;
  }

  String _resolveTitle(dynamic item, Station station) {
    if (item is SeriesGroup) {
      final ep = station.name.trim();
      return ep.isNotEmpty ? '${item.groupName} - $ep' : item.groupName;
    }
    return station.name.trim().isNotEmpty ? station.name : 'Short';
  }

  String _resolveImage(dynamic item, Station station) {
    if (item is SeriesGroup && item.groupImage.trim().isNotEmpty) {
      return item.groupImage;
    }
    return station.image;
  }

  void _appendRandomItem() {
    if (widget.pool.isEmpty) return;

    dynamic picked = widget.pool[_random.nextInt(widget.pool.length)];
    if (widget.pool.length > 1 && _feed.isNotEmpty) {
      for (int i = 0; i < 4; i++) {
        final candidate = widget.pool[_random.nextInt(widget.pool.length)];
        if (candidate != _feed.last.rawItem) {
          picked = candidate;
          break;
        }
      }
    }

    final station = _resolveStation(picked);
    if (station == null) return;

    _feed.add(
      _ShortEntry(
        rawItem: picked,
        station: station,
        title: _resolveTitle(picked, station),
        image: _resolveImage(picked, station),
      ),
    );
  }

  void _onPageChanged(int index) {
    if (index >= _feed.length - 1) {
      setState(() {
        _appendRandomItem();
        _overlayVisible = true;
      });
    } else {
      setState(() {
        _overlayVisible = true;
      });
    }

    if (index < _feed.length) {
      WatchHistoryManager.addHistory(_feed[index].rawItem);
    }
  }

  void _goNext() {
    final currentPage =
        _pageController.hasClients ? (_pageController.page?.round() ?? 0) : 0;
    final nextIndex = currentPage + 1;
    if (nextIndex >= _feed.length) {
      setState(() {
        _appendRandomItem();
      });
    }
    if (nextIndex < _feed.length) {
      _pageController.animateToPage(
        nextIndex,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _buildPosterOverlay(_ShortEntry entry) {
    if (entry.image.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: 14,
      bottom: 86,
      right: 90,
      child: AnimatedOpacity(
        opacity: _overlayVisible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 220),
        child: IgnorePointer(
          ignoring: !_overlayVisible,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                width: 52,
                height: 78,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white24, width: 1),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Image.network(
                    entry.image,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: Colors.white10,
                      child: const Icon(
                        Icons.movie_outlined,
                        color: Colors.white54,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
    if (_feed.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          title: const Text('Short'),
        ),
        body: const Center(
          child: Text(
            'ไม่พบรายการจอตั้งที่เล่นได้',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        onPageChanged: _onPageChanged,
        itemCount: _feed.length,
        itemBuilder: (context, index) {
          final entry = _feed[index];
          return Stack(
            fit: StackFit.expand,
            children: [
              VideoPlayerScreen(
                key: ValueKey('${entry.station.url}_$index'),
                videoUrl: entry.station.url,
                movieTitle: entry.title,
                imageUrl: entry.image,
                isShortMode: true,
                onNextPressed: _goNext,
                onControlsVisibilityChanged: (visible) {
                  if (mounted && _overlayVisible != visible) {
                    setState(() {
                      _overlayVisible = visible;
                    });
                  }
                },
                headers: {
                  if (entry.station.referer.isNotEmpty)
                    'Referer': entry.station.referer,
                  if (entry.station.userAgent.isNotEmpty)
                    'User-Agent': entry.station.userAgent,
                },
                theme: widget.theme,
              ),
              _buildPosterOverlay(entry),
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                left: 12,
                right: 12,
                child: AnimatedOpacity(
                  opacity: _overlayVisible ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  child: IgnorePointer(
                    ignoring: !_overlayVisible,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black54,
                          ),
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(context),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'Short จอตั้ง',
                            style:
                                TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ShortEntry {
  final dynamic rawItem;
  final Station station;
  final String title;
  final String image;

  const _ShortEntry({
    required this.rawItem,
    required this.station,
    required this.title,
    required this.image,
  });
}
