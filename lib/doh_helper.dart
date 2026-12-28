// lib/doh_helper.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class _CachedIps {
  final List<String> ips;
  final DateTime expiresAt;

  _CachedIps(this.ips, this.expiresAt);

  bool get isValid => DateTime.now().isBefore(expiresAt) && ips.isNotEmpty;
}

class DoHHelper {
  DoHHelper._();

  static const List<String> _endpoints = <String>[
    'https://cloudflare-dns.com/dns-query', // 1.1.1.1 (Cloudflare)
    'https://1.0.0.1/dns-query', // 1.0.0.1 (Cloudflare secondary)
    'https://dns.google/resolve', // 8.8.8.8 (Google Public DNS)
  ];

  static final Map<String, _CachedIps> _cache = <String, _CachedIps>{};

  static bool _isIpv4(String value) {
    final addr = InternetAddress.tryParse(value);
    return addr != null && addr.type == InternetAddressType.IPv4;
  }

  /// คืนค่า IPv4 ของโดเมน (ใช้แคชก่อน -> ถาม DoH 1.1.1.1 -> 1.0.0.1 -> 8.8.8.8 -> ระบบ)
  static Future<List<String>> resolveIPv4(
    String host, {
    Duration timeout = const Duration(seconds: 3),
    Duration minCacheTtl = const Duration(seconds: 60),
    Duration maxCacheTtl = const Duration(minutes: 15),
    bool forceRefresh = false,
  }) async {
    final cleanHost = host.trim().toLowerCase();
    if (cleanHost.isEmpty) return const <String>[];
    if (_isIpv4(cleanHost)) return <String>[cleanHost];

    if (!forceRefresh) {
      final cached = _cache[cleanHost];
      if (cached != null && cached.isValid) {
        return List<String>.from(cached.ips);
      }
    }

    for (final endpoint in _endpoints) {
      final result = await _queryEndpoint(
        endpoint: endpoint,
        host: cleanHost,
        timeout: timeout,
        minCacheTtl: minCacheTtl,
        maxCacheTtl: maxCacheTtl,
      );
      if (result.isNotEmpty) {
        return result;
      }
    }

    // Fallback สุดท้าย: ให้ OS ลองหา IP เอง
    try {
      final addresses =
          await InternetAddress.lookup(cleanHost).timeout(timeout);
      final v4 = addresses
          .where((a) => a.type == InternetAddressType.IPv4)
          .map((a) => a.address)
          .toSet()
          .toList();
      if (v4.isNotEmpty) {
        _cache[cleanHost] = _CachedIps(v4, DateTime.now().add(minCacheTtl));
        return v4;
      }
    } catch (_) {}

    return const <String>[];
  }

  static Future<String?> resolveFirstIPv4(String host) async {
    final ips = await resolveIPv4(host);
    return ips.isEmpty ? null : ips.first;
  }

  static Future<List<String>> _queryEndpoint({
    required String endpoint,
    required String host,
    required Duration timeout,
    required Duration minCacheTtl,
    required Duration maxCacheTtl,
  }) async {
    try {
      final uri = Uri.parse(endpoint).replace(
        queryParameters: <String, String>{
          'name': host,
          'type': 'A',
        },
      );

      final response = await http.get(
        uri,
        headers: const <String, String>{
          'accept': 'application/dns-json',
        },
      ).timeout(timeout);

      if (response.statusCode != 200) return const <String>[];

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return const <String>[];

      final answers = decoded['Answer'];
      if (answers is! List) return const <String>[];

      final ips = <String>[];
      int? lowestTtl;

      for (final entry in answers) {
        if (entry is! Map) continue;
        final type = entry['type'];
        final data = entry['data']?.toString().trim() ?? '';
        if (type == 1 && _isIpv4(data) && !ips.contains(data)) {
          ips.add(data);
          final ttl = entry['TTL'];
          final ttlSec = ttl is int ? ttl : int.tryParse(ttl?.toString() ?? '');
          if (ttlSec != null && ttlSec > 0) {
            lowestTtl = lowestTtl == null
                ? ttlSec
                : (ttlSec < lowestTtl ? ttlSec : lowestTtl);
          }
        }
      }

      if (ips.isEmpty) return const <String>[];

      final ttlDuration = Duration(seconds: lowestTtl ?? minCacheTtl.inSeconds)
          .clamp(minCacheTtl, maxCacheTtl);
      _cache[host] = _CachedIps(ips, DateTime.now().add(ttlDuration));
      return ips;
    } catch (_) {
      return const <String>[];
    }
  }

  /// แทนที่ host ใน URL ด้วย IP แต่ยังคืน host เดิมไว้สำหรับตั้งค่า Host header / SNI
  static Future<({Uri uri, String originalHost})?> buildIpUri(
      String rawUrl) async {
    final original = Uri.tryParse(rawUrl.trim());
    if (original == null || original.host.isEmpty) return null;

    final ips = await resolveIPv4(original.host);
    if (ips.isEmpty) return null;

    final ipUri = original.replace(host: ips.first);
    return (uri: ipUri, originalHost: original.host);
  }

  static void clearCache([String? host]) {
    if (host == null) {
      _cache.clear();
    } else {
      _cache.remove(host.trim().toLowerCase());
    }
  }
}

extension on Duration {
  Duration clamp(Duration min, Duration max) {
    if (this < min) return min;
    if (this > max) return max;
    return this;
  }
}
