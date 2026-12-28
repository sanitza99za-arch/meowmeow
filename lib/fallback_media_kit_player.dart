import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class FallbackMediaKitPlayer {
  Player? _player;
  VideoController? _videoController;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _bufferingSub;
  StreamSubscription<String>? _errorSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  bool _isPlaying = false;
  bool _isBuffering = false;
  String? _lastError;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  bool get isReady => _player != null && _videoController != null;
  bool get isPlaying => _isPlaying;
  bool get isBuffering => _isBuffering;
  String? get lastError => _lastError;
  Duration get position => _position;
  Duration get duration => _duration;

  bool get looksLikeNetworkOrDnsError {
    final err = (_lastError ?? '').toLowerCase();
    return err.contains('resolve') ||
        err.contains('dns') ||
        err.contains('name or service not known') ||
        err.contains('network') ||
        err.contains('tls') ||
        err.contains('ssl') ||
        err.contains('certificate') ||
        err.contains('timed out') ||
        err.contains('host');
  }

  Future<void> _configureMpvProperties(Player player) async {
    if (kIsWeb) return;
    final platformPlayer = player.platform;
    if (platformPlayer is NativePlayer) {
      try {
        final dynamic native = platformPlayer;
        await native.setProperty('video-sync', 'audio');
        await native.setProperty('demuxer-readahead-secs', '15');
        await native.setProperty('cache', 'yes');
        await native.setProperty('cache-secs', '15');
        await native.setProperty('demuxer-max-bytes', '67108864');
        await native.setProperty('hwdec', 'no');
      } catch (e) {
        debugPrint('FallbackMediaKitPlayer mpv property warning: $e');
      }
    }
  }

  Future<void> start({
    required String url,
    Map<String, String>? headers,
    Duration? startPosition,
    required VoidCallback onStateChanged,
  }) async {
    await dispose();

    final player = Player(
      configuration: const PlayerConfiguration(
        osc: false,
        bufferSize: 32 * 1024 * 1024,
      ),
    );
    await _configureMpvProperties(player);

    final controller = VideoController(player);

    _player = player;
    _videoController = controller;
    _lastError = null;
    _isBuffering = true;

    _playingSub = player.stream.playing.listen((playing) {
      _isPlaying = playing;
      onStateChanged();
    });
    _bufferingSub = player.stream.buffering.listen((buffering) {
      _isBuffering = buffering;
      onStateChanged();
    });
    _errorSub = player.stream.error.listen((err) {
      if (err.trim().isNotEmpty) {
        _lastError = err;
        debugPrint('FallbackMediaKitPlayer error: $err');
        onStateChanged();
      }
    });
    _posSub = player.stream.position.listen((pos) {
      _position = pos;
      onStateChanged();
    });
    _durSub = player.stream.duration.listen((dur) {
      _duration = dur;
      onStateChanged();
    });

    await player.open(
      Media(
        url,
        httpHeaders: headers ?? const <String, String>{},
      ),
      play: true,
    );

    if (startPosition != null && startPosition > Duration.zero) {
      await player.seek(startPosition);
    }

    onStateChanged();
  }

  Future<void> togglePlayPause() async {
    await _player?.playOrPause();
  }

  Future<void> seekTo(Duration position) async {
    final safePos = position < Duration.zero ? Duration.zero : position;
    await _player?.seek(safePos);
  }

  Future<void> setVolume(double volume01) async {
    final vol = (volume01.clamp(0.0, 1.0)) * 100.0;
    await _player?.setVolume(vol);
  }

  Widget buildView({BoxFit fit = BoxFit.contain}) {
    final controller = _videoController;
    if (controller == null) {
      return const SizedBox.shrink();
    }
    return Video(
      controller: controller,
      fit: fit,
      controls: NoVideoControls,
    );
  }

  Future<void> dispose() async {
    await _playingSub?.cancel();
    await _bufferingSub?.cancel();
    await _errorSub?.cancel();
    await _posSub?.cancel();
    await _durSub?.cancel();
    _playingSub = null;
    _bufferingSub = null;
    _errorSub = null;
    _posSub = null;
    _durSub = null;

    final oldPlayer = _player;
    _player = null;
    _videoController = null;
    await oldPlayer?.dispose();
  }
}
