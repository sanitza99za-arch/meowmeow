import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class VideoKeyboardHandler extends StatelessWidget {
  final FocusNode focusNode;
  final Widget child;
  final VoidCallback onSelectOrPlayPause;
  final VoidCallback onArrowLeft;
  final VoidCallback onArrowRight;

  const VideoKeyboardHandler({
    super.key,
    required this.focusNode,
    required this.child,
    required this.onSelectOrPlayPause,
    required this.onArrowLeft,
    required this.onArrowRight,
  });

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: focusNode,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.select ||
              event.logicalKey == LogicalKeyboardKey.space ||
              event.logicalKey == LogicalKeyboardKey.mediaPlayPause) {
            onSelectOrPlayPause();
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
            onArrowLeft();
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
            onArrowRight();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}
