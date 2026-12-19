// lib/stream_url_helper.dart
class StreamUrlHelper {
  static const List<String> _snifferHosts = <String>[
    'jable.tv',
  ];

  static const List<String> _snifferPathHints = <String>[
    '/videos/',
    '/embed/',
    '/e/',
    '/player/',
  ];

  static bool isDirectStreamUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;

    final host = uri.host.toLowerCase();
    if (host == '127.0.0.1' || host == 'localhost') return true;

    final path = uri.path.toLowerCase();
    if (path.endsWith('.m3u8') ||
        path.endsWith('.mp4') ||
        path.endsWith('.m4s') ||
        path.endsWith('.mpd')) {
      return true;
    }

    final lower = trimmed.toLowerCase();
    return lower.contains('.m3u8?') || lower.contains('.mp4?');
  }

  static bool shouldUseWebSniffer(String rawUrl) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return false;
    }
    if (isDirectStreamUrl(trimmed)) return false;

    final host = uri.host.toLowerCase();
    if (_snifferHosts.any((h) => host == h || host.endsWith('.$h'))) {
      return true;
    }

    final path = uri.path.toLowerCase();
    return _snifferPathHints.any((hint) => path.contains(hint));
  }
}
