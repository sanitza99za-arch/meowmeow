// lib/widgets/movie_tab_view.dart
import 'package:flutter/material.dart';
import '../api_service.dart';
import '../episode_screen.dart';
import '../models.dart';
import '../movie_card.dart';
import '../movie_detail_screen.dart';
import '../app_theme.dart';
import '../watch_history_manager.dart';

class MovieTabView extends StatefulWidget {
  final String categoryKey;
  final List<dynamic> items;
  final Map<String, List<dynamic>>? allCategoryItemsMap;
  final AppThemeOption theme;
  final Map<String, String> selectedSubCategories;
  final bool isAdultUnlocked;
  final Function(String, String) onSubCategorySelected;
  final Future<void> Function() onRefresh;
  final bool Function(dynamic) isFavorite;
  final Function(dynamic) onFavoriteToggle;
  final VoidCallback onAdultLockTriggered;

  const MovieTabView({
    super.key,
    required this.categoryKey,
    required this.items,
    this.allCategoryItemsMap,
    required this.theme,
    required this.selectedSubCategories,
    required this.isAdultUnlocked,
    required this.onSubCategorySelected,
    required this.onRefresh,
    required this.isFavorite,
    required this.onFavoriteToggle,
    required this.onAdultLockTriggered,
  });

  @override
  State<MovieTabView> createState() => _MovieTabViewState();
}

class _MovieTabViewState extends State<MovieTabView> {
  List<dynamic> _collectAllItems() {
    final merged = <dynamic>[...widget.items];
    final map = widget.allCategoryItemsMap;
    if (map != null) {
      for (final list in map.values) {
        merged.addAll(list);
      }
    }
    return merged;
  }

  String? _resolveActiveSubCategory(bool showSubFilter) {
    final saved = widget.selectedSubCategories[widget.categoryKey];
    if (saved != null && saved.trim().isNotEmpty) {
      return saved.trim();
    }
    if (showSubFilter) {
      return 'พากย์ไทย';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bool showSubFilter = ApiService.categoriesWithSubFilter.contains(
      widget.categoryKey,
    );

    final double screenWidth = MediaQuery.of(context).size.width;

    int crossAxisCount = 2;

    if (screenWidth > 1800) {
      crossAxisCount = 8;
    } else if (screenWidth > 1400) {
      crossAxisCount = 7;
    } else if (screenWidth > 1200) {
      crossAxisCount = 6;
    } else if (screenWidth > 900) {
      crossAxisCount = 5;
    } else if (screenWidth > 600) {
      crossAxisCount = 4;
    }

    final double gridPadding = screenWidth > 900 ? 20.0 : 10.0;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      color: widget.theme.accentColor,
      backgroundColor: widget.theme.cardColor,
      child: Column(
        children: [
          if (showSubFilter)
            ApiService.buildSubFilterBar(
              categoryKey: widget.categoryKey,
              selectedSubCategories: widget.selectedSubCategories,
              theme: widget.theme,
              onSelected: (label) {
                widget.onSubCategorySelected(
                  widget.categoryKey,
                  label,
                );
              },
            ),
          Expanded(
            child: widget.items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 150),
                      Center(
                        child: Text(
                          'ไม่พบข้อมูล (ลากหน้าจอลงเพื่อรีเฟรช)',
                          style: TextStyle(
                            color: widget.theme.subtitleColor,
                          ),
                        ),
                      ),
                    ],
                  )
                : GridView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    cacheExtent: 300.0,
                    padding: EdgeInsets.all(gridPadding),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      childAspectRatio: 0.52,
                      crossAxisSpacing: gridPadding,
                      mainAxisSpacing: gridPadding,
                    ),
                    itemCount: widget.items.length,
                    itemBuilder: (context, index) {
                      final item = widget.items[index];
                      final bool isFavorite = widget.isFavorite(item);
                      final bool isNewItem = index < 20;
                      final bool isTabAdultLocked =
                          widget.categoryKey == '18+' &&
                              !widget.isAdultUnlocked;

                      return MovieCard(
                        item: item,
                        isVipItem: true,
                        isFavorite: isFavorite,
                        isNew: isNewItem,
                        isAdult: isTabAdultLocked,
                        theme: widget.theme,
                        onTap: () {
                          if (isTabAdultLocked) {
                            widget.onAdultLockTriggered();
                            return;
                          }

                          WatchHistoryManager.addHistory(item);

                          final bool hasMultipleEpisodes =
                              item is SeriesGroup && item.stations.length > 1;

                          if (hasMultipleEpisodes) {
                            final activeSub =
                                _resolveActiveSubCategory(showSubFilter);
                            final mergedAll = _collectAllItems();
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => EpisodeScreen(
                                  group: item,
                                  theme: widget.theme,
                                  categoryKey: widget.categoryKey,
                                  subCategory: activeSub,
                                  categoryItems: widget.items,
                                  allItems: mergedAll,
                                  isFavorite: widget.isFavorite,
                                  onFavoriteToggle: widget.onFavoriteToggle,
                                ),
                              ),
                            );
                          } else {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MovieDetailScreen(
                                  item: item,
                                  categoryKey: widget.categoryKey,
                                  categoryItems: widget.items,
                                  theme: widget.theme,
                                  isFavorite: widget.isFavorite,
                                  onFavoriteToggle: widget.onFavoriteToggle,
                                ),
                              ),
                            );
                          }
                        },
                        onFavoriteToggle: () => widget.onFavoriteToggle(
                          item,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
