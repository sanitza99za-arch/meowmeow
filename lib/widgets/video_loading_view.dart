import 'package:flutter/material.dart';

class VideoLoadingView extends StatelessWidget {
  final String? movieTitle;

  const VideoLoadingView({
    super.key,
    this.movieTitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(
              color: Colors.redAccent,
              strokeWidth: 3,
            ),
            const SizedBox(height: 20),
            if (movieTitle != null) ...[
              Text(
                movieTitle!,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
            ],
            const Text(
              'กำลังโหลดวิดีโอ...',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
