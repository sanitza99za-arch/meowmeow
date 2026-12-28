// lib/favorite_screen.dart
import 'episode_screen.dart';
import 'movie_detail_screen.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'movie_card.dart';
import 'app_theme.dart';

class FavoriteScreen extends StatefulWidget {
  final List<dynamic> favorites;
  final List<dynamic>? allItems;
  final bool isUserVip;
  final Function(dynamic) onFavoriteToggle;
  final AppThemeOption theme;

  const FavoriteScreen({
    super.key,
    required this.favorites,
    this.allItems,
    required this.isUserVip,
    required this.onFavoriteToggle,
    required this.theme,
  });

  @override
  State<FavoriteScreen> createState() => _FavoriteScreenState();
}

class _FavoriteScreenState extends State<FavoriteScreen> {
  late List<dynamic> _currentFavorites;

  @override
  void initState() {
    super.initState();
    _currentFavorites = List.from(widget.favorites);
  }

  @override
  void didUpdateWidget(covariant FavoriteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.favorites != widget.favorites) {
      _currentFavorites = List.from(widget.favorites);
    }
  }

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

  bool _isFavoriteItem(dynamic target) {
    final targetKey = _favKey(target);
    return _currentFavorites.any((e) => _favKey(e) == targetKey);
  }

  void _handleFavoriteToggleAt(int index, dynamic item) {
    final targetKey = _favKey(item);
    // ⚡ อัปเดต State ลบออกจากหน้าจอทันทีแบบเรียลไทม์
    setState(() {
      if (index >= 0 &&
          index < _currentFavorites.length &&
          _favKey(_currentFavorites[index]) == targetKey) {
        _currentFavorites.removeAt(index);
      } else {
        _currentFavorites.removeWhere((e) => _favKey(e) == targetKey);
      }
    });
    // เรียกฟังก์ชันภายนอกเพื่อซิงค์ข้อมูลกับ Firestore / หน้าหลักต่อ
    widget.onFavoriteToggle(item);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.theme.backgroundColor,
      appBar: AppBar(
        title: Text(
          "รายการโปรด",
          style: TextStyle(color: widget.theme.textColor),
        ),
        backgroundColor: widget.theme.backgroundColor.withValues(alpha: 0.9),
        elevation: 0,
        iconTheme: IconThemeData(color: widget.theme.accentColor),
      ),
      body: _currentFavorites.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.favorite_border,
                    size: 80,
                    color: widget.theme.subtitleColor.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "ยังไม่มีรายการโปรด",
                    style: TextStyle(
                      color: widget.theme.subtitleColor,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(10),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.52,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: _currentFavorites.length,
              itemBuilder: (context, index) {
                final item = _currentFavorites[index];

                return MovieCard(
                  item: item,
                  isVipItem: true,
                  isFavorite: true,
                  isNew: false,
                  onTap: () {
                    if (!widget.isUserVip) {
                      showDialog(
                        context: context,
                        builder: (_) => AlertDialog(
                          backgroundColor: widget.theme.cardColor,
                          title: Text(
                            "👑 VIP",
                            style: TextStyle(color: widget.theme.textColor),
                          ),
                          content: Text(
                            "อัพเกรดเพื่อรับชม",
                            style: TextStyle(color: widget.theme.subtitleColor),
                          ),
                        ),
                      );
                      return;
                    }

                    if (item is SeriesGroup) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => EpisodeScreen(
                            group: item,
                            theme: widget.theme,
                            categoryKey: 'รายการโปรด',
                            categoryItems: _currentFavorites,
                            allItems: widget.allItems,
                            isFavorite: _isFavoriteItem,
                            onFavoriteToggle: (target) {
                              final targetKey = _favKey(target);
                              final targetIndex = _currentFavorites.indexWhere(
                                (e) => _favKey(e) == targetKey,
                              );
                              _handleFavoriteToggleAt(targetIndex, target);
                            },
                          ),
                        ),
                      );
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MovieDetailScreen(
                            item: item,
                            categoryKey: 'รายการโปรด',
                            categoryItems: _currentFavorites,
                            allItems: widget.allItems,
                            theme: widget.theme,
                            isFavorite: _isFavoriteItem,
                            onFavoriteToggle: (target) {
                              final targetKey = _favKey(target);
                              final targetIndex = _currentFavorites.indexWhere(
                                (e) => _favKey(e) == targetKey,
                              );
                              _handleFavoriteToggleAt(targetIndex, target);
                            },
                          ),
                        ),
                      );
                    }
                  },
                  onFavoriteToggle: () => _handleFavoriteToggleAt(index, item),
                );
              },
            ),
    );
  }
}
