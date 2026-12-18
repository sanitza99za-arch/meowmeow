import 'package:flutter/material.dart';

class VideoVolumeIndicator extends StatelessWidget {
  final String title;
  final double value;

  const VideoVolumeIndicator({
    super.key,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black87,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(
                color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.volume_up, color: Colors.redAccent, size: 20),
              const SizedBox(width: 10),
              SizedBox(
                width: 100,
                child: LinearProgressIndicator(
                  value: value,
                  backgroundColor: Colors.grey,
                  color: Colors.redAccent,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${(value * 100).toInt()}%',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
