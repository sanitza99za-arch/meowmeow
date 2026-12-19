// lib/widgets/app_bar_actions.dart
import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../search_delegate.dart';
import '../favorite_screen.dart';

class MovieAppBarActions extends StatelessWidget {
  final List<dynamic> allItems;
  final List<dynamic> favoriteItems;
  final bool isUserVip;
  final AppThemeOption theme;
  final Function(dynamic) onFavoriteToggle;

  const MovieAppBarActions({
    Key? key,
    required this.allItems,
    required this.favoriteItems,
    required this.isUserVip,
    required this.theme,
    required this.onFavoriteToggle,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: GestureDetector(
            onTap: () {
              showSearch(
                context: context,
                delegate: MovieSearchDelegate(
                  allItems: allItems,
                  isUserVip: isUserVip,
                  favoriteItems: favoriteItems,
                  onFavoriteToggle: onFavoriteToggle,
                  theme: theme, // 👈 เติมพารามิเตอร์ theme ที่ขาดหายไปตรงนี้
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
                  color: theme.accentColor.withOpacity(0.5),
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
                favorites: favoriteItems,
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
