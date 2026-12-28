// lib/wavy_title.dart
import 'dart:math';
import 'package:flutter/material.dart';

class WavyAppBarTitle extends StatefulWidget {
  final String title;
  const WavyAppBarTitle({super.key, required this.title});

  @override
  State<WavyAppBarTitle> createState() => _WavyAppBarTitleState();
}

class _WavyAppBarTitleState extends State<WavyAppBarTitle>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(widget.title.length, (index) {
              final sineValue = sin(
                (_controller.value * 2 * pi) + (index * 0.4),
              );
              return Transform.translate(
                offset: Offset(0, sineValue * 3),
                child: Text(
                  widget.title[index],
                  style: const TextStyle(
                    color: Color(0xFFC6F6D5),
                    fontWeight: FontWeight.w900,
                    fontSize: 19,
                    shadows: [
                      Shadow(color: Color(0xFF166534), blurRadius: 2),
                      Shadow(color: Color(0xFF059669), blurRadius: 4),
                      Shadow(color: Color(0xFF0F5137), blurRadius: 6),
                    ],
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
