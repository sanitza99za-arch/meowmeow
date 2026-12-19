import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'app_theme.dart';
import 'watch_history_manager.dart';
import 'video_player_screen.dart';

class WatchHistoryScreen extends StatefulWidget {
  final AppThemeOption theme;
  final Map<String, List<dynamic>> rawData;

  const WatchHistoryScreen({
    super.key,
    required this.theme,
    required this.rawData,
  });

  @override
  State<WatchHistoryScreen> createState() => _WatchHistoryScreenState();
}

class _WatchHistoryScreenState extends State<WatchHistoryScreen> {
  late Future<List<dynamic>> _historyFuture;

  @override
  void initState() {
    super.initState();
    _historyFuture = WatchHistoryManager.loadHistory();
  }

  String _formatDuration(int millis) {
    final int totalSeconds = (millis / 1000).floor();
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;

    final String mm = minutes.toString().padLeft(2, '0');
    final String ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  Future<void> _clearWatchHistory() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: widget.theme.cardColor,
        title: Text('ยืนยันการล้างประวัติ',
            style: TextStyle(color: widget.theme.textColor)),
        content: Text('คุณต้องการลบประวัติการเข้าชมทั้งหมดใช่หรือไม่?',
            style: TextStyle(color: widget.theme.subtitleColor)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('ยกเลิก',
                style: TextStyle(color: widget.theme.subtitleColor)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ลบทั้งหมด', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        final collection = FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('watch_history');

        final snapshots = await collection.get();
        if (snapshots.docs.isNotEmpty) {
          final WriteBatch batch = FirebaseFirestore.instance.batch();
          for (final doc in snapshots.docs) {
            batch.delete(doc.reference);
          }
          await batch.commit();
        }

        if (!mounted) return;
        setState(() {
          _historyFuture = Future.value([]);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ล้างประวัติการเข้าชมเรียบร้อยแล้ว')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('เกิดข้อผิดพลาด: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final User? user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: widget.theme.backgroundColor,
      appBar: AppBar(
        title: Text('ประวัติการเข้าชม',
            style: TextStyle(color: widget.theme.textColor)),
        backgroundColor: widget.theme.backgroundColor,
        elevation: 0,
        iconTheme: IconThemeData(color: widget.theme.accentColor),
        actions: [
          if (user != null)
            IconButton(
              icon: Icon(Icons.delete_sweep, color: widget.theme.accentColor),
              onPressed: _clearWatchHistory,
              tooltip: 'ล้างประวัติทั้งหมด',
            ),
        ],
      ),
      body: user == null
          ? Center(
              child: Text('กรุณาเข้าสู่ระบบเพื่อดูประวัติการเข้าชม',
                  style: TextStyle(color: widget.theme.subtitleColor)))
          : FutureBuilder<List<dynamic>>(
              future: _historyFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(
                      child: CircularProgressIndicator(
                          color: widget.theme.accentColor));
                }

                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return Center(
                    child: Text('ยังไม่มีรายการประวัติการเข้าชมในขณะนี้',
                        style: TextStyle(
                            color: widget.theme.subtitleColor, fontSize: 14)),
                  );
                }

                final items = snapshot.data!;

                return ListView.builder(
                  itemCount: items.length,
                  padding: const EdgeInsets.all(12),
                  itemBuilder: (context, index) {
                    final item = items[index] as Map<dynamic, dynamic>;
                    final String title = item['title']?.toString() ?? '';
                    final String imageUrl = item['imageUrl']?.toString() ?? '';
                    final String videoUrl = item['videoUrl']?.toString() ?? '';
                    final String referer = item['referer']?.toString() ?? '';
                    final String userAgent =
                        item['userAgent']?.toString() ?? '';
                    final int positionMillis =
                        (item['positionMillis'] as num?)?.toInt() ?? 0;

                    final String subtitleText = positionMillis > 1000
                        ? 'แตะเพื่อเล่นต่อ • ${_formatDuration(positionMillis)}'
                        : 'แตะเพื่อเล่นต่อ';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: widget.theme.cardColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: widget.theme.accentColor
                                .withValues(alpha: 0.2)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(10),
                        onTap: () {
                          if (videoUrl.isNotEmpty) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => VideoPlayerScreen(
                                  videoUrl: videoUrl,
                                  movieTitle: title,
                                  imageUrl: imageUrl,
                                  initialPositionMillis: positionMillis,
                                  headers: {
                                    if (referer.isNotEmpty) 'Referer': referer,
                                    if (userAgent.isNotEmpty)
                                      'User-Agent': userAgent,
                                  },
                                ),
                              ),
                            ).then((_) {
                              if (!mounted) return;
                              setState(() {
                                _historyFuture =
                                    WatchHistoryManager.loadHistory();
                              });
                            });
                          }
                        },
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: imageUrl.isNotEmpty
                              ? Image.network(
                                  imageUrl,
                                  width: 60,
                                  height: 60,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const Icon(Icons.broken_image,
                                          color: Colors.grey, size: 60),
                                )
                              : Container(
                                  width: 60,
                                  height: 60,
                                  color: widget.theme.backgroundColor,
                                  child: Icon(Icons.movie,
                                      color: widget.theme.accentColor),
                                ),
                        ),
                        title: Text(
                          title,
                          style: TextStyle(
                            color: widget.theme.textColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6.0),
                          child: Text(
                            subtitleText,
                            style: TextStyle(
                                color: widget.theme.subtitleColor,
                                fontSize: 12),
                          ),
                        ),
                        trailing: Icon(Icons.arrow_forward_ios,
                            color: widget.theme.subtitleColor, size: 16),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
