// lib/widgets/highlight_dialog.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../app_theme.dart';
import '../models.dart';

class _PlayableStreamSpec {
  final String url;
  final String referer;
  final String userAgent;

  const _PlayableStreamSpec({
    required this.url,
    required this.referer,
    required this.userAgent,
  });

  bool get isValid => url.trim().isNotEmpty;

  Map<String, String> toHttpHeaders() {
    final headers = <String, String>{};
    if (referer.trim().isNotEmpty) {
      headers['Referer'] = referer.trim();
    }
    if (userAgent.trim().isNotEmpty) {
      headers['User-Agent'] = userAgent.trim();
    }
    return headers;
  }
}

class StartupHighlightDialog {
  static final Random _random = Random();

  static bool _isExcludedCategoryKey(String categoryKey) {
    final normalized = categoryKey.toLowerCase();
    return normalized.contains('18+') ||
        normalized.contains('ผู้ใหญ่') ||
        normalized.contains('จอตั้ง');
  }

  static _PlayableStreamSpec _extractPlayableSpec(dynamic item) {
    if (item is Station) {
      return _PlayableStreamSpec(
        url: item.url.trim(),
        referer: item.referer.trim(),
        userAgent: item.userAgent.trim(),
      );
    }

    if (item is SeriesGroup && item.stations.isNotEmpty) {
      Station? chosenStation;
      for (final s in item.stations) {
        if (s.url.trim().isNotEmpty) {
          chosenStation = s;
          break;
        }
      }

      if (chosenStation != null) {
        String ref = chosenStation.referer.trim();
        String ua = chosenStation.userAgent.trim();

        if (ref.isEmpty) {
          for (final s in item.stations) {
            if (s.referer.trim().isNotEmpty) {
              ref = s.referer.trim();
              break;
            }
          }
        }

        if (ua.isEmpty) {
          for (final s in item.stations) {
            if (s.userAgent.trim().isNotEmpty) {
              ua = s.userAgent.trim();
              break;
            }
          }
        }

        return _PlayableStreamSpec(
          url: chosenStation.url.trim(),
          referer: ref,
          userAgent: ua,
        );
      }
    }

    if (item is Map) {
      final url = (item['url'] ?? item['stream_url'] ?? item['video_url'] ?? '')
          .toString()
          .trim();
      final referer = (item['referer'] ?? item['Referer'] ?? item['ref'] ?? '')
          .toString()
          .trim();
      final userAgent =
          (item['user-agent'] ?? item['User-Agent'] ?? item['userAgent'] ?? '')
              .toString()
              .trim();
      return _PlayableStreamSpec(
        url: url,
        referer: referer,
        userAgent: userAgent,
      );
    }

    return const _PlayableStreamSpec(url: '', referer: '', userAgent: '');
  }

  static bool _hasPlayableStation(dynamic item) {
    return _extractPlayableSpec(item).isValid;
  }

  static List<MapEntry<String, dynamic>> _getSafeCandidates(
    Map<String, List<dynamic>> rawData, {
    dynamic excludeItem,
  }) {
    final candidates = <MapEntry<String, dynamic>>[];

    rawData.forEach((categoryKey, items) {
      if (_isExcludedCategoryKey(categoryKey)) return;

      for (final item in items) {
        if (item == null) continue;
        if (excludeItem != null && identical(item, excludeItem)) continue;
        if (!_hasPlayableStation(item)) continue;
        candidates.add(MapEntry(categoryKey, item));
      }
    });

    if (candidates.isEmpty && excludeItem != null) {
      rawData.forEach((categoryKey, items) {
        if (_isExcludedCategoryKey(categoryKey)) return;
        for (final item in items) {
          if (item != null && _hasPlayableStation(item)) {
            candidates.add(MapEntry(categoryKey, item));
          }
        }
      });
    }

    return candidates;
  }

  static MapEntry<String, dynamic>? _pickRandomSafe(
    Map<String, List<dynamic>> rawData, {
    dynamic excludeItem,
  }) {
    final candidates = _getSafeCandidates(rawData, excludeItem: excludeItem);
    if (candidates.isEmpty) return null;
    return candidates[_random.nextInt(candidates.length)];
  }

  // ข้ามช่วงอินโทรไปสุ่มช่วงที่เริ่มเข้าเนื้อหา (ประมาณ 15-45 วิ หรือ 10%-20% ของความยาวตอน)
  static Duration _pickRandomSeekPosition(Duration totalDuration) {
    final totalMs = totalDuration.inMilliseconds;
    if (totalMs <= 30000) {
      return Duration.zero;
    }

    final startMs = min(15000, (totalMs * 0.10).round());
    final endMs = min(45000, (totalMs * 0.20).round());
    if (endMs <= startMs) {
      return Duration(milliseconds: startMs);
    }

    final randomMs = startMs + _random.nextInt(endMs - startMs + 1);
    return Duration(milliseconds: randomMs);
  }

  static int _pickRandomPreviewSeconds() {
    const minSeconds = 20;
    const maxSeconds = 50;
    return minSeconds + _random.nextInt(maxSeconds - minSeconds + 1);
  }

  static String _extractTitle(dynamic item) {
    if (item == null) return 'แนะนำเรื่องน่าดู';
    if (item is SeriesGroup) {
      if (item.groupName.trim().isNotEmpty) {
        return item.groupName.trim();
      }
    }
    if (item is Station) {
      if (item.name.trim().isNotEmpty) {
        return item.name.trim();
      }
    }
    if (item is Map) {
      return (item['title'] ?? item['name'] ?? 'แนะนำเรื่องน่าดู').toString();
    }
    try {
      final dynamic title = (item as dynamic).title;
      if (title != null && title.toString().trim().isNotEmpty) {
        return title.toString();
      }
    } catch (_) {}
    try {
      final dynamic name = (item as dynamic).name;
      if (name != null && name.toString().trim().isNotEmpty) {
        return name.toString();
      }
    } catch (_) {}
    return 'แนะนำเรื่องน่าดู';
  }

  static String _extractImage(dynamic item) {
    if (item == null) return '';
    if (item is SeriesGroup) {
      if (item.groupImage.trim().isNotEmpty) {
        return item.groupImage.trim();
      }
      if (item.stations.isNotEmpty) {
        return _extractImage(item.stations.first);
      }
    }
    if (item is Station) {
      if (item.image.trim().isNotEmpty) {
        return item.image.trim();
      }
    }
    if (item is Map) {
      return (item['image'] ??
              item['poster'] ??
              item['img'] ??
              item['thumbnail'] ??
              '')
          .toString()
          .trim();
    }
    for (final getter in <String Function(dynamic)>[
      (d) => d.image,
      (d) => d.poster,
      (d) => d.img,
      (d) => d.thumbnail,
    ]) {
      try {
        final val = getter(item);
        if (val != null && val.toString().trim().isNotEmpty) {
          return val.toString().trim();
        }
      } catch (_) {}
    }
    return '';
  }

  static Future<void> show({
    required BuildContext context,
    required Map<String, List<dynamic>> rawData,
    required AppThemeOption theme,
    required void Function(String categoryKey, dynamic item) onWatchNow,
    VoidCallback? onOpen,
    VoidCallback? onClose,
  }) async {
    final initialPick = _pickRandomSafe(rawData);
    if (initialPick == null || !context.mounted) return;

    onOpen?.call();

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.72),
        builder: (dialogContext) {
          return _HighlightDialogBody(
            initialPick: initialPick,
            rawData: rawData,
            theme: theme,
            onWatchNow: (categoryKey, item) {
              if (Navigator.of(dialogContext).canPop()) {
                Navigator.of(dialogContext).pop();
              }
              onWatchNow(categoryKey, item);
            },
            onEnterHome: () {
              if (Navigator.of(dialogContext).canPop()) {
                Navigator.of(dialogContext).pop();
              }
            },
          );
        },
      );
    } finally {
      onClose?.call();
    }
  }
}

class _HighlightDialogBody extends StatefulWidget {
  final MapEntry<String, dynamic> initialPick;
  final Map<String, List<dynamic>> rawData;
  final AppThemeOption theme;
  final void Function(String categoryKey, dynamic item) onWatchNow;
  final VoidCallback onEnterHome;

  const _HighlightDialogBody({
    required this.initialPick,
    required this.rawData,
    required this.theme,
    required this.onWatchNow,
    required this.onEnterHome,
  });

  @override
  State<_HighlightDialogBody> createState() => _HighlightDialogBodyState();
}

class _HighlightDialogBodyState extends State<_HighlightDialogBody>
    with WidgetsBindingObserver {
  late MapEntry<String, dynamic> _currentPick;
  VideoPlayerController? _videoController;
  Timer? _countdownTimer;

  final ValueNotifier<int> _remainingSecondsNotifier = ValueNotifier<int>(0);
  final ValueNotifier<bool> _mutedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _pausedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _hasCountdownNotifier = ValueNotifier<bool>(false);

  int _previewRequestId = 0;
  int _currentCycleTotalSeconds = 0;
  bool _isVideoReady = false;
  bool _hasVideoError = false;
  bool _isClosing = false;
  bool _isDisposing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentPick = widget.initialPick;
    _initPreviewForItem(_currentPick.value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _cancelCountdownTimer();
      final controller = _videoController;
      if (controller != null) {
        unawaited(controller.setVolume(0.0));
        unawaited(controller.pause());
      }
    } else if (state == AppLifecycleState.resumed &&
        !_isClosing &&
        !_isDisposing &&
        mounted) {
      final controller = _videoController;
      if (controller != null && _isVideoReady && !_hasVideoError) {
        unawaited(controller.setVolume(_mutedNotifier.value ? 0.0 : 1.0));
        unawaited(controller.play());
      }
      if (!_pausedNotifier.value && _remainingSecondsNotifier.value > 0) {
        _runCountdownTicker();
      }
    }
  }

  Future<void> _disposeControllerSafely(
      VideoPlayerController? controller) async {
    if (controller == null) return;
    try {
      await controller.setVolume(0.0);
    } catch (_) {}
    try {
      await controller.pause();
    } catch (_) {}
    try {
      await controller.dispose();
    } catch (_) {}
  }

  void _stopPreviewImmediately() {
    _previewRequestId++;
    _cancelCountdownTimer();
    final controller = _videoController;
    _videoController = null;
    if (controller != null) {
      unawaited(_disposeControllerSafely(controller));
    }
  }

  void _handleWatchNowPressed(String categoryKey, dynamic item) {
    if (_isClosing || _isDisposing) return;
    _isClosing = true;
    _stopPreviewImmediately();
    widget.onWatchNow(categoryKey, item);
  }

  void _handleEnterHomePressed() {
    if (_isClosing || _isDisposing) return;
    _isClosing = true;
    _stopPreviewImmediately();
    widget.onEnterHome();
  }

  void _cancelCountdownTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  void _resetCountdownState() {
    _cancelCountdownTimer();
    _currentCycleTotalSeconds = 0;
    if (!_isDisposing) {
      _remainingSecondsNotifier.value = 0;
      _hasCountdownNotifier.value = false;
    }
  }

  void _runCountdownTicker() {
    _cancelCountdownTimer();
    if (_isClosing ||
        _isDisposing ||
        !mounted ||
        _pausedNotifier.value ||
        _remainingSecondsNotifier.value <= 0) {
      return;
    }

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isClosing || _isDisposing || !mounted) {
        timer.cancel();
        return;
      }

      final nextSec = _remainingSecondsNotifier.value - 1;
      if (nextSec <= 0) {
        timer.cancel();
        _remainingSecondsNotifier.value = 0;
        _pickNextItem(isAutoRotate: true);
      } else {
        _remainingSecondsNotifier.value = nextSec;
      }
    });
  }

  void _startCountdown() {
    _cancelCountdownTimer();
    if (_isClosing || _isDisposing || !mounted) return;

    final totalSeconds = StartupHighlightDialog._pickRandomPreviewSeconds();
    _currentCycleTotalSeconds = totalSeconds;
    _remainingSecondsNotifier.value = totalSeconds;
    _hasCountdownNotifier.value = true;

    if (!_pausedNotifier.value) {
      _runCountdownTicker();
    }
  }

  void _toggleAutoRotatePause() {
    if (_currentCycleTotalSeconds <= 0 || _isClosing || _isDisposing) return;

    if (!_pausedNotifier.value) {
      _cancelCountdownTimer();
      _pausedNotifier.value = true;
    } else {
      if (_remainingSecondsNotifier.value <= 0) {
        final totalSeconds = StartupHighlightDialog._pickRandomPreviewSeconds();
        _currentCycleTotalSeconds = totalSeconds;
        _remainingSecondsNotifier.value = totalSeconds;
        _hasCountdownNotifier.value = true;
      }
      _pausedNotifier.value = false;
      _runCountdownTicker();
    }
  }

  Future<void> _waitForFirstFrameAfterSeek(
    VideoPlayerController controller,
    Duration targetPosition,
    int requestId,
  ) async {
    final deadline = DateTime.now().add(const Duration(milliseconds: 1600));
    final minAdvance = targetPosition > Duration.zero
        ? targetPosition + const Duration(milliseconds: 260)
        : const Duration(milliseconds: 220);

    int stableFrames = 0;

    while (DateTime.now().isBefore(deadline)) {
      if (_isClosing ||
          _isDisposing ||
          !mounted ||
          requestId != _previewRequestId) {
        return;
      }

      final value = controller.value;
      if (value.hasError) return;

      final progressed = value.position >= minAdvance;
      if (!value.isBuffering && progressed) {
        stableFrames++;
        if (stableFrames >= 2) {
          return;
        }
      } else {
        stableFrames = 0;
      }

      await Future.delayed(const Duration(milliseconds: 70));
    }
  }

  Future<void> _initPreviewForItem(dynamic item) async {
    _resetCountdownState();
    final requestId = ++_previewRequestId;

    final oldController = _videoController;
    _videoController = null;
    if (!_isClosing && !_isDisposing && mounted) {
      setState(() {
        _isVideoReady = false;
        _hasVideoError = false;
      });
    }
    await _disposeControllerSafely(oldController);

    if (_isClosing ||
        _isDisposing ||
        !mounted ||
        requestId != _previewRequestId) {
      return;
    }

    final spec = StartupHighlightDialog._extractPlayableSpec(item);
    if (!spec.isValid) {
      if (!_isClosing &&
          !_isDisposing &&
          mounted &&
          requestId == _previewRequestId) {
        setState(() {
          _hasVideoError = true;
        });
        _startCountdown();
      }
      return;
    }

    VideoPlayerController? controller;
    try {
      final headers = spec.toHttpHeaders();
      controller = headers.isEmpty
          ? VideoPlayerController.networkUrl(Uri.parse(spec.url))
          : VideoPlayerController.networkUrl(
              Uri.parse(spec.url),
              httpHeaders: headers,
            );
      await controller.initialize();
      if (_isClosing ||
          _isDisposing ||
          !mounted ||
          requestId != _previewRequestId) {
        await _disposeControllerSafely(controller);
        return;
      }

      await controller.setLooping(true);
      await controller.setVolume(_mutedNotifier.value ? 0.0 : 1.0);

      final seekPosition = StartupHighlightDialog._pickRandomSeekPosition(
        controller.value.duration,
      );
      if (seekPosition > Duration.zero) {
        await controller.seekTo(seekPosition);
      }

      if (_isClosing ||
          _isDisposing ||
          !mounted ||
          requestId != _previewRequestId) {
        await _disposeControllerSafely(controller);
        return;
      }

      await controller.play();
      await _waitForFirstFrameAfterSeek(controller, seekPosition, requestId);

      if (_isClosing ||
          _isDisposing ||
          !mounted ||
          requestId != _previewRequestId) {
        await _disposeControllerSafely(controller);
        return;
      }

      _videoController = controller;
      setState(() {
        _isVideoReady = true;
        _hasVideoError = false;
      });
      _startCountdown();
    } catch (_) {
      await _disposeControllerSafely(controller);
      if (!_isClosing &&
          !_isDisposing &&
          mounted &&
          requestId == _previewRequestId) {
        setState(() {
          _isVideoReady = false;
          _hasVideoError = true;
        });
        _startCountdown();
      }
    }
  }

  Future<void> _toggleMute() async {
    if (_isClosing || _isDisposing) return;
    final nextMuted = !_mutedNotifier.value;
    _mutedNotifier.value = nextMuted;
    try {
      await _videoController?.setVolume(nextMuted ? 0.0 : 1.0);
    } catch (_) {}
  }

  void _pickNextItem({required bool isAutoRotate}) {
    if (_isClosing || _isDisposing) return;
    _resetCountdownState();
    final nextPick = StartupHighlightDialog._pickRandomSafe(
      widget.rawData,
      excludeItem: _currentPick.value,
    );
    if (nextPick == null) {
      if (isAutoRotate && mounted) {
        _startCountdown();
      }
      return;
    }
    setState(() {
      _currentPick = nextPick;
    });
    _initPreviewForItem(nextPick.value);
  }

  @override
  void dispose() {
    _isClosing = true;
    _isDisposing = true;
    _previewRequestId++;
    WidgetsBinding.instance.removeObserver(this);
    _cancelCountdownTimer();
    _remainingSecondsNotifier.dispose();
    _mutedNotifier.dispose();
    _pausedNotifier.dispose();
    _hasCountdownNotifier.dispose();
    final activeController = _videoController;
    _videoController = null;
    unawaited(_disposeControllerSafely(activeController));
    super.dispose();
  }

  Widget _buildFallbackCover(String imageUrl) {
    if (imageUrl.isNotEmpty) {
      return Image.network(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildEmptyIconCover(),
      );
    }
    return _buildEmptyIconCover();
  }

  Widget _buildEmptyIconCover() {
    return Container(
      color: widget.theme.backgroundColor,
      alignment: Alignment.center,
      child: Icon(
        Icons.movie_filter_outlined,
        size: 48,
        color: widget.theme.accentColor.withValues(alpha: 0.8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final categoryKey = _currentPick.key;
    final item = _currentPick.value;
    final title = StartupHighlightDialog._extractTitle(item);
    final imageUrl = StartupHighlightDialog._extractImage(item);
    final videoSize = _videoController?.value.size;
    final videoWidth =
        (videoSize != null && videoSize.width > 0) ? videoSize.width : 16.0;
    final videoHeight =
        (videoSize != null && videoSize.height > 0) ? videoSize.height : 9.0;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: theme.accentColor.withValues(alpha: 0.45),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(19),
              ),
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: (_isVideoReady &&
                            !_hasVideoError &&
                            _videoController != null)
                        ? RepaintBoundary(
                            child: FittedBox(
                              fit: BoxFit.cover,
                              clipBehavior: Clip.hardEdge,
                              child: SizedBox(
                                width: videoWidth,
                                height: videoHeight,
                                child: VideoPlayer(_videoController!),
                              ),
                            ),
                          )
                        : _buildFallbackCover(imageUrl),
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD92B2B),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 7,
                            color: Colors.white,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'HIGHLIGHT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isVideoReady && !_hasVideoError) ...[
                          ValueListenableBuilder<bool>(
                            valueListenable: _mutedNotifier,
                            builder: (context, isMuted, _) {
                              return InkWell(
                                onTap: _toggleMute,
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    isMuted
                                        ? Icons.volume_off_rounded
                                        : Icons.volume_up_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                        ],
                        ValueListenableBuilder<bool>(
                          valueListenable: _hasCountdownNotifier,
                          builder: (context, hasCountdown, _) {
                            if (!hasCountdown) {
                              return const SizedBox.shrink();
                            }
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ValueListenableBuilder<bool>(
                                  valueListenable: _pausedNotifier,
                                  builder: (context, isPaused, _) {
                                    return ValueListenableBuilder<int>(
                                      valueListenable: _remainingSecondsNotifier,
                                      builder: (context, remaining, _) {
                                        if (remaining <= 0) {
                                          return const SizedBox.shrink();
                                        }
                                        return Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black
                                                .withValues(alpha: 0.72),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: isPaused
                                                  ? Colors.white54
                                                  : Colors.amber
                                                      .withValues(alpha: 0.65),
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Text(
                                            isPaused
                                                ? 'พัก $remainingวิ'
                                                : 'ถัดไป $remainingวิ',
                                            style: TextStyle(
                                              color: isPaused
                                                  ? Colors.white70
                                                  : Colors.amber,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.bold,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                                const SizedBox(width: 4),
                                ValueListenableBuilder<bool>(
                                  valueListenable: _pausedNotifier,
                                  builder: (context, isPaused, _) {
                                    return InkWell(
                                      onTap: _toggleAutoRotatePause,
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.65),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          isPaused
                                              ? Icons.play_arrow_rounded
                                              : Icons.pause_rounded,
                                          size: 16,
                                          color: Colors.amber,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 6),
                              ],
                            );
                          },
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            categoryKey,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: theme.textColor,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickNextItem(isAutoRotate: false),
                          icon: Icon(
                            Icons.casino_outlined,
                            size: 18,
                            color: theme.textColor,
                          ),
                          label: Text(
                            'สุ่มใหม่',
                            style: TextStyle(
                              color: theme.textColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            side: BorderSide(
                              color: theme.subtitleColor.withValues(alpha: 0.4),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              _handleWatchNowPressed(categoryKey, item),
                          icon: const Icon(
                            Icons.play_arrow_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'ดูเรื่องนี้',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.accentColor,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 44,
                    child: ElevatedButton(
                      onPressed: _handleEnterHomePressed,
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            theme.backgroundColor.withValues(alpha: 0.65),
                        foregroundColor: Colors.amber,
                        elevation: 0,
                        side: const BorderSide(
                          color: Colors.amber,
                          width: 1.3,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'เข้าสู่หน้าหลัก',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
