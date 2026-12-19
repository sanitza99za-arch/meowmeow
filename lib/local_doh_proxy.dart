// lib/local_doh_proxy.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

class LocalDohProxy {
  HttpServer? _server;
  final Map<String, _CachedIp> _ipCache = {};
  Map<String, String> defaultHeaders = {};
  bool _starting = false;
  String? lastError;

  static const Duration _cacheTtl = Duration(minutes: 5);
  static const List<String> _dohEndpoints = <String>[
    'https://1.1.1.1/dns-query',
    'https://dns.google/resolve',
  ];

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

  Future<String?> _queryDohEndpoint(String endpoint, String host) async {
    try {
      final uri =
          Uri.parse('$endpoint?name=${Uri.encodeComponent(host)}&type=A');
      final res = await http.get(
        uri,
        headers: const {'Accept': 'application/dns-json'},
      ).timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) {
        lastError = 'DoH $endpoint: HTTP ${res.statusCode}';
        return null;
      }

      final data = jsonDecode(res.body);
      if (data is! Map<String, dynamic>) {
        lastError = 'DoH $endpoint: invalid JSON';
        return null;
      }
      final answers = data['Answer'] as List<dynamic>?;
      if (answers == null) return null;

      for (final item in answers) {
        if (item is Map<String, dynamic> &&
            item['type'] == 1 &&
            item['data'] is String) {
          final ip = (item['data'] as String).trim();
          if (InternetAddress.tryParse(ip) != null) {
            return ip;
          }
        }
      }
      return null;
    } catch (e) {
      lastError = 'DoH $endpoint: $e';
      return null;
    }
  }

  Future<String?> _resolveIp(String host) async {
    if (InternetAddress.tryParse(host) != null) return host;

    final cached = _ipCache[host];
    if (cached != null && !cached.isExpired) {
      return cached.ip;
    }

    for (final endpoint in _dohEndpoints) {
      final ip = await _queryDohEndpoint(endpoint, host);
      if (ip != null) {
        _ipCache[host] =
            _CachedIp(ip: ip, expiresAt: DateTime.now().add(_cacheTtl));
        return ip;
      }
    }

    try {
      final addrs = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 4));
      for (final addr in addrs) {
        if (addr.type == InternetAddressType.IPv4) {
          _ipCache[host] = _CachedIp(
            ip: addr.address,
            expiresAt: DateTime.now().add(const Duration(seconds: 60)),
          );
          return addr.address;
        }
      }
    } catch (e) {
      lastError = 'Lookup $host: $e';
    }

    return null;
  }

  IOClient _createDirectHttpClient({String? pinnedIp, String? host}) {
    final HttpClient ioClient = HttpClient();
    ioClient.connectionTimeout = const Duration(seconds: 10);
    ioClient.findProxy = (_) => 'DIRECT';
    ioClient.badCertificateCallback = (_, __, ___) => false;

    if (pinnedIp != null && host != null) {
      ioClient.connectionFactory = (uri, proxyHost, proxyPort) async {
        final connectTo = (uri.host == host) ? pinnedIp : uri.host;
        return Socket.startConnect(connectTo, uri.port);
      };
    }
    return IOClient(ioClient);
  }

  bool _looksLikePlaylist(
      Uri targetUri, String contentType, String bodySample) {
    final path = targetUri.path.toLowerCase();
    final ct = contentType.toLowerCase();
    if (path.endsWith('.m3u8') ||
        ct.contains('mpegurl') ||
        ct.contains('x-mpegurl')) {
      return true;
    }
    return bodySample.trimLeft().startsWith('#EXTM3U');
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
    var responseSent = false;
    try {
      final dohIp = await _resolveIp(targetUri.host);
      client = _createDirectHttpClient(
        pinnedIp: dohIp,
        host: targetUri.host,
      );

      final upstreamReq = http.StreamedRequest(req.method, targetUri)
        ..followRedirects = true
        ..maxRedirects = 5;

      defaultHeaders.forEach((k, v) {
        upstreamReq.headers[k] = v;
      });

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

      http.StreamedResponse upstreamRes;
      try {
        upstreamRes = await client.send(upstreamReq);
      } catch (pinnedErr) {
        if (dohIp == null) rethrow;
        lastError = 'Pinned retry ($pinnedErr) for $targetUri';
        // ignore: avoid_print
        print('PROXY PINNED RETRY: $pinnedErr for $targetUri');
        client.close();
        client = _createDirectHttpClient();
        final retryReq = http.StreamedRequest(req.method, targetUri)
          ..followRedirects = true
          ..maxRedirects = 5;
        retryReq.headers.addAll(upstreamReq.headers);
        unawaited(retryReq.sink.close());
        upstreamRes = await client.send(retryReq);
      }

      final contentType = upstreamRes.headers['content-type'] ?? '';
      req.response.statusCode = upstreamRes.statusCode;
      if (upstreamRes.statusCode >= 400) {
        lastError = 'HTTP ${upstreamRes.statusCode} for $targetUri';
      }

      if (upstreamRes.statusCode == 200 &&
          (targetUri.path.toLowerCase().endsWith('.m3u8') ||
              contentType.toLowerCase().contains('mpegurl'))) {
        final bodyText = await upstreamRes.stream.bytesToString();
        final rewritten = _rewritePlaylist(bodyText, targetUri);
        req.response.headers.set(
            'content-type', 'application/vnd.apple.mpegurl; charset=utf-8');
        req.response.write(rewritten);
        responseSent = true;
      } else {
        final bytes = await upstreamRes.stream.toBytes();
        final sample = utf8.decode(
          bytes.length > 64 ? bytes.sublist(0, 64) : bytes,
          allowMalformed: true,
        );
        if (upstreamRes.statusCode == 200 &&
            _looksLikePlaylist(targetUri, contentType, sample)) {
          final bodyText = utf8.decode(bytes, allowMalformed: true);
          final rewritten = _rewritePlaylist(bodyText, targetUri);
          req.response.headers.set(
              'content-type', 'application/vnd.apple.mpegurl; charset=utf-8');
          req.response.write(rewritten);
          responseSent = true;
        } else {
          upstreamRes.headers.forEach((k, v) {
            final lower = k.toLowerCase();
            if (lower == 'transfer-encoding' || lower == 'content-length') {
              return;
            }
            req.response.headers.set(k, v);
          });
          req.response.add(bytes);
          responseSent = true;
        }
      }
    } catch (e) {
      lastError = '$e ($targetUri)';
      // ignore: avoid_print
      print('PROXY ERROR: $e for $targetUri');
      if (!responseSent) {
        try {
          req.response.statusCode = 502;
        } catch (_) {}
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

class _CachedIp {
  final String ip;
  final DateTime expiresAt;

  const _CachedIp({required this.ip, required this.expiresAt});

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}
