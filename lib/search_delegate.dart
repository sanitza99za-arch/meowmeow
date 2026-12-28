// lib/search_delegate.dart
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'episode_screen.dart';
import 'models.dart';
import 'movie_card.dart';
import 'video_player_screen.dart';

class MovieSearchDelegate extends SearchDelegate<String> {
  final List<dynamic> allItems;
  final bool isUserVip;
  final List<dynamic> favoriteItems;
  final Function(dynamic) onFavoriteToggle;
  final AppThemeOption theme;

  final Map<String, bool> _favOverrides = <String, bool>{};

  MovieSearchDelegate({
    required this.allItems,
    required this.isUserVip,
    required this.favoriteItems,
    required this.onFavoriteToggle,
    required this.theme,
  }) : super(
          searchFieldLabel: 'ค้นหาภาพยนตร์...',
          searchFieldStyle: const TextStyle(
            color: Colors.orangeAccent,
            fontSize: 15,
          ),
        );

  String _favKey(dynamic item) {
    if (item is SeriesGroup) {
      final name = item.groupName.trim();
      return name.isEmpty ? item.hashCode.toString() : 'group:$name';
    }
    if (item is Station) {
      final name = item.name.trim();
      return name.isEmpty ? item.hashCode.toString() : 'station:$name';
    }
    return item.hashCode.toString();
  }

  bool _resolveFav(dynamic item, Set<String> baseFavKeys) {
    final key = _favKey(item);
    if (_favOverrides.containsKey(key)) {
      return _favOverrides[key]!;
    }
    return baseFavKeys.contains(key);
  }

  @override
  ThemeData appBarTheme(BuildContext context) {
    final ThemeData systemTheme = Theme.of(context);
    return systemTheme.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: IconThemeData(color: Colors.orange),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: const TextStyle(color: Colors.orangeAccent),
        filled: true,
        fillColor: Colors.orange.withValues(alpha: 0.2),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: Colors.orange.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: Colors.orange.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(
            color: Colors.orange,
            width: 1.5,
          ),
        ),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: Colors.orange,
      ),
    );
  }

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear, color: Colors.orange),
          onPressed: () {
            query = '';
            showSuggestions(context);
          },
        ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back, color: Colors.orange),
      onPressed: () {
        close(context, '');
      },
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _buildSearchResults();
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return _buildSearchResults();
  }

  void _openResultItem(
    BuildContext context,
    dynamic item,
    Set<String> baseFavKeys,
    VoidCallback refreshSearch,
  ) {
    if (item is SeriesGroup) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EpisodeScreen(
            group: item,
            theme: theme,
            allItems: allItems,
            isFavorite: (target) => _resolveFav(target, baseFavKeys),
            onFavoriteToggle: (target) {
              final key = _favKey(target);
              final current = _resolveFav(target, baseFavKeys);
              _favOverrides[key] = !current;
              onFavoriteToggle(target);
              refreshSearch();
            },
          ),
        ),
      ).then((_) {
        if (context.mounted) {
          refreshSearch();
        }
      });
      return;
    }

    if (item is Station) {
      final title = item.name.trim();
      final imageUrl = item.image.trim();
      final headers = <String, String>{
        if (item.referer.trim().isNotEmpty) 'Referer': item.referer.trim(),
        if (item.userAgent.trim().isNotEmpty)
          'User-Agent': item.userAgent.trim(),
      };

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(
            videoUrl: item.url.trim(),
            movieTitle: title.isNotEmpty ? title : 'ไม่ระบุชื่อเรื่อง',
            imageUrl: imageUrl,
            theme: theme,
            headers: headers.isEmpty ? null : headers,
          ),
        ),
      );
    }
  }

  Widget _buildSearchResults() {
    final baseFavKeys = favoriteItems.map(_favKey).toSet();
    final originalIndexMap = <dynamic, int>{};
    for (int i = 0; i < allItems.length; i++) {
      originalIndexMap.putIfAbsent(allItems[i], () => i);
    }

    return StatefulBuilder(
      builder: (context, setStateSearch) {
        final lowerQuery = query.toLowerCase();
        final results = allItems.where((item) {
          if (item is SeriesGroup) {
            return item.groupName.toLowerCase().contains(lowerQuery);
          } else if (item is Station) {
            return item.name.toLowerCase().contains(lowerQuery);
          }
          return false;
        }).toList();

        return Container(
          color: Colors.black,
          child: results.isEmpty
              ? const Center(
                  child: Text(
                    'ไม่พบภาพยนตร์ที่คุณค้นหา',
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(8),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.52,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final item = results[index];
                    const bool isVipItem = false;
                    final bool fav = _resolveFav(item, baseFavKeys);
                    final int origIdx = originalIndexMap[item] ?? index;
                    final bool isNewItem = origIdx < 3;

                    return MovieCard(
                      item: item,
                      isVipItem: isVipItem,
                      isFavorite: fav,
                      isNew: isNewItem,
                      isAdult: false,
                      theme: theme,
                      onTap: () => _openResultItem(
                        context,
                        item,
                        baseFavKeys,
                        () => setStateSearch(() {}),
                      ),
                      onFavoriteToggle: () {
                        final key = _favKey(item);
                        _favOverrides[key] = !fav;
                        onFavoriteToggle(item);
                        setStateSearch(() {});
                      },
                    );
                  },
                ),
        );
      },
    );
  }
}
