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
  final bool startHidden;
  final Duration hideDuration;

  const WebVideoSnifferScreen({
    super.key,
    required this.pageUrl,
    this.timeout = const Duration(seconds: 20),
    this.startHidden = true,
    this.hideDuration = const Duration(seconds: 8),
  });

  static Future<SniffedVideoResult?> sniff(
    BuildContext context,
    String pageUrl, {
    bool startHidden = true,
  }) {
    return Navigator.of(context).push<SniffedVideoResult>(
      MaterialPageRoute(
        builder: (_) => WebVideoSnifferScreen(
          pageUrl: pageUrl,
          startHidden: startHidden,
        ),
      ),
    );
  }

  @override
  State<WebVideoSnifferScreen> createState() => _WebVideoSnifferScreenState();
}

class _WebVideoSnifferScreenState extends State<WebVideoSnifferScreen> {
  static const String _fallbackUserAgent =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  bool _found = false;
  bool _isPopping = false;
  late bool _isHidden;
  String _statusText = 'กำลังค้นหาลิงก์วิดีโอ...';
  String _userAgent = _fallbackUserAgent;
  Timer? _timeoutTimer;
  Timer? _revealTimer;

  @override
  void initState() {
    super.initState();
    _isHidden = widget.startHidden;

    if (_isHidden) {
      _revealTimer = Timer(widget.hideDuration, () {
        if (!_found && !_isPopping && mounted) {
          setState(() {
            _isHidden = false;
            _statusText = 'กดปุ่มเล่นบนหน้าเว็บเพื่อดึงลิงก์';
          });
        }
      });
    }

    _timeoutTimer = Timer(widget.timeout, () {
      if (!_found && mounted) {
        setState(() {
          _isHidden = false;
          _statusText = 'ยังหาลิงก์ไม่เจอ ลองกดปุ่มเล่นบนหน้าเว็บดูครับ';
        });
      }
    });
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _timeoutTimer?.cancel();
    super.dispose();
  }

  bool _isLikelyVideoStream(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();

    const blockedKeywords = [
      'preview',
      'trailer',
      'sample',
      'clip',
      'promo',
      'thumbnail',
      'poster',
      'sprite',
      'doubleclick',
      'googlesyndication',
      'adsystem',
    ];
    if (blockedKeywords.any(lower.contains)) {
      return false;
    }

    return lower.contains('.m3u8') || lower.contains('.mp4');
  }

  Map<String, String> _extractExtraHeaders(Map<String, String>? rawHeaders) {
    if (rawHeaders == null || rawHeaders.isEmpty) return const {};
    const allowedKeys = {'cookie', 'origin', 'authorization'};
    final extracted = <String, String>{};

    for (final entry in rawHeaders.entries) {
      final lowerKey = entry.key.toLowerCase();
      if (allowedKeys.contains(lowerKey) && entry.value.trim().isNotEmpty) {
        extracted[entry.key] = entry.value;
      }
    }
    return extracted;
  }

  void _checkAndReturnUrl(
    String url, {
    Map<String, String>? rawHeaders,
  }) {
    if (_found || _isPopping) return;
    if (!_isLikelyVideoStream(url)) return;

    _found = true;
    _revealTimer?.cancel();
    _timeoutTimer?.cancel();

    final extraHeaders = _extractExtraHeaders(rawHeaders);
    final mergedHeaders = <String, String>{
      'Referer': widget.pageUrl,
      'User-Agent': _userAgent,
      ...extraHeaders,
    };

    final result = SniffedVideoResult(
      videoUrl: url,
      headers: mergedHeaders,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isPopping) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isCurrent) return;
      _isPopping = true;
      Navigator.of(context).pop(result);
    });
  }

  void _closeScreen() {
    if (_isPopping) return;
    _revealTimer?.cancel();
    _timeoutTimer?.cancel();
    _isPopping = true;
    Navigator.of(context).pop(null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          _statusText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14),
        ),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          if (_isHidden)
            TextButton(
              onPressed: () => setState(() => _isHidden = false),
              child: const Text(
                'แสดงหน้าเว็บ',
                style: TextStyle(color: Colors.amber),
              ),
            ),
          TextButton(
            onPressed: _closeScreen,
            child: const Text('ปิด', style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
      body: Stack(
        children: [
          IgnorePointer(
            ignoring: _isHidden,
            child: Opacity(
              opacity: _isHidden ? 0 : 1,
              child: InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(widget.pageUrl)),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  mediaPlaybackRequiresUserGesture: false,
                  userAgent: _userAgent,
                ),
                onWebViewCreated: (controller) async {
                  try {
                    final settings = await controller.getSettings();
                    final ua = settings?.userAgent;
                    if (ua != null && ua.trim().isNotEmpty && mounted) {
                      _userAgent = ua;
                    }
                  } catch (_) {}
                },
                onLoadResource: (controller, resource) {
                  final url = resource.url?.toString() ?? '';
                  if (url.isNotEmpty) {
                    _checkAndReturnUrl(url);
                  }
                },
                shouldInterceptRequest: (controller, request) async {
                  final url = request.url.toString();
                  _checkAndReturnUrl(url, rawHeaders: request.headers);
                  return null;
                },
              ),
            ),
          ),
          if (_isHidden)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 12),
                  Text(
                    'กำลังดึงลิงก์วิดีโอ...',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
