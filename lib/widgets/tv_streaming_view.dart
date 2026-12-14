// lib/widgets/tv_streaming_view.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../app_theme.dart';
import '../models.dart';

class _TvChannelEntry {
  final int index;
  final String name;
  final String image;
  final String info;
  final String url;
  final String referer;
  final String userAgent;
  final String tag;

  const _TvChannelEntry({
    required this.index,
    required this.name,
    required this.image,
    required this.info,
    required this.url,
    required this.referer,
    required this.userAgent,
    required this.tag,
  });

  String get indexLabel => (index + 1).toString().padLeft(2, '0');

  String get resolutionBadge {
    final text = '$name $info'.toLowerCase();
    if (text.contains('4k') || text.contains('2160')) return '4K';
    if (text.contains('1080')) return '1080p';
    if (text.contains('720')) return '720p';
    if (text.contains('576')) return '576p';
    if (text.contains('480')) return '480p';
    return 'HD';
  }

  Map<String, String> get headers {
    final map = <String, String>{};
    if (referer.trim().isNotEmpty) {
      map['Referer'] = referer.trim();
    }
    if (userAgent.trim().isNotEmpty) {
      map['User-Agent'] = userAgent.trim();
    }
    return map;
  }
}

class TvStreamingView extends StatefulWidget {
  final List<dynamic> items;
  final AppThemeOption theme;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onBackToHome;
  final ValueChanged<bool>? onFullscreenChanged;

  const TvStreamingView({
    super.key,
    required this.items,
    required this.theme,
    this.onRefresh,
    this.onBackToHome,
    this.onFullscreenChanged,
  });

  @override
  State<TvStreamingView> createState() => _TvStreamingViewState();
}

class _TvStreamingViewState extends State<TvStreamingView> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _listScrollController = ScrollController();

  VideoPlayerController? _videoController;
  int _playRequestId = 0;

  List<_TvChannelEntry> _allChannels = [];
  String _searchQuery = '';
  String _selectedFilter = 'ทั้งหมด';
  bool _onlyHd = false;
  int _activeChannelIndex = 0;
  bool _isPlaying = false;
  bool _isBuffering = true;
  String? _playerError;
  bool _isFullscreen = false;
  bool _showFullscreenChannelDrawer = false;
  bool _showOverlayControls = true;
  Timer? _controlsHideTimer;

  static const Duration _autoHideDelay = Duration(seconds: 4);

  static const List<String> _filterTabs = [
    'ทั้งหมด',
    'ทีวีดิจิทัล',
    'ไทยลีก',
    'กีฬาสด',
    'ภาพยนตร์',
    'การ์ตูน',
    'ข่าว/บันเทิง',
  ];

  @override
  void initState() {
    super.initState();
    _rebuildChannels(autoPlayFirst: true);
    _resetControlsHideTimer();
  }

  @override
  void didUpdateWidget(covariant TvStreamingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items != widget.items) {
      _rebuildChannels(autoPlayFirst: false);
    }
  }

  @override
  void dispose() {
    _playRequestId++;
    _controlsHideTimer?.cancel();
    _searchController.dispose();
    _listScrollController.dispose();
    if (_isFullscreen) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    unawaited(_disposeVideoController());
    super.dispose();
  }

  Future<void> _disposeVideoController() async {
    final old = _videoController;
    _videoController = null;
    if (old != null) {
      old.removeListener(_onVideoControllerUpdate);
      await old.dispose();
    }
  }

  void _onVideoControllerUpdate() {
    final ctrl = _videoController;
    if (ctrl == null || !mounted) return;

    final val = ctrl.value;
    if (val.hasError) {
      debugPrint('TV Stream Error: ${val.errorDescription}');
      setState(() {
        _isBuffering = false;
        _isPlaying = false;
        _playerError = 'สตรีมช่องนี้ขัดข้องชั่วคราว';
      });
      return;
    }

    setState(() {
      _isPlaying = val.isPlaying;
      _isBuffering = !val.isInitialized || val.isBuffering;
    });
  }

  void _resetControlsHideTimer() {
    _controlsHideTimer?.cancel();
    if (!_showOverlayControls || _showFullscreenChannelDrawer) return;
    _controlsHideTimer = Timer(_autoHideDelay, () {
      if (mounted && !_showFullscreenChannelDrawer && _showOverlayControls) {
        setState(() {
          _showOverlayControls = false;
        });
      }
    });
  }

  void _toggleOverlayControls() {
    if (_showFullscreenChannelDrawer) {
      setState(() {
        _showFullscreenChannelDrawer = false;
        _showOverlayControls = true;
      });
      _resetControlsHideTimer();
      return;
    }

    setState(() {
      _showOverlayControls = !_showOverlayControls;
    });
    if (_showOverlayControls) {
      _resetControlsHideTimer();
    } else {
      _controlsHideTimer?.cancel();
    }
  }

  String _detectTag(String name, String info) {
    final text = '$name $info'.toLowerCase();
    if (text.contains('ไทยลีก') || text.contains('thai league')) {
      return 'ไทยลีก';
    }
    if (text.contains('กีฬา') ||
        text.contains('sport') ||
        text.contains('บอล') ||
        text.contains('ฟุตบอล') ||
        text.contains('มวย')) {
      return 'กีฬาสด';
    }
    if (text.contains('ทีวีดิจิทัล') ||
        text.contains('3hd') ||
        text.contains('5hd') ||
        text.contains('7hd') ||
        text.contains('workpoint') ||
        text.contains('mcot') ||
        text.contains('amarintv') ||
        text.contains('thairath') ||
        text.contains('one hd') ||
        text.contains('pptv') ||
        text.contains('mono') ||
        text.contains('ช่อง 3') ||
        text.contains('ช่อง 7')) {
      return 'ทีวีดิจิทัล';
    }
    if (text.contains('การ์ตูน') ||
        text.contains('cartoon') ||
        text.contains('อนิเมะ') ||
        text.contains('anime')) {
      return 'การ์ตูน';
    }
    if (text.contains('หนัง') ||
        text.contains('movie') ||
        text.contains('film') ||
        text.contains('cinema')) {
      return 'ภาพยนตร์';
    }
    return 'ข่าว/บันเทิง';
  }

  void _rebuildChannels({required bool autoPlayFirst}) {
    final list = <_TvChannelEntry>[];
    int idx = 0;

    for (final raw in widget.items) {
      if (raw is Station) {
        if (raw.url.trim().isEmpty) continue;
        final tag = _detectTag(raw.name, raw.info);
        list.add(
          _TvChannelEntry(
            index: idx++,
            name: raw.name.trim(),
            image: raw.image.trim(),
            info: raw.info.trim().isNotEmpty ? raw.info.trim() : tag,
            url: raw.url.trim(),
            referer: raw.referer.trim(),
            userAgent: raw.userAgent.trim(),
            tag: tag,
          ),
        );
      } else if (raw is SeriesGroup) {
        for (final st in raw.stations) {
          if (st.url.trim().isEmpty) continue;
          final chName =
              st.name.trim().isNotEmpty && st.name.trim() != 'ไม่มีชื่อ'
                  ? st.name.trim()
                  : raw.groupName.trim();
          final chImg = st.image.trim().isNotEmpty
              ? st.image.trim()
              : raw.groupImage.trim();
          final chInfo =
              st.info.trim().isNotEmpty ? st.info.trim() : raw.groupName.trim();
          final tag = _detectTag(chName, chInfo);
          list.add(
            _TvChannelEntry(
              index: idx++,
              name: chName,
              image: chImg,
              info: chInfo,
              url: st.url.trim(),
              referer: st.referer.trim(),
              userAgent: st.userAgent.trim(),
              tag: tag,
            ),
          );
        }
      }
    }

    setState(() {
      _allChannels = list;
      if (_activeChannelIndex >= _allChannels.length) {
        _activeChannelIndex = 0;
      }
    });

    if (autoPlayFirst && _allChannels.isNotEmpty) {
      _playChannelAt(_activeChannelIndex);
    }
  }

  Future<void> _playChannelAt(int index, {bool closeDrawer = false}) async {
    if (index < 0 || index >= _allChannels.length) return;
    final channel = _allChannels[index];
    final reqId = ++_playRequestId;

    setState(() {
      _activeChannelIndex = index;
      _playerError = null;
      _isBuffering = true;
      _isPlaying = false;
      _showOverlayControls = true;
      if (closeDrawer) {
        _showFullscreenChannelDrawer = false;
      }
    });
    _resetControlsHideTimer();

    await _disposeVideoController();
    if (!mounted || reqId != _playRequestId) return;

    final uri = Uri.tryParse(channel.url);
    if (uri == null || !uri.hasScheme) {
      setState(() {
        _isBuffering = false;
        _playerError = 'ลิงก์สตรีมช่องนี้ไม่ถูกต้อง';
      });
      return;
    }

    final controller = VideoPlayerController.networkUrl(
      uri,
      httpHeaders: channel.headers,
    );
    _videoController = controller;
    controller.addListener(_onVideoControllerUpdate);

    try {
      await controller.initialize();
      if (!mounted ||
          reqId != _playRequestId ||
          _videoController != controller) {
        return;
      }
      await controller.play();
      if (!mounted ||
          reqId != _playRequestId ||
          _videoController != controller) {
        return;
      }
      setState(() {
        _isBuffering = controller.value.isBuffering;
        _isPlaying = controller.value.isPlaying;
        _playerError = null;
      });
    } catch (e) {
      debugPrint('TV Play Error: $e');
      if (mounted && reqId == _playRequestId) {
        setState(() {
          _isBuffering = false;
          _isPlaying = false;
          _playerError = 'ไม่สามารถเปิดสตรีมช่องนี้ได้';
        });
      }
    }
  }

  Future<void> _togglePlayOrPause() async {
    final ctrl = _videoController;
    if (ctrl == null || !ctrl.value.isInitialized) {
      await _playChannelAt(_activeChannelIndex);
      _resetControlsHideTimer();
      return;
    }

    if (ctrl.value.isPlaying) {
      await ctrl.pause();
    } else {
      await ctrl.play();
    }
    _resetControlsHideTimer();
  }

  List<_TvChannelEntry> get _filteredChannels {
    final q = _searchQuery.trim().toLowerCase();
    return _allChannels.where((ch) {
      if (_selectedFilter != 'ทั้งหมด' && ch.tag != _selectedFilter) {
        return false;
      }
      if (_onlyHd && ch.resolutionBadge == '480p') {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = '${ch.name} ${ch.info} ${ch.tag}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  int _countForFilter(String filter) {
    if (filter == 'ทั้งหมด') return _allChannels.length;
    return _allChannels.where((c) => c.tag == filter).length;
  }

  void _toggleFullscreen() {
    final nextFullscreen = !_isFullscreen;
    setState(() {
      _isFullscreen = nextFullscreen;
      _showOverlayControls = true;
      if (!nextFullscreen) {
        _showFullscreenChannelDrawer = false;
      }
    });
    widget.onFullscreenChanged?.call(nextFullscreen);
    _resetControlsHideTimer();

    if (nextFullscreen) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  Widget _buildChannelLogo(String imageUrl, {double size = 42}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF1A1C20),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      clipBehavior: Clip.antiAlias,
      child: imageUrl.isNotEmpty
          ? Image.network(
              imageUrl,
              fit: BoxFit.contain,
              cacheWidth: 120,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.live_tv_rounded,
                color: Colors.white54,
                size: 20,
              ),
            )
          : const Icon(
              Icons.live_tv_rounded,
              color: Colors.white54,
              size: 20,
            ),
    );
  }

  Widget _buildFullscreenChannelDrawer() {
    final filtered = _filteredChannels;

    return Container(
      width: 310,
      height: double.infinity,
      decoration: const BoxDecoration(
        color: Color(0xFF111317),
        border: Border(
          left: BorderSide(color: Colors.white12, width: 1),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'เปลี่ยนช่องทีวีสด (${_allChannels.length})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    setState(() {
                      _showFullscreenChannelDrawer = false;
                      _showOverlayControls = true;
                    });
                    _resetControlsHideTimer();
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              scrollDirection: Axis.horizontal,
              itemCount: _filterTabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final tab = _filterTabs[idx];
                final selected = _selectedFilter == tab;
                return InkWell(
                  onTap: () => setState(() => _selectedFilter = tab),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: selected ? Colors.white : const Color(0xFF1A1D22),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected ? Colors.white : Colors.white12,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      tab,
                      style: TextStyle(
                        color: selected ? Colors.black : Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Text(
                      'ไม่พบช่องในหมวดนี้',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final ch = filtered[i];
                      final isCurrent = ch.index == _activeChannelIndex;
                      return InkWell(
                        onTap: () =>
                            _playChannelAt(ch.index, closeDrawer: true),
                        borderRadius: BorderRadius.circular(11),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isCurrent
                                ? const Color(0xFF211417)
                                : const Color(0xFF171A1F),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: isCurrent
                                  ? const Color(0xFFE53935)
                                  : Colors.white10,
                              width: isCurrent ? 1.3 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              _buildChannelLogo(ch.image, size: 36),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ch.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'CH ${ch.index + 1} • ${ch.tag}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isCurrent)
                                const Icon(
                                  Icons.graphic_eq_rounded,
                                  color: Color(0xFFE53935),
                                  size: 18,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoSurface() {
    final ctrl = _videoController;
    if (ctrl == null || !ctrl.value.isInitialized) {
      return const SizedBox.expand();
    }
    final ratio = ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : 16 / 9;
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: VideoPlayer(ctrl),
      ),
    );
  }

  Widget _buildPlayerSection(_TvChannelEntry? activeChannel) {
    final double playerHeight =
        _isFullscreen ? MediaQuery.of(context).size.height : 220;

    return Container(
      width: double.infinity,
      height: playerHeight,
      color: Colors.black,
      child: Row(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildVideoSurface(),
                if (_isBuffering && _playerError == null)
                  const IgnorePointer(
                    child: Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFE53935),
                        strokeWidth: 2.5,
                      ),
                    ),
                  ),
                if (_playerError != null)
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _playerError!,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _toggleOverlayControls,
                  child: _showOverlayControls
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            Positioned(
                              top: 8,
                              left: 10,
                              right: 10,
                              child: Row(
                                children: [
                                  if (_isFullscreen)
                                    InkWell(
                                      onTap: _toggleFullscreen,
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.65),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                              color: Colors.white24),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.arrow_back_rounded,
                                              color: Colors.white,
                                              size: 16,
                                            ),
                                            SizedBox(width: 4),
                                            Text(
                                              'ออกเต็มจอ',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  else if (widget.onBackToHome != null)
                                    InkWell(
                                      onTap: widget.onBackToHome,
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.55),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.arrow_back_rounded,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE53935),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.circle,
                                            size: 6, color: Colors.white),
                                        SizedBox(width: 4),
                                        Text(
                                          'LIVE',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      activeChannel?.name ??
                                          'กำลังเตรียมช่องทีวี',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        shadows: [
                                          Shadow(
                                              color: Colors.black,
                                              blurRadius: 6)
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (!_isFullscreen &&
                                      activeChannel != null) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.65),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: Colors.greenAccent
                                              .withValues(alpha: 0.5),
                                        ),
                                      ),
                                      child: const Text(
                                        '● ตรง HD',
                                        style: TextStyle(
                                          color: Colors.greenAccent,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.65),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        activeChannel.resolutionBadge,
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
                            Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: _allChannels.isEmpty
                                        ? null
                                        : () {
                                            final prev = (_activeChannelIndex -
                                                    1 +
                                                    _allChannels.length) %
                                                _allChannels.length;
                                            _playChannelAt(prev);
                                          },
                                    icon: const Icon(
                                      Icons.skip_previous_rounded,
                                      color: Colors.white,
                                      size: 32,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  InkWell(
                                    onTap: _togglePlayOrPause,
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.6),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        _isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 30,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  IconButton(
                                    onPressed: _allChannels.isEmpty
                                        ? null
                                        : () {
                                            final next = (_activeChannelIndex +
                                                    1) %
                                                _allChannels.length;
                                            _playChannelAt(next);
                                          },
                                    icon: const Icon(
                                      Icons.skip_next_rounded,
                                      color: Colors.white,
                                      size: 32,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              bottom: 8,
                              left: 12,
                              right: 52,
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      activeChannel != null
                                          ? '● ${activeChannel.name} • เรียลไทม์'
                                          : '● เรียลไทม์',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        shadows: [
                                          Shadow(
                                              color: Colors.black,
                                              blurRadius: 6)
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_isFullscreen) ...[
                                    const SizedBox(width: 10),
                                    InkWell(
                                      onTap: () {
                                        final nextDrawer =
                                            !_showFullscreenChannelDrawer;
                                        setState(() {
                                          _showFullscreenChannelDrawer =
                                              nextDrawer;
                                          _showOverlayControls = true;
                                        });
                                        if (nextDrawer) {
                                          _controlsHideTimer?.cancel();
                                        } else {
                                          _resetControlsHideTimer();
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _showFullscreenChannelDrawer
                                              ? const Color(0xFFE53935)
                                              : Colors.black
                                                  .withValues(alpha: 0.65),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                              color: Colors.white24),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons
                                                  .format_list_bulleted_rounded,
                                              color: Colors.white,
                                              size: 14,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'ช่องสด (${_allChannels.length})',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Positioned(
                              bottom: 6,
                              right: 8,
                              child: InkWell(
                                onTap: _toggleFullscreen,
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Icon(
                                    _isFullscreen
                                        ? Icons.fullscreen_exit_rounded
                                        : Icons.fullscreen_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.expand(),
                ),
              ],
            ),
          ),
          if (_isFullscreen && _showFullscreenChannelDrawer)
            _buildFullscreenChannelDrawer(),
        ],
      ),
    );
  }

  Widget _buildActiveChannelBanner(_TvChannelEntry? activeChannel) {
    if (activeChannel == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF16181C),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          _buildChannelLogo(activeChannel.image, size: 46),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        activeChannel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.graphic_eq_rounded,
                      color: Color(0xFFE53935),
                      size: 16,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${activeChannel.info} (${activeChannel.index + 1}/${_allChannels.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: _allChannels.isEmpty
                ? null
                : () {
                    final prev =
                        (_activeChannelIndex - 1 + _allChannels.length) %
                            _allChannels.length;
                    _playChannelAt(prev);
                  },
            icon:
                const Icon(Icons.skip_previous_rounded, color: Colors.white70),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: _allChannels.isEmpty
                ? null
                : () {
                    final next =
                        (_activeChannelIndex + 1) % _allChannels.length;
                    _playChannelAt(next);
                  },
            icon: const Icon(Icons.skip_next_rounded, color: Colors.white70),
          ),
          const SizedBox(width: 4),
          OutlinedButton.icon(
            onPressed: _toggleFullscreen,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white24),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.fullscreen_rounded, size: 16),
            label: const Text(
              'เต็มจอ',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final _TvChannelEntry? activeChannel =
        _allChannels.isNotEmpty && _activeChannelIndex < _allChannels.length
            ? _allChannels[_activeChannelIndex]
            : null;

    if (_isFullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _buildPlayerSection(activeChannel),
      );
    }

    final filtered = _filteredChannels;

    return Container(
      color: const Color(0xFF0D0F12),
      child: Column(
        children: [
          SafeArea(
            bottom: false,
            child: _buildPlayerSection(activeChannel),
          ),
          _buildActiveChannelBanner(activeChannel),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF16181C),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText:
                            'ค้นหาจาก ${_allChannels.length} ช่อง (เช่น ช่อง 3, ไทยลีก...)',
                        hintStyle: const TextStyle(
                          color: Colors.white38,
                          fontSize: 12,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: Colors.white54,
                          size: 18,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white54,
                                  size: 16,
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => setState(() => _onlyHd = !_onlyHd),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _onlyHd
                          ? const Color(0xFF1B3A26)
                          : const Color(0xFF16181C),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _onlyHd
                            ? Colors.greenAccent.withValues(alpha: 0.6)
                            : Colors.white12,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      '● ตรง HD',
                      style: TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              scrollDirection: Axis.horizontal,
              itemCount: _filterTabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final tab = _filterTabs[idx];
                final count = _countForFilter(tab);
                final selected = _selectedFilter == tab;
                return InkWell(
                  onTap: () => setState(() => _selectedFilter = tab),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: selected ? Colors.white : const Color(0xFF16181C),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected ? Colors.white : Colors.white12,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$tab ($count)',
                      style: TextStyle(
                        color: selected ? Colors.black : Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Text(
                      'ไม่พบช่องสตรีมมิ่งที่ค้นหา',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  )
                : ListView.separated(
                    controller: _listScrollController,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 84),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final ch = filtered[i];
                      final isCurrent = ch.index == _activeChannelIndex;

                      return InkWell(
                        onTap: () => _playChannelAt(ch.index),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isCurrent
                                ? const Color(0xFF1D1416)
                                : const Color(0xFF16181C),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isCurrent
                                  ? const Color(0xFFE53935)
                                  : Colors.white10,
                              width: isCurrent ? 1.4 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 24,
                                child: Text(
                                  ch.indexLabel,
                                  style: TextStyle(
                                    color: isCurrent
                                        ? const Color(0xFFE53935)
                                        : Colors.white38,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              _buildChannelLogo(ch.image, size: 42),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            ch.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          ch.resolutionBadge,
                                          style: const TextStyle(
                                            color: Colors.white60,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '● ${ch.info}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isCurrent
                                            ? const Color(0xFFE53935)
                                            : Colors.white54,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              isCurrent
                                  ? const Icon(
                                      Icons.graphic_eq_rounded,
                                      color: Color(0xFFE53935),
                                      size: 20,
                                    )
                                  : Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF22252B),
                                        borderRadius: BorderRadius.circular(10),
                                        border:
                                            Border.all(color: Colors.white12),
                                      ),
                                      child: const Text(
                                        'ดูสด',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
