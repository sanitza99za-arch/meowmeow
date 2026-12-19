// lib/web_video_sniffer.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class SniffedVideoResult {
  final String videoUrl;
  final Map<String, String> headers;

  SniffedVideoResult({required this.videoUrl, required this.headers});
}

class WebVideoSnifferScreen extends StatefulWidget {
  final String pageUrl;
  final Duration timeout;

  const WebVideoSnifferScreen({
    super.key,
    required this.pageUrl,
    this.timeout = const Duration(seconds: 20),
  });

  /// เปิดหน้าดักลิงก์แล้วคืนค่า .m3u8 + headers กลับไป
  static Future<SniffedVideoResult?> sniff(
    BuildContext context,
    String pageUrl,
  ) {
    return Navigator.of(context).push<SniffedVideoResult>(
      MaterialPageRoute(
        builder: (_) => WebVideoSnifferScreen(pageUrl: pageUrl),
      ),
    );
  }

  @override
  State<WebVideoSnifferScreen> createState() => _WebVideoSnifferScreenState();
}

class _WebVideoSnifferScreenState extends State<WebVideoSnifferScreen> {
  bool _found = false;
  String _statusText = 'กำลังค้นหาลิงก์วิดีโอ...';
  String _userAgent =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    _timeoutTimer = Timer(widget.timeout, () {
      if (!_found && mounted) {
        setState(() =>
            _statusText = 'ยังหาลิงก์ไม่เจอ ลองกดปุ่มเล่นบนหน้าเว็บดูครับ');
      }
    });
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  void _checkAndReturnUrl(String url) {
    if (_found) return;
    final lower = url.toLowerCase();

    // ดักจับเฉพาะไฟล์สตรีม .m3u8 หรือ .mp4
    final isVideo = lower.contains('.m3u8') ||
        (lower.contains('.mp4') && !lower.contains('preview'));

    if (!isVideo) return;

    _found = true;
    _timeoutTimer?.cancel();

    final result = SniffedVideoResult(
      videoUrl: url,
      headers: {
        'Referer': widget.pageUrl,
        'User-Agent': _userAgent,
      },
    );

    if (mounted) {
      Navigator.of(context).pop(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_statusText, style: const TextStyle(fontSize: 14)),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(widget.pageUrl)),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          mediaPlaybackRequiresUserGesture: false,
          userAgent: _userAgent,
        ),
        onLoadResource: (controller, resource) {
          final url = resource.url?.toString() ?? '';
          if (url.isNotEmpty) {
            _checkAndReturnUrl(url);
          }
        },
        shouldInterceptRequest: (controller, request) async {
          final url = request.url.toString();
          _checkAndReturnUrl(url);
          return null;
        },
      ),
    );
  }
}
