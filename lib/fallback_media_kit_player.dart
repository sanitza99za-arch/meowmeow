import 'dart:async';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class FallbackMediaKitPlayer {
  Player? _player;
  VideoController? _videoController;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  bool get isReady => _player != null && _videoController != null;
  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration get duration => _duration;

  Future<void> start({
    required String url,
    Map<String, String>? headers,
    Duration? startPosition,
    required VoidCallback onStateChanged,
  }) async {
    await dispose();

    final player = Player();
    final controller = VideoController(player);

    _playingSub = player.stream.playing.listen((playing) {
      _isPlaying = playing;
      onStateChanged();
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

    _player = player;
    _videoController = controller;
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
    await _posSub?.cancel();
    await _durSub?.cancel();
    _playingSub = null;
    _posSub = null;
    _durSub = null;

    final oldPlayer = _player;
    _player = null;
    _videoController = null;
    await oldPlayer?.dispose();
  }
}
