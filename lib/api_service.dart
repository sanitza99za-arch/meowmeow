// lib/api_service.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'doh_helper.dart';
import 'models.dart';

class ApiService {
  static const String versionCheckUrl =
      'https://pxmzhvrodaslpyzzyzxz.supabase.co/storage/v1/object/public/app-data/version.json';

  static const List<String> categoriesWithSubFilter = [
    'ซีรีส์',
    'อนิเมะ',
    'ภาพยนตร์',
    'ภาพยนตร์การ์ตูน',
    'ซีรีส์จอตั้ง',
    'TV',
    'ทีวี',
    '18+',
    'ซีรีย์จอตั้ง 20+',
  ];

  static const Map<String, String> categoryUrls = {
    'ซีรีส์':
        'https://pub-e07872868882442c84e99cc73e742232.r2.dev/series-thai.json',
    'อนิเมะ':
        'https://pub-e07872868882442c84e99cc73e742232.r2.dev/anime-thai.json',
    'ซีรีส์จอตั้ง':
        'https://pub-e07872868882442c84e99cc73e742232.r2.dev/dramashort.json',
    'ภาพยนตร์':
        'https://pub-e07872868882442c84e99cc73e742232.r2.dev/cinema2026.json',
    'ภาพยนตร์การ์ตูน':
        'https://pub-e07872868882442c84e99cc73e742232.r2.dev/anime-movie.json',
    'ซีรีย์จอตั้ง 20+':
        'https://pub-e07872868882442c84e99cc73e742232.r2.dev/dramashort 18+.json',
    '18+': 'https://pub-e07872868882442c84e99cc73e742232.r2.dev/supper-AV.json',
    'TV': 'https://pub-e07872868882442c84e99cc73e742232.r2.dev/TV.json',
  };

  static const Map<String, Map<String, String>> subCategoryUrls = {
    'ซีรีส์': {
      'พากย์ไทย':
          'https://pub-e07872868882442c84e99cc73e742232.r2.dev/series-thai.json',
      'ซับไทย':
          'https://pub-e07872868882442c84e99cc73e742232.r2.dev/series-subthai.json',
      'ซีรีย์ไทย':
          'https://pub-e07872868882442c84e99cc73e742232.r2.dev/series-lakarthai.json',
    },
    'อนิเมะ': {
      'พากย์ไทย':
          'https://pub-e07872868882442c84e99cc73e742232.r2.dev/anime-thai.json',
      'ซับไทย':
          'https://pub-e07872868882442c84e99cc73e742232.r2.dev/anime-subthai.json',
      'มูฟวี่':
          'https://pub-e07872868882442c84e99cc73e742232.r2.dev/anime-movie.json',
    },
    '18+': {
      'ทั้งหมด':
          'https://pub-e07872868882442c84e99cc73e742232.r2.dev/supper-AV.json',
      'ซับไทย':
          'https://pub-e07872868882442c84e99cc73e742232.r2.dev/supper-AV-subthai.json',
    },
  };

  // เก็บ version.json ไว้ใน memory ชั่วคราว เพื่อไม่ให้ยิงซ้ำทุกครั้งที่กด filter
  static Map<String, dynamic>? _serverVersionsCache;
  static DateTime? _serverVersionsTime;

  // ============================================================
  // DOH NETWORK HELPER
  // ============================================================

  static Future<http.Response?> _getWithDoHFallback(
    Uri uri, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      final res = await http.get(uri).timeout(timeout);
      if (res.statusCode == 200) return res;
    } catch (_) {}

    if (uri.host.isNotEmpty) {
      final ips = await DoHHelper.resolveIPv4(uri.host, forceRefresh: true);
      if (ips.isNotEmpty) {
        try {
          final res = await http.get(uri).timeout(timeout);
          if (res.statusCode == 200) return res;
        } catch (_) {}
      }
    }

    return null;
  }

  // ============================================================
  // VERSION CHECK
  // ============================================================

  static Future checkAppVersion() async {
    try {
      final response = await http.get(
        Uri.parse(
            '$versionCheckUrl?v=${DateTime.now().millisecondsSinceEpoch}'),
      );

      if (response.statusCode == 200) {
        final data = json.decode(utf8.decode(response.bodyBytes));
        final minVersionStr = data['min_version']?.toString() ?? '1.0.0';
        final updateUrl = data['update_url']?.toString() ?? '';
        final packageInfo = await PackageInfo.fromPlatform();

        if (_isVersionOlder(packageInfo.version, minVersionStr)) {
          return <String, String>{'update_url': updateUrl};
        }
      }
    } catch (_) {}

    return null;
  }

  static bool _isVersionOlder(String current, String minimum) {
    final currentParts =
        current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final minimumParts =
        minimum.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    for (int i = 0; i < 3; i++) {
      final c = i < currentParts.length ? currentParts[i] : 0;
      final m = i < minimumParts.length ? minimumParts[i] : 0;

      if (c < m) return true;
      if (c > m) return false;
    }

    return false;
  }

  // ============================================================
  // JSON DECODE & PARSING
  // ============================================================

  static dynamic _safeJsonDecode(String responseBody) {
    try {
      return json.decode(responseBody);
    } catch (_) {
      final cleaned = responseBody.replaceAll(RegExp(r',\s*([\]}])'), r'$1');
      return json.decode(cleaned);
    }
  }

  static String _resolveGroupInfo(
    Map<dynamic, dynamic> groupMap,
    List<Station> stations,
    String rootInfo,
  ) {
    final groupInfo = groupMap['info']?.toString().trim() ?? '';
    if (groupInfo.isNotEmpty) return groupInfo;

    for (final station in stations) {
      final stationInfo = station.info.trim();
      if (stationInfo.isNotEmpty) return stationInfo;
    }

    return rootInfo;
  }

  static List<dynamic> parseResponseData(String responseBody) {
    if (responseBody.isEmpty) return [];

    try {
      final decodedData = _safeJsonDecode(responseBody);

      if (decodedData is Map) {
        final rootInfo = decodedData['info']?.toString().trim() ?? '';

        if (decodedData.containsKey('groups') &&
            decodedData['groups'] is List) {
          return (decodedData['groups'] as List)
              .map((g) {
                try {
                  if (g is! Map) return null;

                  final stationsList = (g['stations'] as List? ?? [])
                      .map((s) {
                        try {
                          if (s is Map) {
                            return Station.fromJson(
                                Map<String, dynamic>.from(s));
                          }
                          if (s is Station) {
                            return s;
                          }
                          return null;
                        } catch (_) {
                          return null;
                        }
                      })
                      .where((s) => s != null)
                      .cast<Station>()
                      .toList();

                  return SeriesGroup(
                    groupName: g['name']?.toString() ?? 'ไม่มีชื่อเรื่อง',
                    groupImage: g['image']?.toString() ?? '',
                    status: g['status']?.toString() ?? '',
                    imdb: g['imdb']?.toString() ?? '',
                    info: _resolveGroupInfo(g, stationsList, rootInfo),
                    stations: stationsList,
                  );
                } catch (_) {
                  return null;
                }
              })
              .where((item) => item != null)
              .cast<dynamic>()
              .toList();
        }

        if (decodedData.containsKey('stations') &&
            decodedData['stations'] is List) {
          return (decodedData['stations'] as List)
              .map((s) {
                try {
                  if (s is Map) {
                    final map = Map<String, dynamic>.from(s);
                    if ((map['info']?.toString().trim() ?? '').isEmpty &&
                        rootInfo.isNotEmpty) {
                      map['info'] = rootInfo;
                    }
                    return Station.fromJson(map);
                  }
                  if (s is Station) {
                    return s;
                  }
                  return null;
                } catch (_) {
                  return null;
                }
              })
              .where((item) => item != null)
              .cast<dynamic>()
              .toList();
        }
      }
    } catch (e) {
      debugPrint('Parse Response Error: $e');
    }

    return [];
  }

  // ============================================================
  // CACHE MANAGEMENT
  // ============================================================

  static Future<Directory> _getCacheDir() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/api_cache');

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    return dir;
  }

  static String _cacheName(String url) {
    try {
      return '${base64Url.encode(utf8.encode(url)).replaceAll('=', '')}.cache';
    } catch (_) {
      return 'cache.dat';
    }
  }

  static Future<File> _cacheFile(String url) async {
    final dir = await _getCacheDir();
    return File('${dir.path}/${_cacheName(url)}');
  }

  static Future<String?> _readCache(String url) async {
    try {
      final file = await _cacheFile(url);
      if (!await file.exists()) return null;

      if (await file.length() == 0) {
        await file.delete();
        return null;
      }

      return await file.readAsString();
    } catch (e) {
      debugPrint('Read Cache Error: $e');
      return null;
    }
  }

  static Future<void> _writeCache(String url, String body) async {
    try {
      final file = await _cacheFile(url);
      final temp = File('${file.path}.tmp');

      await temp.writeAsString(body, flush: true);

      if (await file.exists()) {
        await file.delete();
      }

      await temp.rename(file.path);
    } catch (e) {
      debugPrint('Write Cache Error: $e');
    }
  }

  static Future<void> _deleteCache(String url) async {
    try {
      final file = await _cacheFile(url);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static Future<void> _removeLegacyCache(SharedPreferences prefs) async {
    try {
      const marker = '_legacy_json_cache_removed_v2';
      if (prefs.getBool(marker) == true) return;

      final keys = prefs.getKeys().toList();
      for (final key in keys) {
        if (key.startsWith('json_') || key.startsWith('ver_')) {
          await prefs.remove(key);
        }
      }

      await prefs.setBool(marker, true);
    } catch (e) {
      debugPrint('Legacy Cache Cleanup Error: $e');
    }
  }

  // ============================================================
  // SERVER VERSIONS
  // ============================================================

  static Future _getServerFileVersions({
    bool forceRefresh = false,
  }) async {
    final now = DateTime.now();

    if (!forceRefresh &&
        _serverVersionsCache != null &&
        _serverVersionsTime != null &&
        now.difference(_serverVersionsTime!) < const Duration(seconds: 30)) {
      return _serverVersionsCache!;
    }

    try {
      final res = await http
          .get(
            Uri.parse(
                '$versionCheckUrl?v=${DateTime.now().millisecondsSinceEpoch}'),
          )
          .timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final data = json.decode(utf8.decode(res.bodyBytes));
        if (data['file_versions'] is Map) {
          final versions = Map<String, dynamic>.from(data['file_versions']);
          _serverVersionsCache = versions;
          _serverVersionsTime = DateTime.now();
          return versions;
        }
      }
    } catch (e) {
      debugPrint('Fetch Version.json Error: $e');
    }

    return _serverVersionsCache ?? <String, dynamic>{};
  }

  // ============================================================
  // FETCH CATEGORY & ALL DATA
  // ============================================================

  static Future<List<dynamic>> _fetchCategory({
    required String categoryKey,
    required String url,
    required Map serverFileVersions,
    required SharedPreferences prefs,
  }) async {
    final serverVersion = serverFileVersions[url]?.toString() ?? '1';
    final localVersion = prefs.getString('file_version_$url');

    // 1. ใช้ cache ถ้า version ตรงกัน
    if (localVersion == serverVersion) {
      final cached = await _readCache(url);
      if (cached != null) {
        try {
          final items = parseResponseData(cached);
          if (items.isNotEmpty) return items;

          await _deleteCache(url);
          await prefs.remove('file_version_$url');
        } catch (_) {
          await _deleteCache(url);
        }
      }
    }

    // 2. ดาวน์โหลดข้อมูลใหม่ (พร้อม DoH fallback)
    try {
      final targetUrl = '$url?v=${DateTime.now().millisecondsSinceEpoch}';
      final response = await _getWithDoHFallback(
        Uri.parse(targetUrl),
        timeout: const Duration(seconds: 8),
      );

      if (response != null && response.statusCode == 200) {
        final body = utf8.decode(response.bodyBytes).trim();
        final items = parseResponseData(body);

        if (items.isNotEmpty) {
          await _writeCache(url, body);
          await prefs.setString('file_version_$url', serverVersion);
          return items;
        }
      }
    } catch (e) {
      debugPrint('Fetch Data Error ($categoryKey): $e');
    }

    // 3. ใช้ cache เก่าสำรอง
    final oldCache = await _readCache(url);
    if (oldCache != null) {
      try {
        final items = parseResponseData(oldCache);
        if (items.isNotEmpty) return items;
      } catch (_) {}
    }

    return [];
  }

  static Future fetchAllData() async {
    final Map<String, List<dynamic>> rawData = {};
    final Map<String, List<dynamic>> originalRawData = {};

    final prefs = await SharedPreferences.getInstance();
    await _removeLegacyCache(prefs);

    final serverFileVersions = await _getServerFileVersions(forceRefresh: true);

    for (final entry in categoryUrls.entries) {
      try {
        final items = await _fetchCategory(
          categoryKey: entry.key,
          url: entry.value,
          serverFileVersions: serverFileVersions,
          prefs: prefs,
        );

        rawData[entry.key] = items;
        originalRawData[entry.key] = List<dynamic>.from(items);

        await Future<void>.delayed(Duration.zero);
      } catch (e) {
        debugPrint('Category Error (${entry.key}): $e');
        rawData[entry.key] = [];
        originalRawData[entry.key] = [];
      }
    }

    return <String, dynamic>{
      'rawData': rawData,
      'originalRawData': originalRawData,
      'hasError': false,
    };
  }

  // ============================================================
  // SUBCATEGORY & FILTERING
  // ============================================================

  static Future<List<dynamic>?> fetchSubCategoryData({
    required String categoryKey,
    required String subCategory,
    required Map<String, List<dynamic>> originalRawData,
  }) async {
    return fetchSubCategoryItems(
      categoryKey: categoryKey,
      subCategory: subCategory,
      originalRawData: originalRawData,
    );
  }

  static Future<List<dynamic>> fetchSubCategoryItems({
    required String categoryKey,
    required String subCategory,
    required Map<String, List<dynamic>> originalRawData,
  }) async {
    final subUrl = subCategoryUrls[categoryKey]?[subCategory];

    if (subUrl != null && subUrl.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final serverVersions = await _getServerFileVersions();
        final serverVersion = serverVersions[subUrl]?.toString() ?? '1';
        final localVersion = prefs.getString('file_version_$subUrl');

        if (localVersion == serverVersion) {
          final cached = await _readCache(subUrl);
          if (cached != null) {
            try {
              final items = parseResponseData(cached);
              if (items.isNotEmpty) return items;

              await _deleteCache(subUrl);
              await prefs.remove('file_version_$subUrl');
            } catch (_) {
              await _deleteCache(subUrl);
            }
          }
        }

        final targetUrl = '$subUrl?v=${DateTime.now().millisecondsSinceEpoch}';
        final response = await _getWithDoHFallback(
          Uri.parse(targetUrl),
          timeout: const Duration(seconds: 8),
        );

        if (response != null && response.statusCode == 200) {
          final body = utf8.decode(response.bodyBytes).trim();
          final items = parseResponseData(body);

          if (items.isNotEmpty) {
            await _writeCache(subUrl, body);
            await prefs.setString('file_version_$subUrl', serverVersion);
            return items;
          }
        }
      } catch (e) {
        debugPrint('Fetch SubCategory Error: $e');
      }
    }

    // Local Filtering
    final originalList = originalRawData[categoryKey] ?? [];

    if (categoryKey == 'TV' || categoryKey == 'ทีวี') {
      return originalList.where((item) {
        String info = '';
        if (item is SeriesGroup) {
          info = item.groupName.toLowerCase();
        } else if (item is Station) {
          info = item.info.toLowerCase();
        }
        return info.contains(subCategory.toLowerCase());
      }).toList();
    }

    return originalList.where((item) {
      String name = '';
      String info = '';

      if (item is SeriesGroup) {
        name = item.groupName.toLowerCase();
        if (item.info.trim().isNotEmpty) {
          info = item.info.toLowerCase();
        } else {
          info = item.stations
              .map((s) => s.info.trim())
              .where((s) => s.isNotEmpty)
              .join(' ')
              .toLowerCase();
        }
      } else if (item is Station) {
        name = item.name.toLowerCase();
        info = item.info.toLowerCase();
      }

      switch (subCategory) {
        case 'พากย์ไทย':
          if (info.contains('ซับไทย') ||
              info.contains('subthai') ||
              info.contains('ซาวแทร็กซ์') ||
              info.contains('soundtrack') ||
              info.contains('ซูม') ||
              info.contains('zoom')) {
            return false;
          }
          return info.contains('พากย์ไทย') ||
              info.contains('เสียงไทย') ||
              info.contains('เสียงโรง') ||
              info.contains('ไทย') ||
              info.contains('th') ||
              info.contains('ไทย ai') ||
              info.contains('ai');

        case 'ซับไทย':
          return info.contains('ซับไทย') ||
              info.contains('ซับ') ||
              info.contains('sub') ||
              info.contains('ซาวแทร็กซ์') ||
              info.contains('subthai') ||
              info.contains('soundtrack');

        case 'ซูม':
          return name.contains('ซูม') ||
              name.contains('zoom') ||
              name.contains('cam') ||
              name.contains('hdcam') ||
              name.contains('เสียงโรง') ||
              info.contains('ซูม') ||
              info.contains('zoom') ||
              info.contains('cam');

        case '18+':
          return name.startsWith('18+') || name.contains('18+');

        default:
          return true;
      }
    }).toList();
  }

  // ============================================================
  // UI COMPONENTS (SUB FILTER BAR)
  // ============================================================

  static Widget buildSubFilterBar({
    required String categoryKey,
    required Map<String, String> selectedSubCategories,
    required AppThemeOption theme,
    required Function(String) onSelected,
  }) {
    List<String> subCategories = [];

    if (categoryKey == 'ซีรีส์' ||
        categoryKey == 'อนิเมะ' ||
        categoryKey == '18+') {
      subCategories = subCategoryUrls[categoryKey]?.keys.toList() ?? [];
    } else if (categoryKey == 'ภาพยนตร์' || categoryKey == 'ภาพยนตร์การ์ตูน') {
      subCategories = ['ทั้งหมด', 'พากย์ไทย', 'ซับไทย', 'ซูม'];
    } else if (categoryKey == 'ซีรีส์จอตั้ง') {
      subCategories = ['ทั้งหมด', 'พากย์ไทย', 'ซับไทย', '18+'];
    } else if (categoryKey == 'TV' || categoryKey == 'ทีวี') {
      subCategories = ['ทั่วไป', 'กีฬา', 'การ์ตูน', 'หนัง', 'เพลง'];
    }

    if (subCategories.isEmpty) {
      return const SizedBox.shrink();
    }

    final currentSelected =
        selectedSubCategories[categoryKey] ?? subCategories.first;

    return Container(
      height: 45,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        itemCount: subCategories.length,
        itemBuilder: (context, index) {
          final subCat = subCategories[index];
          final isSelected = currentSelected == subCat;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(subCat),
              selected: isSelected,
              selectedColor: theme.accentColor,
              backgroundColor: theme.cardColor,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : theme.textColor,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              onSelected: (selected) {
                if (selected) {
                  onSelected(subCat);
                }
              },
            ),
          );
        },
      ),
    );
  }
}
