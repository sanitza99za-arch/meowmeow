// lib/local_doh_proxy.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

class LocalDohProxy {
  HttpServer? _server;
  final Map<String, String> _ipCache = {};
  Map<String, String> defaultHeaders = {};
  bool _starting = false;

  int? get port => _server?.port;
  bool get isRunning => _server != null;

  Future<int> start({
    int port = 0,
    Map<String, String>? headers,
  }) async {
    if (headers != null) {
      defaultHeaders = _sanitizeHeaders(headers);
    }

    if (_server != null) return _server!.port;

    while (_starting) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (_server != null) return _server!.port;
    }

    _starting = true;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      _server = server;
      unawaited(_listenServer(server));
      return server.port;
    } finally {
      _starting = false;
    }
  }

  Future<void> _listenServer(HttpServer server) async {
    try {
      await for (final req in server) {
        unawaited(_handleRequest(req));
      }
    } catch (_) {
      // ปิดเซิร์ฟเวอร์ระหว่างทำงาน
    }
  }

  Map<String, String> _sanitizeHeaders(Map<String, String> raw) {
    final cleaned = <String, String>{};
    raw.forEach((key, value) {
      final k = key.trim();
      final v = value.trim();
      if (k.isEmpty || v.isEmpty) return;
      final lower = k.toLowerCase();
      if (lower == 'host' ||
          lower == 'connection' ||
          lower == 'content-length') {
        return;
      }
      cleaned[k] = v;
    });
    return cleaned;
  }

  String buildProxyUrl(String targetUrl) {
    final activePort = _server?.port;
    if (activePort == null) return targetUrl;
    return 'http://127.0.0.1:$activePort/play?url=${Uri.encodeComponent(targetUrl)}';
  }

  Future<String?> _resolveIp(String host) async {
    if (InternetAddress.tryParse(host) != null) return host;
    final cached = _ipCache[host];
    if (cached != null) return cached;

    try {
      final uri = Uri.parse('https://1.1.1.1/dns-query?name=$host&type=A');
      final res = await http.get(uri, headers: const {
        'Accept': 'application/dns-json'
      }).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body);
      if (data is! Map<String, dynamic>) return null;
      final answers = data['Answer'] as List<dynamic>?;
      if (answers == null) return null;

      for (final item in answers) {
        if (item is Map<String, dynamic> &&
            item['type'] == 1 &&
            item['data'] is String) {
          final ip = (item['data'] as String).trim();
          if (InternetAddress.tryParse(ip) != null) {
            _ipCache[host] = ip;
            return ip;
          }
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<IOClient> _createDohClient(Uri targetUri) async {
    final primaryIp = await _resolveIp(targetUri.host);
    final ioClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..badCertificateCallback = (_, __, ___) => false;

    ioClient.connectionFactory = (uri, proxyHost, proxyPort) async {
      final ip =
          (uri.host == targetUri.host) ? primaryIp : await _resolveIp(uri.host);
      final connectTo = ip ?? uri.host;
      return Socket.startConnect(connectTo, uri.port);
    };
    return IOClient(ioClient);
  }

  String _rewritePlaylist(String content, Uri baseUri) {
    final lines = const LineSplitter().convert(content);
    return lines.map((line) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) return line;

      if (trimmed.startsWith('#')) {
        return line.replaceAllMapped(RegExp(r'URI="([^"]+)"'), (m) {
          final resolved = baseUri.resolve(m.group(1)!).toString();
          return 'URI="${buildProxyUrl(resolved)}"';
        });
      }

      final resolved = baseUri.resolve(trimmed).toString();
      return buildProxyUrl(resolved);
    }).join('\n');
  }

  Future<void> _handleRequest(HttpRequest req) async {
    final rawUrl = req.uri.queryParameters['url'];
    if (rawUrl == null || rawUrl.isEmpty) {
      req.response.statusCode = 400;
      await req.response.close();
      return;
    }

    final targetUri = Uri.tryParse(rawUrl);
    if (targetUri == null ||
        (targetUri.scheme != 'http' && targetUri.scheme != 'https')) {
      req.response.statusCode = 400;
      await req.response.close();
      return;
    }

    IOClient? client;
    try {
      client = await _createDohClient(targetUri);
      final upstreamReq = http.StreamedRequest(req.method, targetUri);

      // ใส่ headers เริ่มต้นจาก VideoPlayerScreen (เช่น Referer / User-Agent)
      defaultHeaders.forEach((k, v) {
        upstreamReq.headers[k] = v;
      });

      // ทับด้วย headers ที่ตัวเล่นส่งมาเฉพาะคำขอนี้ (เช่น Range สำหรับ seek)
      req.headers.forEach((name, values) {
        final lower = name.toLowerCase();
        if (lower == 'host' ||
            lower == 'connection' ||
            lower == 'content-length') {
          return;
        }
        final joined = values.join(',').trim();
        if (joined.isNotEmpty) {
          upstreamReq.headers[name] = joined;
        }
      });

      unawaited(upstreamReq.sink.close());

      final upstreamRes = await client.send(upstreamReq);
      final contentType = upstreamRes.headers['content-type'] ?? '';
      final isPlaylist = targetUri.path.toLowerCase().endsWith('.m3u8') ||
          contentType.toLowerCase().contains('mpegurl');

      req.response.statusCode = upstreamRes.statusCode;

      if (isPlaylist && upstreamRes.statusCode == 200) {
        final bodyText = await upstreamRes.stream.bytesToString();
        final rewritten = _rewritePlaylist(bodyText, targetUri);
        req.response.headers.set(
            'content-type', 'application/vnd.apple.mpegurl; charset=utf-8');
        req.response.write(rewritten);
      } else {
        upstreamRes.headers.forEach((k, v) {
          final lower = k.toLowerCase();
          if (lower == 'transfer-encoding' || lower == 'content-length') {
            return;
          }
          req.response.headers.set(k, v);
        });
        await req.response.addStream(upstreamRes.stream);
      }
    } catch (e) {
      // ignore: avoid_print
      print('PROXY ERROR: $e for $targetUri');
      if (!req.response.headers.chunkedTransferEncoding) {
        req.response.statusCode = 502;
      }
    } finally {
      client?.close();
      try {
        await req.response.close();
      } catch (_) {}
    }
  }

  Future<void> stop() async {
    final current = _server;
    _server = null;
    if (current != null) {
      await current.close(force: true);
    }
  }
}
