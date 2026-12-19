import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

class LocalDohProxy {
  HttpServer? _server;
  final Map<String, String> _ipCache = {};
  Map<String, String> defaultHeaders = {};

  Future<int> start({
    int port = 0,
    Map<String, String>? headers,
  }) async {
    if (headers != null) {
      defaultHeaders = Map<String, String>.from(headers);
    }
    if (_server != null) return _server!.port;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _server!.listen(_handleRequest);
    return _server!.port;
  }

  String buildProxyUrl(String targetUrl) {
    final p = _server?.port ?? 8080;
    return 'http://127.0.0.1:$p/play?url=${Uri.encodeComponent(targetUrl)}';
  }

  Future<String?> _resolveIp(String host) async {
    if (InternetAddress.tryParse(host) != null) return host;
    final cached = _ipCache[host];
    if (cached != null) return cached;

    final uri = Uri.parse('https://1.1.1.1/dns-query?name=$host&type=A');
    final res =
        await http.get(uri, headers: {'Accept': 'application/dns-json'});
    if (res.statusCode != 200) return null;

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final answers = data['Answer'] as List<dynamic>?;
    if (answers == null) return null;

    for (final item in answers) {
      if (item is Map<String, dynamic> &&
          item['type'] == 1 &&
          item['data'] is String) {
        final ip = item['data'] as String;
        _ipCache[host] = ip;
        return ip;
      }
    }
    return null;
  }

  Future<IOClient> _createDohClient(Uri targetUri) async {
    final primaryIp = await _resolveIp(targetUri.host);
    final ioClient = HttpClient();
    ioClient.badCertificateCallback = (_, __, ___) => false;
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

    final targetUri = Uri.parse(rawUrl);
    final client = await _createDohClient(targetUri);

    try {
      final upstreamReq = http.StreamedRequest(req.method, targetUri);

      defaultHeaders.forEach((k, v) {
        if (v.isNotEmpty) upstreamReq.headers[k] = v;
      });

      req.headers.forEach((name, values) {
        final lower = name.toLowerCase();
        if (lower != 'host' && lower != 'connection') {
          upstreamReq.headers[name] = values.join(',');
        }
      });

      final upstreamRes = await client.send(upstreamReq);
      final contentType = upstreamRes.headers['content-type'] ?? '';
      final isPlaylist = targetUri.path.toLowerCase().endsWith('.m3u8') ||
          contentType.toLowerCase().contains('mpegurl');

      if (isPlaylist && upstreamRes.statusCode == 200) {
        final bodyText = await upstreamRes.stream.bytesToString();
        final rewritten = _rewritePlaylist(bodyText, targetUri);

        req.response.statusCode = upstreamRes.statusCode;
        req.response.headers.set(
            'content-type', 'application/vnd.apple.mpegurl; charset=utf-8');
        req.response.write(rewritten);
      } else {
        req.response.statusCode = upstreamRes.statusCode;
        upstreamRes.headers.forEach((k, v) {
          final lower = k.toLowerCase();
          if (lower != 'transfer-encoding' && lower != 'content-length') {
            req.response.headers.set(k, v);
          }
        });
        await req.response.addStream(upstreamRes.stream);
      }
    } catch (e) {
      // ignore: avoid_print
      print('PROXY ERROR: $e for $targetUri');
      req.response.statusCode = 502;
    } finally {
      client.close();
      await req.response.close();
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
