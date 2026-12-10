// lib/widgets/video_vip_gate_view.dart
import 'package:flutter/material.dart';

class VideoVipGateView extends StatelessWidget {
  final VoidCallback onBack;

  const VideoVipGateView({
    super.key,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: onBack,
        ),
      ),
      body: const Center(
        child: CircularProgressIndicator(color: Colors.amber),
      ),
    );
  }
}
