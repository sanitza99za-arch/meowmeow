// lib/widgets/app_bar_actions.dart
import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../models.dart';
import '../search_delegate.dart';
import '../favorite_screen.dart';

class MovieAppBarActions extends StatelessWidget {
  final List<dynamic> allItems;
  final List<dynamic> favoriteItems;
  final bool isUserVip;
  final AppThemeOption theme;
  final Function(dynamic) onFavoriteToggle;

  const MovieAppBarActions({
    super.key,
    required this.allItems,
    required this.favoriteItems,
    required this.isUserVip,
    required this.theme,
    required this.onFavoriteToggle,
  });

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

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: GestureDetector(
            onTap: () {
              final snapshotFavorites = List<dynamic>.from(favoriteItems);
              showSearch(
                context: context,
                delegate: MovieSearchDelegate(
                  allItems: allItems,
                  isUserVip: isUserVip,
                  favoriteItems: snapshotFavorites,
                  onFavoriteToggle: (item) {
                    final targetKey = _favKey(item);
                    final idx = snapshotFavorites
                        .indexWhere((fav) => _favKey(fav) == targetKey);
                    if (idx >= 0) {
                      snapshotFavorites.removeAt(idx);
                    } else {
                      snapshotFavorites.insert(0, item);
                    }
                    onFavoriteToggle(item);
                  },
                  theme: theme,
                ),
              );
            },
            child: Container(
              width: 140,
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: theme.accentColor.withValues(alpha: 0.5),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.search, color: theme.accentColor, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'ค้นหา...',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.accentColor,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          icon: Icon(Icons.favorite, color: theme.accentColor, size: 28),
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FavoriteScreen(
                favorites: List<dynamic>.from(favoriteItems),
                isUserVip: isUserVip,
                theme: theme,
                onFavoriteToggle: onFavoriteToggle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
