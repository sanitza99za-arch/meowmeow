// lib/search_delegate.dart
import 'episode_screen.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'movie_card.dart';
import 'video_player_screen.dart';
import 'app_theme.dart';

class MovieSearchDelegate extends SearchDelegate<String> {
  final List<dynamic> allItems;
  final bool isUserVip;
  final List<dynamic> favoriteItems;
  final Function(dynamic) onFavoriteToggle;
  final AppThemeOption theme;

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
        fillColor: Colors.orange.withOpacity(0.2),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: Colors.orange.withOpacity(0.5),
            width: 1,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: Colors.orange.withOpacity(0.5),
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

  Widget _buildSearchResults() {
    return StatefulBuilder(
      builder: (context, setStateSearch) {
        final results = allItems.where((item) {
          if (item is SeriesGroup) {
            return item.groupName.toLowerCase().contains(query.toLowerCase());
          } else if (item is Station) {
            return item.name.toLowerCase().contains(query.toLowerCase());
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
                  padding: const EdgeInsets.all(10),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.62,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    var item = results[index];
                    bool isVipItem = false;
                    bool fav = favoriteItems.contains(item);
                    bool isNewItem = allItems.indexOf(item) < 3;

                    return MovieCard(
                      item: item,
                      isVipItem: isVipItem,
                      isFavorite: fav,
                      isNew: isNewItem,
                      isAdult: false,
                      theme: theme,
                      onTap: () {
                        if (item is SeriesGroup) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EpisodeScreen(
                                group: item,
                                theme: theme,
                              ),
                            ),
                          );
                        } else {
                          var station = item as Station;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => VideoPlayerScreen(
                                videoUrl: station.url,
                                headers: {
                                  if (station.referer.isNotEmpty)
                                    'Referer': station.referer,
                                  if (station.userAgent.isNotEmpty)
                                    'User-Agent': station.userAgent,
                                },
                              ),
                            ),
                          );
                        }
                      },
                      onFavoriteToggle: () {
                        // 1. อัปเดตข้อมูลที่หน้าหลัก
                        onFavoriteToggle(item);
                        // 2. สั่งรีเฟรชหน้าผลลัพธ์การค้นหาทันทีภายใน SearchDelegate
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
