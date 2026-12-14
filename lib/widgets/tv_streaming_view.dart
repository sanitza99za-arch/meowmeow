import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

class TvChannelItem {
  final String name;
  final String url;
  final String? logo;
  final String? group;
  final String? userAgent;
  final String? referer;
  final Map<String, String>? extraHeaders;

  const TvChannelItem({
    required this.name,
    required this.url,
    this.logo,
    this.group,
    this.userAgent,
    this.referer,
    this.extraHeaders,
  });

  factory TvChannelItem.fromDynamic(dynamic raw) {
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);

      final name = (map['name'] ??
              map['title'] ??
              map['tvg-name'] ??
              map['channel_name'] ??
              'ช่องทีวี')
          .toString()
          .trim();

      final url = (map['url'] ??
              map['stream_url'] ??
              map['link'] ??
              map['src'] ??
              '')
          .toString()
          .trim();

      final logo = (map['logo'] ??
              map['tvg-logo'] ??
              map['icon'] ??
              map['image'] ??
              map['tvg_logo'])
          ?.toString()
          .trim();

      final group = (map['group'] ??
              map['group-title'] ??
              map['group_title'] ??
              map['category'] ??
              map['cat'])
          ?.toString()
          .trim();

      final userAgent = (map['userAgent'] ??
              map['user_agent'] ??
              map['http_user_agent'] ??
              map['ua'])
          ?.toString()
          .trim();

      final referer = (map['referer'] ??
              map['referrer'] ??
              map['http_referer'])
          ?.toString()
          .trim();

      Map<String, String>? headersMap;
      if (map['headers'] is Map) {
        headersMap = {};
        (map['headers'] as Map).forEach((k, v) {
          if (k != null && v != null && k.toString().trim().isNotEmpty) {
            headersMap![k.toString().trim()] = v.toString();
          }
        });
      }

      return TvChannelItem(
        name: name.isEmpty ? 'ช่องทีวี' : name,
        url: url,
        logo: (logo == null || logo.isEmpty) ? null : logo,
        group: (group == null || group.isEmpty) ? 'ทั่วไป' : group,
        userAgent: (userAgent == null || userAgent.isEmpty) ? null : userAgent,
        referer: (referer == null || referer.isEmpty) ? null : referer,
        extraHeaders: headersMap,
      );
    }

    return TvChannelItem(
      name: 'ช่องทีวี',
      url: raw?.toString().trim() ?? '',
      group: 'ทั่วไป',
    );
  }

  Map<String, String> buildHttpHeaders() {
    final headers = <String, String>{};
    if (extraHeaders != null) {
      headers.addAll(extraHeaders!);
    }
    if (userAgent != null && userAgent!.isNotEmpty) {
      headers['User-Agent'] = userAgent!;
    }
    if (referer != null && referer!.isNotEmpty) {
      headers['Referer'] = referer!;
    }
    return headers;
  }
}

class TvStreamingView extends StatefulWidget {
  final List<dynamic>? items;
  final List<dynamic>? channels;
  final int initialIndex;
  final String? title;
  final dynamic theme;
  final FutureOr<void> Function()? onRefresh;
  final ValueChanged<bool>? onFullscreenChanged;
  final VoidCallback? onBackToHome;

  const TvStreamingView({
    super.key,
    this.items,
    this.channels,
    this.initialIndex = 0,
    this.title,
    this.theme,
    this.onRefresh,
    this.onFullscreenChanged,
    this.onBackToHome,
  });

  @override
  State<TvStreamingView> createState() => _TvStreamingViewState();
}

class _TvStreamingViewState extends State<TvStreamingView> {
  final TextEditingController _searchController = TextEditingController();

  late final List<TvChannelItem> _allChannels;
  late final List<String> _groups;

  VideoPlayerController? _controller;
  Timer? _initTimeoutTimer;
  Timer? _hideControlsTimer;

  int _currentIndex = 0;
  String _selectedGroup = 'ทั้งหมด';
  String _searchQuery = '';

  bool _isLoading = true;
  bool _isPlaying = false;
  bool _isMuted = false;
  bool _isFullscreen = false;
  bool _showControls = true;
  bool _showDebugBox = false;
  String? _errorMessage;
  Map<String, String> _lastHeaders = const {};

  List<TvChannelItem> get _filteredChannels {
    return _allChannels.where((item) {
      final matchGroup = _selectedGroup == 'ทั้งหมด' ||
          (item.group ?? 'ทั่วไป') == _selectedGroup;
      final q = _searchQuery.trim().toLowerCase();
      final matchQuery = q.isEmpty ||
          item.name.toLowerCase().contains(q) ||
          (item.group ?? '').toLowerCase().contains(q);
      return matchGroup && matchQuery;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    final rawList = widget.items ?? widget.channels ?? const <dynamic>[];
    _allChannels = rawList
        .map(TvChannelItem.fromDynamic)
        .where((e) => e.url.isNotEmpty)
        .toList();

    final groupSet = <String>{'ทั้งหมด'};
    for (final ch in _allChannels) {
      groupSet.add(ch.group ?? 'ทั่วไป');
    }
    _groups = groupSet.toList();

    if (_allChannels.isEmpty) {
      _isLoading = false;
      _errorMessage = 'ไม่พบรายการช่องทีวีที่มีลิงก์ใช้งานได้';
      return;
    }

    _currentIndex = widget.initialIndex.clamp(0, _allChannels.length - 1);
    _playChannelAt(_currentIndex);
  }

  @override
  void dispose() {
    _initTimeoutTimer?.cancel();
    _hideControlsTimer?.cancel();
    _searchController.dispose();
    _exitFullscreenSystemChrome();
    _disposeController();
    super.dispose();
  }

  void _enterFullscreenSystemChrome() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  void _exitFullscreenSystemChrome() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  void _toggleFullscreen() {
    final nextFullscreen = !_isFullscreen;
    setState(() {
      _isFullscreen = nextFullscreen;
      _showControls = true;
    });
    widget.onFullscreenChanged?.call(nextFullscreen);

    if (nextFullscreen) {
      _enterFullscreenSystemChrome();
      _scheduleHideControls();
    } else {
      _hideControlsTimer?.cancel();
      _exitFullscreenSystemChrome();
    }
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _isPlaying && !_showDebugBox) {
        setState(() => _showControls = false);
      }
    });
  }

  Future<void> _handleRefreshAction() async {
    if (widget.onRefresh != null) {
      await widget.onRefresh!();
    }
    if (_allChannels.isNotEmpty) {
      await _playChannelAt(_currentIndex);
    }
  }

  void _handleBackAction() {
    if (_isFullscreen) {
      _toggleFullscreen();
      return;
    }
    if (widget.onBackToHome != null) {
      widget.onBackToHome!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _disposeController() async {
    _initTimeoutTimer?.cancel();
    final old = _controller;
    _controller = null;
    if (old != null) {
      old.removeListener(_onPlayerUpdate);
      await old.dispose();
    }
  }

  void _onPlayerUpdate() {
    final ctrl = _controller;
    if (ctrl == null || !mounted) return;

    final val = ctrl.value;
    if (val.hasError) {
      _initTimeoutTimer?.cancel();
      setState(() {
        _isLoading = false;
        _isPlaying = false;
        _errorMessage = val.errorDescription ?? 'เกิดข้อผิดพลาดระหว่างเล่นสตรีม';
      });
      return;
    }

    if (val.isInitialized) {
      _initTimeoutTimer?.cancel();
    }

    setState(() {
      _isLoading = !val.isInitialized || val.isBuffering;
      _isPlaying = val.isPlaying;
    });
  }

  Future<void> _playChannelAt(int index) async {
    if (index < 0 || index >= _allChannels.length) return;

    final item = _allChannels[index];
    final headers = item.buildHttpHeaders();

    debugPrint('=== TV STREAM PLAY ===');
    debugPrint('Index   : $index / ${_allChannels.length}');
    debugPrint('Name    : ${item.name}');
    debugPrint('Group   : ${item.group}');
    debugPrint('URL     : ${item.url}');
    debugPrint('Headers : $headers');

    setState(() {
      _currentIndex = index;
      _isLoading = true;
      _isPlaying = false;
      _errorMessage = null;
      _lastHeaders = headers;
      _showControls = true;
    });

    await _disposeController();

    final uri = Uri.tryParse(item.url);
    if (uri == null || !uri.hasScheme) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'รูปแบบลิงก์ไม่ถูกต้อง: ${item.url}';
      });
      return;
    }

    final controller = VideoPlayerController.networkUrl(
      uri,
      httpHeaders: headers,
    );
    _controller = controller;
    controller.addListener(_onPlayerUpdate);

    _initTimeoutTimer = Timer(const Duration(seconds: 20), () {
      if (!mounted || _controller != controller) return;
      if (!controller.value.isInitialized) {
        debugPrint('TV Play Timeout for: ${item.url}');
        setState(() {
          _isLoading = false;
          _isPlaying = false;
          _errorMessage =
              'หมดเวลาเชื่อมต่อสตรีม (20 วินาที) ลองกดโหลดใหม่หรือเช็กต้นทาง';
        });
      }
    });

    try {
      await controller.initialize();
      if (!mounted || _controller != controller) return;
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      await controller.play();
      _initTimeoutTimer?.cancel();
      _scheduleHideControls();

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isPlaying = controller.value.isPlaying;
        _errorMessage = null;
      });
    } catch (e) {
      _initTimeoutTimer?.cancel();
      debugPrint('TV Play Error: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isPlaying = false;
        _errorMessage = 'ไม่สามารถเปิดสตรีมได้: $e';
      });
    }
  }

  Future<void> _togglePlayPause() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) {
      await _playChannelAt(_currentIndex);
      return;
    }
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
      setState(() {
        _isPlaying = false;
        _showControls = true;
      });
    } else {
      await ctrl.play();
      setState(() {
        _isPlaying = true;
      });
      _scheduleHideControls();
    }
  }

  Future<void> _toggleMute() async {
    final nextMuted = !_isMuted;
    setState(() => _isMuted = nextMuted);
    await _controller?.setVolume(nextMuted ? 0.0 : 1.0);
  }

  Widget _buildPlayerBox(TvChannelItem? currentChannel) {
    final ctrl = _controller;
    final isReady = ctrl != null && ctrl.value.isInitialized;

    return GestureDetector(
      onTap: () {
        setState(() => _showControls = !_showControls);
        if (_showControls && _isPlaying) {
          _scheduleHideControls();
        }
      },
      child: Container(
        color: Colors.black,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isReady && _errorMessage == null)
              Center(
                child: AspectRatio(
                  aspectRatio: ctrl.value.aspectRatio > 0
                      ? ctrl.value.aspectRatio
                      : 16 / 9,
                  child: VideoPlayer(ctrl),
                ),
              ),
            if (_isLoading && _errorMessage == null)
              const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Colors.amber),
                  SizedBox(height: 10),
                  Text(
                    'กำลังเชื่อมต่อสตรีม...',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.redAccent,
                        size: 36,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13),
                      ),
                      if (currentChannel != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'ช่อง: ${currentChannel.name}\nURL: ${currentChannel.url}\nHeaders: $_lastHeaders',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: _handleRefreshAction,
                        icon: const Icon(Icons.refresh),
                        label: const Text('ลองใหม่อีกครั้ง'),
                      ),
                    ],
                  ),
                ),
              ),
            if (_showControls) ...[
              Positioned(
                top: 8,
                left: 10,
                right: 10,
                child: Row(
                  children: [
                    if (currentChannel != null)
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_currentIndex + 1}/${_allChannels.length} • ${currentChannel.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    _CircleControlButton(
                      icon: _isMuted ? Icons.volume_off : Icons.volume_up,
                      onTap: _toggleMute,
                    ),
                    const SizedBox(width: 6),
                    _CircleControlButton(
                      icon: Icons.refresh,
                      onTap: _handleRefreshAction,
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        onPressed: _currentIndex > 0
                            ? () => _playChannelAt(_currentIndex - 1)
                            : null,
                        icon: const Icon(
                          Icons.skip_previous,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        onPressed: _togglePlayPause,
                        icon: Icon(
                          _isPlaying
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_filled,
                          color: Colors.amber,
                          size: 38,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: _currentIndex < _allChannels.length - 1
                                ? () => _playChannelAt(_currentIndex + 1)
                                : null,
                            icon: const Icon(
                              Icons.skip_next,
                              color: Colors.white,
                            ),
                          ),
                          IconButton(
                            onPressed: _toggleFullscreen,
                            icon: Icon(
                              _isFullscreen
                                  ? Icons.fullscreen_exit
                                  : Icons.fullscreen,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDebugPanel(TvChannelItem? currentChannel) {
    if (!_showDebugBox || currentChannel == null) return const SizedBox.shrink();
    final ctrl = _controller;
    final size = ctrl?.value.size;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF18181B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: SelectableText(
        'Name: ${currentChannel.name}\n'
        'Group: ${currentChannel.group ?? "-"}\n'
        'URL: ${currentChannel.url}\n'
        'Headers: $_lastHeaders\n'
        'Initialized: ${ctrl?.value.isInitialized ?? false} | '
        'Buffering: ${ctrl?.value.isBuffering ?? false} | '
        'Size: ${size?.width.toInt() ?? 0}x${size?.height.toInt() ?? 0}',
        style: const TextStyle(color: Colors.white70, fontSize: 11),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentChannel =
        _allChannels.isNotEmpty ? _allChannels[_currentIndex] : null;
    final filtered = _filteredChannels;

    if (_isFullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(child: _buildPlayerBox(currentChannel)),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0E0E10),
      appBar: AppBar(
        backgroundColor: const Color(0xFF141417),
        foregroundColor: Colors.white,
        leading: IconButton(
          onPressed: _handleBackAction,
          icon: const Icon(Icons.arrow_back),
          tooltip: 'กลับหน้าหลัก',
        ),
        title: Text(
          currentChannel?.name ?? widget.title ?? 'ดูทีวีสด',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            onPressed: () => setState(() => _showDebugBox = !_showDebugBox),
            icon: Icon(
              Icons.bug_report_outlined,
              color: _showDebugBox ? Colors.amber : Colors.white70,
            ),
            tooltip: 'ข้อมูลสตรีมและ Header',
          ),
          IconButton(
            onPressed: _handleRefreshAction,
            icon: const Icon(Icons.refresh),
            tooltip: 'รีโหลดช่อง',
          ),
        ],
      ),
      body: Column(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: _buildPlayerBox(currentChannel),
          ),
          _buildDebugPanel(currentChannel),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'ค้นหาชื่อช่องหรือหมวดหมู่...',
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white54),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF1C1C21),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
          if (_groups.length > 1)
            SizedBox(
              height: 40,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                scrollDirection: Axis.horizontal,
                itemCount: _groups.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final grp = _groups[i];
                  final selected = grp == _selectedGroup;
                  return ChoiceChip(
                    label: Text(grp),
                    selected: selected,
                    selectedColor: Colors.amber,
                    backgroundColor: const Color(0xFF1C1C21),
                    labelStyle: TextStyle(
                      color: selected ? Colors.black : Colors.white70,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal,
                      fontSize: 12,
                    ),
                    onSelected: (_) => setState(() => _selectedGroup = grp),
                  );
                },
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Text(
                      'ไม่พบช่องที่ตรงกับคำค้นหาหรือหมวดหมู่',
                      style: TextStyle(color: Colors.white54),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Colors.white10),
                    itemBuilder: (context, idx) {
                      final item = filtered[idx];
                      final actualIndex = _allChannels.indexOf(item);
                      final isCurrent = actualIndex == _currentIndex;

                      return ListTile(
                        selected: isCurrent,
                        selectedTileColor: Colors.white10,
                        leading: CircleAvatar(
                          backgroundColor:
                              isCurrent ? Colors.amber : Colors.white12,
                          foregroundColor:
                              isCurrent ? Colors.black : Colors.white,
                          child: Text(
                            '${actualIndex + 1}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        title: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isCurrent ? Colors.amber : Colors.white,
                            fontWeight:
                                isCurrent ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        subtitle: Text(
                          '${item.group ?? "ทั่วไป"} • ${item.url}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                        trailing: isCurrent
                            ? const Icon(Icons.graphic_eq, color: Colors.amber)
                            : const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white38,
                              ),
                        onTap: () => _playChannelAt(actualIndex),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _CircleControlButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleControlButton({
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: const BoxDecoration(
          color: Colors.black54,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }
}
