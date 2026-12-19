// lib/video_player_screen.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'app_theme.dart';
import 'fallback_media_kit_player.dart';
import 'local_doh_proxy.dart';
import 'models.dart';
import 'video_watch_history_helper.dart';
import 'widgets/vip_packages_sheet.dart';
import 'widgets/video_locked_screen.dart';
import 'widgets/video_volume_indicator.dart';
import 'widgets/video_controls_overlay.dart';
import 'widgets/video_keyboard_handler.dart';
import 'widgets/video_loading_view.dart';
import 'widgets/video_vip_gate_view.dart';
import 'widgets/video_auto_next_banner.dart';
import 'widgets/video_episode_picker_sheet.dart';
import 'widgets/video_episode_badge_button.dart';
import 'vip_service.dart';

class VideoPlayerScreen extends StatefulWidget {
  final String videoUrl;
  final Map<String, String>? headers;
  final String? movieTitle;
  final String? imageUrl;
  final VoidCallback? onNextPressed;
  final int? initialPositionMillis;
  final List<Station>? episodes;
  final int? currentEpisodeIndex;
  final String? seriesGroupName;
  final List<dynamic>? sequelItems;
  final List<dynamic>? recommendedItems;
  final AppThemeOption? theme;
  final bool isShortMode;
  final ValueChanged<bool>? onControlsVisibilityChanged;

  const VideoPlayerScreen({
    super.key,
    required this.videoUrl,
    this.headers,
    this.movieTitle,
    this.imageUrl,
    this.onNextPressed,
    this.initialPositionMillis,
    this.episodes,
    this.currentEpisodeIndex,
    this.seriesGroupName,
    this.sequelItems,
    this.recommendedItems,
    this.theme,
    this.isShortMode = false,
    this.onControlsVisibilityChanged,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  static const Duration _fallbackCheckDelay = Duration(seconds: 4);
  static const Duration _controlsAutoHideDelay = Duration(seconds: 4);
  static const int _countdownStartSeconds = 5;

  // เติมโดเมนหรือคำที่ต้องบังคับผ่าน LocalDohProxy ตั้งแต่ต้น (ถ้าต้องการ)
  static const List<String> _proxyHostKeywords = <String>[
    // 'example-blocked-cdn.com',
  ];

  VideoPlayerController? _controller;
  final FallbackMediaKitPlayer _fallbackPlayer = FallbackMediaKitPlayer();
  final VideoWatchHistoryHelper _historyHelper = VideoWatchHistoryHelper();
  final LocalDohProxy _dohProxy = LocalDohProxy();
  Timer? _fallbackTimer;
  Timer? _autoNextTimer;
  Timer? _controlsHideTimer;

  late String _activeVideoUrl;
  late Map<String, String>? _activeHeaders;
  late String _activeTitle;
  late String _activeImageUrl;
  int _activeEpisodeIndex = 0;
  bool _isSwitchingEpisode = false;
  bool _autoNextTriggered = false;
  bool _autoNextCancelledForCurrentEp = false;
  int? _autoNextSecondsLeft;

  bool _useFallbackPlayer = false;
  bool _primaryListenerAttached = false;
  int _targetPositionMillis = 0;
  double _currentVolume = 1.0;

  bool _forceProxyForCurrentUrl = false;
  bool _proxyAttemptedForCurrentUrl = false;
  bool _handlingPrimaryError = false;
  String? _lastTrackedUrl;
  String? _proxyDiagError;

  bool _isInitialized = false;
  bool _showControls = true;
  bool _isRestoringPosition = true;
  bool _isFullScreen = false;
  BoxFit _currentFit = BoxFit.contain;
  String _fitModeName = 'Contain';
  bool _isAdjusting = false;
  double _adjustValue = 0.0;

  bool _isCheckingVip = true;
  bool _isUserVip = false;

  final FocusNode _playerFocusNode = FocusNode();

  List<Station> get _episodesList => widget.episodes ?? const <Station>[];

  bool get _hasMultipleEpisodes => _episodesList.length > 1;

  bool get _hasPreviousEpisode =>
      _hasMultipleEpisodes && _activeEpisodeIndex > 0;

  bool get _hasNextEpisode =>
      widget.onNextPressed != null ||
      (_hasMultipleEpisodes && _activeEpisodeIndex + 1 < _episodesList.length);

  bool get _isPlaying {
    if (_useFallbackPlayer) return _fallbackPlayer.isPlaying;
    return _controller?.value.isPlaying ?? false;
  }

  Duration get _currentPosition {
    if (_useFallbackPlayer) return _fallbackPlayer.position;
    return _controller?.value.position ?? Duration.zero;
  }

  Duration get _totalDuration {
    if (_useFallbackPlayer) return _fallbackPlayer.duration;
    return _controller?.value.duration ?? Duration.zero;
  }

  @override
  void initState() {
    super.initState();
    _activeVideoUrl = widget.videoUrl.trim();
    _lastTrackedUrl = _activeVideoUrl;
    _activeHeaders = widget.headers;
    _activeTitle = widget.movieTitle ?? 'meowseries';
    _activeImageUrl = widget.imageUrl ?? '';
    _activeEpisodeIndex = widget.currentEpisodeIndex ?? 0;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onControlsVisibilityChanged?.call(_showControls);
    });
    _resetControlsHideTimer();
    _checkVipAndInitialize();
  }

  void _resetControlsHideTimer() {
    _controlsHideTimer?.cancel();
    if (!_showControls) return;
    _controlsHideTimer = Timer(_controlsAutoHideDelay, () {
      if (mounted && _showControls) {
        _setControlsVisible(false);
      }
    });
  }

  void _setControlsVisible(bool visible) {
    if (!mounted) return;
    if (_showControls != visible) {
      setState(() {
        _showControls = visible;
      });
      widget.onControlsVisibilityChanged?.call(_showControls);
    }
    if (_showControls) {
      _resetControlsHideTimer();
    } else {
      _controlsHideTimer?.cancel();
    }
  }

  void _toggleControlsFromTap() {
    _setControlsVisible(!_showControls);
  }

  String _episodeLabelAt(int index) {
    if (index < 0 || index >= _episodesList.length) return 'ตอนถัดไป';
    final epName = _episodesList[index].name.trim();
    return (epName.isNotEmpty && epName != 'ไม่มีชื่อ')
        ? epName
        : 'ตอนที่ ${index + 1}';
  }

  String _formatEpisodeTitle(Station ep, int index) {
    final baseName = (widget.seriesGroupName != null &&
            widget.seriesGroupName!.trim().isNotEmpty)
        ? widget.seriesGroupName!.trim()
        : _activeTitle.split(' - ตอนที่').first.trim();
    final epName = ep.name.trim();
    final epText = (epName.isNotEmpty && epName != 'ไม่มีชื่อ')
        ? epName
        : 'ตอนที่ ${index + 1}';
    return '$baseName - $epText';
  }

  void _cancelAutoNextCountdown({bool markCancelled = true}) {
    _autoNextTimer?.cancel();
    _autoNextTimer = null;
    if (!mounted) return;
    setState(() {
      _autoNextSecondsLeft = null;
      if (markCancelled) _autoNextCancelledForCurrentEp = true;
    });
  }

  void _startAutoNextCountdown() {
    if (_autoNextTimer != null ||
        _autoNextSecondsLeft != null ||
        !_hasNextEpisode ||
        _autoNextTriggered ||
        _autoNextCancelledForCurrentEp) {
      return;
    }

    setState(() => _autoNextSecondsLeft = _countdownStartSeconds);

    _autoNextTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final left = _autoNextSecondsLeft ?? 0;
      if (left <= 1) {
        timer.cancel();
        _autoNextTimer = null;
        final shouldPlay =
            !_autoNextTriggered && !_autoNextCancelledForCurrentEp;
        if (shouldPlay) _autoNextTriggered = true;
        setState(() => _autoNextSecondsLeft = null);
        if (shouldPlay) _handleNextEpisode();
      } else {
        setState(() => _autoNextSecondsLeft = left - 1);
      }
    });
  }

  Future<void> _saveCurrentHistory({bool trimAfterSave = false}) {
    return _historyHelper.saveHistory(
      positionMillis: _currentPosition.inMilliseconds,
      isRestoringPosition: _isRestoringPosition,
      currentPosition: _currentPosition,
      totalDuration: _totalDuration,
      title: _activeTitle,
      imageUrl: _activeImageUrl,
      videoUrl: _activeVideoUrl,
      trimAfterSave: trimAfterSave,
    );
  }

  Future<void> _disposePlayers() async {
    _fallbackTimer?.cancel();
    _controlsHideTimer?.cancel();
    final oldController = _controller;
    _controller = null;
    if (oldController != null && _primaryListenerAttached) {
      oldController.removeListener(_videoListener);
      _primaryListenerAttached = false;
    }
    await oldController?.dispose();
    if (_useFallbackPlayer) {
      await _fallbackPlayer.dispose();
    }
    await _dohProxy.stop();
  }

  Future<void> _switchToEpisode(int index) async {
    if (index < 0 || index >= _episodesList.length) return;
    if (index == _activeEpisodeIndex && _isInitialized) return;

    _cancelAutoNextCountdown(markCancelled: false);
    if (_isInitialized) await _saveCurrentHistory(trimAfterSave: true);
    await _disposePlayers();

    final station = _episodesList[index];
    final nextUrl = station.url.trim();
    final nextHeaders = <String, String>{
      if (station.referer.trim().isNotEmpty) 'Referer': station.referer.trim(),
      if (station.userAgent.trim().isNotEmpty)
        'User-Agent': station.userAgent.trim(),
    };

    if (!mounted) return;
    _historyHelper.resetForNewEpisode();
    setState(() {
      _isSwitchingEpisode = true;
      _autoNextTriggered = false;
      _autoNextCancelledForCurrentEp = false;
      _autoNextSecondsLeft = null;
      _activeEpisodeIndex = index;
      _activeVideoUrl = nextUrl;
      _lastTrackedUrl = nextUrl;
      _forceProxyForCurrentUrl = false;
      _proxyAttemptedForCurrentUrl = false;
      _handlingPrimaryError = false;
      _proxyDiagError = null;
      _activeHeaders = nextHeaders.isEmpty ? widget.headers : nextHeaders;
      _activeTitle = _formatEpisodeTitle(station, index);
      _activeImageUrl = station.image.trim().isNotEmpty
          ? station.image.trim()
          : (widget.imageUrl ?? '');
      _useFallbackPlayer = false;
      _isInitialized = false;
      _isRestoringPosition = false;
      _targetPositionMillis = 0;
    });

    await _initVideoPlayer();

    if (mounted) {
      setState(() {
        _isSwitchingEpisode = false;
        _showControls = true;
      });
      widget.onControlsVisibilityChanged?.call(_showControls);
      _resetControlsHideTimer();
    }
  }

  void _handlePreviousEpisode() {
    if (_hasPreviousEpisode) {
      _switchToEpisode(_activeEpisodeIndex - 1);
    }
  }

  void _handleNextEpisode() {
    _cancelAutoNextCountdown(markCancelled: false);
    if (widget.onNextPressed != null) {
      widget.onNextPressed!();
      return;
    }
    if (_hasMultipleEpisodes &&
        _activeEpisodeIndex + 1 < _episodesList.length) {
      _switchToEpisode(_activeEpisodeIndex + 1);
    }
  }

  void _triggerAutoNextIfNeeded() {
    if (!mounted ||
        _autoNextTriggered ||
        _isSwitchingEpisode ||
        _autoNextCancelledForCurrentEp ||
        !_hasNextEpisode) {
      return;
    }

    final dur = _totalDuration;
    if (dur <= Duration.zero) return;

    final remaining = dur - _currentPosition;
    if (remaining <= const Duration(milliseconds: 700)) {
      _cancelAutoNextCountdown(markCancelled: false);
      _autoNextTriggered = true;
      _handleNextEpisode();
    } else if (remaining <= Duration(seconds: _countdownStartSeconds)) {
      _startAutoNextCountdown();
    }
  }

  Future<void> _openEpisodePickerSheet() async {
    if (!_hasMultipleEpisodes) return;
    _controlsHideTimer?.cancel();
    if (!_showControls) _setControlsVisible(true);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14161A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => VideoEpisodePickerSheet(
        seriesGroupName: widget.seriesGroupName,
        episodes: _episodesList,
        activeEpisodeIndex: _activeEpisodeIndex,
        onSelectEpisode: _switchToEpisode,
      ),
    );
    _resetControlsHideTimer();
  }

  Future<void> _seekToPosition(Duration position) async {
    _resetControlsHideTimer();
    if (position < _totalDuration - Duration(seconds: _countdownStartSeconds)) {
      _autoNextTriggered = false;
      _autoNextCancelledForCurrentEp = false;
      _cancelAutoNextCountdown(markCancelled: false);
    }
    if (_useFallbackPlayer) {
      await _fallbackPlayer.seekTo(position);
    } else if (_controller != null && _controller!.value.isInitialized) {
      await _controller!.seekTo(position);
    }
  }

  void _togglePlayPause() {
    if (!_isInitialized) return;
    _resetControlsHideTimer();
    if (_useFallbackPlayer) {
      final wasPlaying = _fallbackPlayer.isPlaying;
      _fallbackPlayer.togglePlayPause();
      if (wasPlaying) _saveCurrentHistory();
      return;
    }

    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final wasPlaying = c.value.isPlaying;
    setState(() => wasPlaying ? c.pause() : c.play());
    if (wasPlaying) _saveCurrentHistory();
  }

  Future<void> _checkVipAndInitialize() async {
    final status = await VipService.getVipStatus();
    if (!mounted) return;

    setState(() {
      _isUserVip = status.isVip;
      _isCheckingVip = false;
    });

    if (!_isUserVip) return;

    if (!kIsWeb) WakelockPlus.enable();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.landscapeLeft,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    if (!_isInitialized) await _initVideoPlayer();
  }

  void _showVipModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const VipPackagesSheet(),
    ).then((_) => _checkVipAndInitialize());
  }

  void _cycleFitMode() {
    _resetControlsHideTimer();
    const modes = [
      (BoxFit.contain, 'Contain (ปกติ)'),
      (BoxFit.cover, 'Cover (ซูมเต็มจอ)'),
      (BoxFit.fill, 'Fill (ยืดเต็มจอ)'),
      (BoxFit.fitWidth, 'Fit Width (เต็มกว้าง)'),
      (BoxFit.fitHeight, 'Fit Height (เต็มสูง)'),
    ];
    final currentIdx = modes.indexWhere((m) => m.$1 == _currentFit);
    final next = modes[(currentIdx + 1) % modes.length];

    setState(() {
      _currentFit = next.$1;
      _fitModeName = next.$2;
    });

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'โหมดแสดงผล: $_fitModeName',
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        backgroundColor: Colors.black.withValues(alpha: 0.15),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(40, 0, 40, 55),
        duration: const Duration(milliseconds: 800),
      ),
    );
  }

  void _toggleFullScreen() {
    _resetControlsHideTimer();
    setState(() => _isFullScreen = !_isFullScreen);
    SystemChrome.setPreferredOrientations(
      _isFullScreen
          ? [DeviceOrientation.landscapeRight, DeviceOrientation.landscapeLeft]
          : [DeviceOrientation.portraitUp],
    );
  }

  bool _hasPrimaryVideoSize() {
    final c = _controller;
    if (c == null || !c.value.isInitialized || c.value.hasError) return false;
    return c.value.size.width > 0 && c.value.size.height > 0;
  }

  void _scheduleFallbackCheck() {
    _fallbackTimer?.cancel();
    _fallbackTimer = Timer(_fallbackCheckDelay, () async {
      if (!mounted || _useFallbackPlayer) return;
      if (!_hasPrimaryVideoSize()) await _switchToFallbackMediaKit();
    });
  }

  void _finishRestoreWindow() {
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _isRestoringPosition = false);
    });
  }

  void _captureAndShowProxyError({String? fallbackLabel}) {
    final rawLastError = _dohProxy.lastError?.trim();
    final msg = (rawLastError != null && rawLastError.isNotEmpty)
        ? rawLastError
        : (fallbackLabel ?? '').trim();
    if (msg.isEmpty || !mounted) return;

    setState(() => _proxyDiagError = msg);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Proxy: $msg',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
          backgroundColor: Colors.red.shade900.withValues(alpha: 0.92),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ),
      );
  }

  bool _shouldUseProxy(String rawUrl) {
    if (kIsWeb || _proxyHostKeywords.isEmpty) return false;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return false;
    }
    final host = uri.host.toLowerCase();
    if (host.isEmpty || host == '127.0.0.1' || host == 'localhost') {
      return false;
    }
    final fullLower = rawUrl.toLowerCase();
    return _proxyHostKeywords.any(
      (kw) =>
          host.contains(kw.toLowerCase()) ||
          fullLower.contains(kw.toLowerCase()),
    );
  }

  Future<String> _preparePlaybackUrl(
    String rawUrl, {
    bool forceProxy = false,
  }) async {
    final trimmed = rawUrl.trim();
    if (kIsWeb) return trimmed;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return trimmed;
    }
    if (uri.host == '127.0.0.1' || uri.host == 'localhost') {
      return trimmed;
    }
    final useProxy =
        forceProxy || _forceProxyForCurrentUrl || _shouldUseProxy(trimmed);
    if (!useProxy) {
      return trimmed;
    }
    try {
      await _dohProxy.start(port: 0, headers: _activeHeaders);
      return _dohProxy.buildProxyUrl(trimmed);
    } catch (e) {
      debugPrint('⚠️ DOH PROXY START ERROR: $e');
      if (mounted) {
        setState(() => _proxyDiagError = 'Start error: $e');
      }
      return trimmed;
    }
  }

  Future<bool> _trySingleProxyRetry() async {
    if (kIsWeb || _proxyAttemptedForCurrentUrl) return false;
    final uri = Uri.tryParse(_activeVideoUrl.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return false;
    }
    if (uri.host == '127.0.0.1' || uri.host == 'localhost') {
      return false;
    }

    _proxyAttemptedForCurrentUrl = true;
    _forceProxyForCurrentUrl = true;
    debugPrint('🔁 RETRY ONCE VIA LOCAL DOH PROXY: $_activeVideoUrl');

    await _disposePlayers();
    if (!mounted) return false;

    setState(() {
      _useFallbackPlayer = false;
      _isInitialized = false;
      _proxyDiagError = null;
    });

    await _initVideoPlayer();
    return _isInitialized && !(_controller?.value.hasError ?? false);
  }

  Future<void> _switchToFallbackMediaKit({bool forceProxy = false}) async {
    if (!mounted || _useFallbackPlayer) return;
    _fallbackTimer?.cancel();

    final resumeMillis = _currentPosition.inMilliseconds > 1000
        ? _currentPosition.inMilliseconds
        : _targetPositionMillis;

    final oldController = _controller;
    _controller = null;
    if (oldController != null && _primaryListenerAttached) {
      oldController.removeListener(_videoListener);
      _primaryListenerAttached = false;
    }

    setState(() {
      _useFallbackPlayer = true;
      _isInitialized = false;
    });
    await oldController?.dispose();

    final playbackUrl = await _preparePlaybackUrl(
      _activeVideoUrl,
      forceProxy: forceProxy,
    );

    try {
      await _fallbackPlayer.start(
        url: playbackUrl,
        headers: _activeHeaders,
        startPosition:
            resumeMillis > 1000 ? Duration(milliseconds: resumeMillis) : null,
        onStateChanged: () {
          if (mounted) {
            setState(() {});
            _triggerAutoNextIfNeeded();
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _isInitialized = true;
        _showControls = true;
      });
      widget.onControlsVisibilityChanged?.call(_showControls);
      _resetControlsHideTimer();
      _finishRestoreWindow();
    } catch (e) {
      debugPrint('🔥 FALLBACK MEDIA_KIT ERROR: $e');
      if (!mounted) return;
      if (!forceProxy && !_proxyAttemptedForCurrentUrl) {
        _proxyAttemptedForCurrentUrl = true;
        _forceProxyForCurrentUrl = true;
        final proxyUrl =
            await _preparePlaybackUrl(_activeVideoUrl, forceProxy: true);
        if (proxyUrl != _activeVideoUrl) {
          try {
            await _fallbackPlayer.dispose();
            await _fallbackPlayer.start(
              url: proxyUrl,
              headers: _activeHeaders,
              startPosition: resumeMillis > 1000
                  ? Duration(milliseconds: resumeMillis)
                  : null,
              onStateChanged: () {
                if (mounted) {
                  setState(() {});
                  _triggerAutoNextIfNeeded();
                }
              },
            );
            if (!mounted) return;
            setState(() {
              _isInitialized = true;
              _showControls = true;
            });
            widget.onControlsVisibilityChanged?.call(_showControls);
            _resetControlsHideTimer();
            _finishRestoreWindow();
            return;
          } catch (proxyErr) {
            debugPrint('🔥 FALLBACK PROXY RETRY ERROR: $proxyErr');
            _captureAndShowProxyError(fallbackLabel: 'Fallback Proxy: $proxyErr');
          }
        }
      } else {
        _captureAndShowProxyError(fallbackLabel: 'Fallback: $e');
      }
      setState(() => _isInitialized = true);
      _isRestoringPosition = false;
    }
  }

  Future<void> _initVideoPlayer() async {
    if (_lastTrackedUrl != _activeVideoUrl) {
      _lastTrackedUrl = _activeVideoUrl;
      _forceProxyForCurrentUrl = false;
      _proxyAttemptedForCurrentUrl = false;
      _handlingPrimaryError = false;
      _proxyDiagError = null;
    }

    _cancelAutoNextCountdown(markCancelled: false);
    _autoNextTriggered = false;
    _autoNextCancelledForCurrentEp = false;

    final targetPosition = await _historyHelper.loadInitialPosition(
      videoUrl: _activeVideoUrl,
      explicitInitialMillis: widget.initialPositionMillis,
      isSwitchingEpisode: _isSwitchingEpisode,
    );
    _targetPositionMillis = targetPosition;

    final playbackUrl = await _preparePlaybackUrl(_activeVideoUrl);

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(playbackUrl),
      httpHeaders: _activeHeaders ?? const <String, String>{},
    );
    _controller = controller;

    try {
      await controller.initialize();
      if (targetPosition > 1000) {
        await controller.seekTo(Duration(milliseconds: targetPosition));
        _historyHelper.lastSavedPositionMillis = targetPosition;
      }

      if (!mounted || _useFallbackPlayer) return;
      setState(() {
        _isInitialized = true;
        _showControls = true;
      });
      widget.onControlsVisibilityChanged?.call(_showControls);
      _resetControlsHideTimer();

      await controller.play();
      controller.addListener(_videoListener);
      _primaryListenerAttached = true;

      if (!_hasPrimaryVideoSize()) _scheduleFallbackCheck();
      _finishRestoreWindow();
    } catch (e) {
      debugPrint('🔥 VIDEO PLAYER INITIALIZE ERROR: $e');
      if (!mounted) return;
      if (!_forceProxyForCurrentUrl && !_proxyAttemptedForCurrentUrl) {
        final retried = await _trySingleProxyRetry();
        if (retried) return;
      }
      await _switchToFallbackMediaKit(forceProxy: _forceProxyForCurrentUrl);
    }
  }

  void _videoListener() {
    if (!mounted || _useFallbackPlayer) return;
    final c = _controller;
    if (c != null && c.value.hasError && !_handlingPrimaryError) {
      _handlingPrimaryError = true;
      debugPrint('🔥 VIDEO PLAYER RUNTIME ERROR: ${c.value.errorDescription}');
      unawaited(() async {
        try {
          if (!_forceProxyForCurrentUrl && !_proxyAttemptedForCurrentUrl) {
            final retried = await _trySingleProxyRetry();
            if (retried) return;
          }
          await _switchToFallbackMediaKit(forceProxy: _forceProxyForCurrentUrl);
        } finally {
          _handlingPrimaryError = false;
        }
      }());
      return;
    }
    if (_hasPrimaryVideoSize()) _fallbackTimer?.cancel();
    setState(() {});
    _triggerAutoNextIfNeeded();
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _autoNextTimer?.cancel();
    _controlsHideTimer?.cancel();
    _playerFocusNode.dispose();
    if (!_isUserVip) {
      unawaited(_dohProxy.stop());
      super.dispose();
      return;
    }

    if (!kIsWeb) WakelockPlus.disable();
    if (_isInitialized) _saveCurrentHistory(trimAfterSave: true);

    final oldController = _controller;
    _controller = null;
    if (oldController != null && _primaryListenerAttached) {
      oldController.removeListener(_videoListener);
      _primaryListenerAttached = false;
    }

    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    oldController?.dispose();
    _fallbackPlayer.dispose();
    unawaited(_dohProxy.stop());
    super.dispose();
  }

  Future<void> _handleVerticalDragUpdate(
      DragUpdateDetails details, double screenWidth) async {
    if (widget.isShortMode || details.localPosition.dx < screenWidth / 2) {
      return;
    }
    _resetControlsHideTimer();
    setState(() => _isAdjusting = true);
    final newVolume =
        (_currentVolume + (-details.delta.dy / 300)).clamp(0.0, 1.0);
    _currentVolume = newVolume;

    if (_useFallbackPlayer) {
      await _fallbackPlayer.setVolume(newVolume);
    } else {
      await _controller?.setVolume(newVolume);
    }

    if (mounted) setState(() => _adjustValue = newVolume);
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    if (widget.isShortMode) return;
    _resetControlsHideTimer();
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _isAdjusting = false);
    });
  }

  Widget _buildVideoSurface() {
    if (_useFallbackPlayer) {
      return SizedBox.expand(
          child: _fallbackPlayer.buildView(fit: _currentFit));
    }
    final c = _controller;
    if (c == null) return const SizedBox.shrink();

    return SizedBox.expand(
      child: FittedBox(
        fit: _currentFit,
        child: SizedBox(
          width: c.value.size.width > 0 ? c.value.size.width : 16,
          height: c.value.size.height > 0 ? c.value.size.height : 9,
          child: VideoPlayer(c),
        ),
      ),
    );
  }

  Widget _buildProxyDiagBanner() {
    final msg = _proxyDiagError;
    if (msg == null || msg.isEmpty) return const SizedBox.shrink();

    return Positioned(
      left: 12,
      right: 12,
      bottom: 16,
      child: Material(
        color: Colors.black.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.7)),
          ),
          child: Row(
            children: [
              const Icon(Icons.bug_report_outlined,
                  color: Colors.redAccent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Proxy: $msg',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.refresh, color: Colors.white70, size: 18),
                onPressed: () {
                  _proxyAttemptedForCurrentUrl = false;
                  _forceProxyForCurrentUrl = false;
                  setState(() {
                    _proxyDiagError = null;
                    _useFallbackPlayer = false;
                    _isInitialized = false;
                  });
                  unawaited(_initVideoPlayer());
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                onPressed: () => setState(() => _proxyDiagError = null),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingVip) {
      return VideoVipGateView(onBack: () => Navigator.pop(context));
    }
    if (!_isUserVip) {
      return VideoLockedScreen(
        title: _activeTitle,
        onBack: () => Navigator.pop(context),
        onUpgrade: _showVipModal,
      );
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final nextLabel =
        (_hasMultipleEpisodes && _activeEpisodeIndex + 1 < _episodesList.length)
            ? _episodeLabelAt(_activeEpisodeIndex + 1)
            : 'ตอนถัดไป';

    return Scaffold(
      backgroundColor: Colors.black,
      body: VideoKeyboardHandler(
        focusNode: _playerFocusNode,
        onSelectOrPlayPause: () {
          _toggleControlsFromTap();
          _togglePlayPause();
        },
        onArrowLeft: () {
          if (_isInitialized) {
            _seekToPosition(_currentPosition - const Duration(seconds: 10));
          }
        },
        onArrowRight: () {
          if (_isInitialized) {
            _seekToPosition(_currentPosition + const Duration(seconds: 10));
          }
        },
        child: Center(
          child: _isInitialized
              ? GestureDetector(
                  onTap: _toggleControlsFromTap,
                  onVerticalDragUpdate: widget.isShortMode
                      ? null
                      : (details) =>
                          _handleVerticalDragUpdate(details, screenWidth),
                  onVerticalDragEnd:
                      widget.isShortMode ? null : _handleVerticalDragEnd,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      _buildVideoSurface(),
                      if (!widget.isShortMode && _isAdjusting)
                        VideoVolumeIndicator(
                          title: 'ระดับเสียง',
                          value: _adjustValue,
                        ),
                      if (_showControls) ...[
                        VideoControlsOverlay(
                          title: _activeTitle,
                          isPlaying: _isPlaying,
                          position: _currentPosition,
                          duration: _totalDuration,
                          onBackPressed: () => Navigator.pop(context),
                          onPreviousPressed: _hasPreviousEpisode
                              ? _handlePreviousEpisode
                              : null,
                          onPlayPauseToggle: _togglePlayPause,
                          onRewind10: () => _seekToPosition(
                              _currentPosition - const Duration(seconds: 10)),
                          onForward10: () => _seekToPosition(
                              _currentPosition + const Duration(seconds: 10)),
                          onNextPressed:
                              _hasNextEpisode ? _handleNextEpisode : null,
                          onSeekChanged: (v) => _seekToPosition(
                              Duration(milliseconds: v.toInt())),
                          onCycleFitMode: _cycleFitMode,
                          onToggleFullScreen: _toggleFullScreen,
                          isFullScreen: _isFullScreen,
                        ),
                        if (_hasMultipleEpisodes)
                          VideoEpisodeBadgeButton(
                            currentIndex: _activeEpisodeIndex,
                            totalEpisodes: _episodesList.length,
                            onPressed: _openEpisodePickerSheet,
                          ),
                      ],
                      if (_autoNextSecondsLeft != null && _hasNextEpisode)
                        VideoAutoNextBanner(
                          nextEpisodeLabel: nextLabel,
                          secondsLeft: _autoNextSecondsLeft!,
                          onCancel: () =>
                              _cancelAutoNextCountdown(markCancelled: true),
                          onPlayNow: _handleNextEpisode,
                        ),
                      _buildProxyDiagBanner(),
                    ],
                  ),
                )
              : VideoLoadingView(movieTitle: _activeTitle),
        ),
      ),
    );
  }
}
