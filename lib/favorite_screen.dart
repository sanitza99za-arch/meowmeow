// lib/favorite_screen.dart
import 'episode_screen.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'movie_card.dart';
import 'video_player_screen.dart';
import 'app_theme.dart';

class FavoriteScreen extends StatefulWidget {
  final List<dynamic> favorites;
  final bool isUserVip;
  final Function(dynamic) onFavoriteToggle;
  final AppThemeOption theme;

  const FavoriteScreen({
    super.key,
    required this.favorites,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.theme.backgroundColor,
      appBar: AppBar(
        title:
            Text("รายการโปรด", style: TextStyle(color: widget.theme.textColor)),
        backgroundColor: widget.theme.backgroundColor.withOpacity(0.9),
        elevation: 0,
        iconTheme: IconThemeData(color: widget.theme.accentColor),
      ),
      body: _currentFavorites.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.favorite_border,
                      size: 80,
                      color: widget.theme.subtitleColor.withOpacity(0.5)),
                  const SizedBox(height: 16),
                  Text(
                    "ยังไม่มีรายการโปรด",
                    style: TextStyle(
                        color: widget.theme.subtitleColor, fontSize: 16),
                  ),
                ],
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(10),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.58,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: _currentFavorites.length,
              itemBuilder: (context, index) {
                var item = _currentFavorites[index];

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
                          title: Text("👑 VIP",
                              style: TextStyle(color: widget.theme.textColor)),
                          content: Text("อัพเกรดเพื่อรับชม",
                              style:
                                  TextStyle(color: widget.theme.subtitleColor)),
                        ),
                      );
                    } else {
                      if (item is SeriesGroup) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EpisodeScreen(
                              group: item,
                              theme: widget.theme,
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
                    }
                  },
                  onFavoriteToggle: () {
                    // ⚡ อัปเดต State ลบออกจากหน้าจอทันทีแบบเรียลไทม์
                    setState(() {
                      _currentFavorites.removeAt(index);
                    });
                    // เรียกฟังก์ชันภายนอกเพื่อซิงค์ข้อมูลกับ Firestore / หน้าหลักต่อ
                    widget.onFavoriteToggle(item);
                  },
                );
              },
            ),
    );
  }
}
