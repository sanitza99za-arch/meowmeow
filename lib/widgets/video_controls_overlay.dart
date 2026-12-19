import 'package:flutter/material.dart';

class VideoControlsOverlay extends StatelessWidget {
  final String title;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final VoidCallback onBackPressed;
  final VoidCallback? onPreviousPressed;
  final VoidCallback onPlayPauseToggle;
  final VoidCallback onRewind10;
  final VoidCallback onForward10;
  final VoidCallback? onNextPressed;
  final ValueChanged<double> onSeekChanged;
  final VoidCallback onCycleFitMode;
  final VoidCallback onToggleFullScreen;
  final bool isFullScreen;

  const VideoControlsOverlay({
    super.key,
    required this.title,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.onBackPressed,
    this.onPreviousPressed,
    required this.onPlayPauseToggle,
    required this.onRewind10,
    required this.onForward10,
    this.onNextPressed,
    required this.onSeekChanged,
    required this.onCycleFitMode,
    required this.onToggleFullScreen,
    required this.isFullScreen,
  });

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(d.inMinutes.remainder(60));
    final seconds = twoDigits(d.inSeconds.remainder(60));
    return d.inHours > 0
        ? '${twoDigits(d.inHours)}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final double maxDurationMs =
        duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
    final double currentPositionMs =
        position.inMilliseconds.toDouble().clamp(0.0, maxDurationMs);

    return Container(
      color: Colors.black45,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          AppBar(
            backgroundColor: Colors.transparent,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: onBackPressed,
            ),
            title: Text(title,
                style: const TextStyle(color: Colors.white, fontSize: 16)),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (onPreviousPressed != null) ...[
                IconButton(
                  icon: const Icon(Icons.skip_previous,
                      color: Colors.white, size: 40),
                  tooltip: 'ตอนก่อนหน้า',
                  onPressed: onPreviousPressed,
                ),
                const SizedBox(width: 15),
              ],
              IconButton(
                icon:
                    const Icon(Icons.replay_10, color: Colors.white, size: 40),
                onPressed: onRewind10,
              ),
              const SizedBox(width: 20),
              FloatingActionButton(
                backgroundColor: Colors.redAccent,
                onPressed: onPlayPauseToggle,
                child: Icon(isPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white, size: 30),
              ),
              const SizedBox(width: 20),
              IconButton(
                icon:
                    const Icon(Icons.forward_10, color: Colors.white, size: 40),
                onPressed: onForward10,
              ),
              if (onNextPressed != null) ...[
                const SizedBox(width: 15),
                IconButton(
                  icon: const Icon(Icons.skip_next,
                      color: Colors.white, size: 40),
                  tooltip: 'ตอนถัดไป',
                  onPressed: onNextPressed,
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Text(_formatDuration(position),
                    style: const TextStyle(color: Colors.white)),
                Expanded(
                  child: Slider(
                    value: currentPositionMs,
                    min: 0,
                    max: maxDurationMs,
                    activeColor: Colors.redAccent,
                    onChanged: onSeekChanged,
                  ),
                ),
                Text(_formatDuration(duration),
                    style: const TextStyle(color: Colors.white)),
                IconButton(
                  icon: const Icon(Icons.aspect_ratio, color: Colors.white),
                  tooltip: 'เปลี่ยนสัดส่วนภาพ',
                  onPressed: onCycleFitMode,
                ),
                IconButton(
                  icon: Icon(
                      isFullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
                      color: Colors.white),
                  onPressed: onToggleFullScreen,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
