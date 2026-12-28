// lib/widgets/video_episode_picker_sheet.dart
import 'package:flutter/material.dart';
import '../models.dart';

class VideoEpisodePickerSheet extends StatelessWidget {
  final String? seriesGroupName;
  final List<Station> episodes;
  final int activeEpisodeIndex;
  final ValueChanged<int> onSelectEpisode;

  const VideoEpisodePickerSheet({
    super.key,
    required this.seriesGroupName,
    required this.episodes,
    required this.activeEpisodeIndex,
    required this.onSelectEpisode,
  });

  int _responsiveColumns(double screenWidth) {
    if (screenWidth > 1200) return 8;
    if (screenWidth > 900) return 6;
    if (screenWidth > 600) return 4;
    return 3;
  }

  String _formatEpisodeLabel(String rawName, int fallbackIndex) {
    final cleaned = rawName.trim();
    if (cleaned.isEmpty || cleaned == 'ไม่มีชื่อ') {
      return 'EP ${fallbackIndex + 1}';
    }

    final epToken = RegExp(
      r'(?:ตอน(?:ที่)?|ep\.?|episode)\s*(\d+)(?!\s*[-–—~ถึง]\s*\d+)',
      caseSensitive: false,
    );
    final rangeToken = RegExp(
      r'(?:ตอน(?:ที่)?|ep\.?|episode)\s*(\d+)\s*[-–—~ถึง]\s*(\d+)',
      caseSensitive: false,
    );

    // 1) แบบที่ 1: มีขีดกลางคั่นและส่วนท้ายเป็นตอนเดี่ยว เช่น "... EP.1-24 - ... EP.1"
    final dashSplit = cleaned.split(RegExp(r'\s+-\s+'));
    if (dashSplit.length >= 2) {
      final tailMatch = epToken.allMatches(dashSplit.last).toList();
      if (tailMatch.isNotEmpty) {
        return 'EP ${tailMatch.last.group(1)!}';
      }
    }

    // 2) แบบที่ 2: เป็นช่วงตอนในลิงก์เดียว เช่น "สาวน้อยไป๋เจี่ย EP 1-6"
    final rangeMatch = rangeToken.firstMatch(cleaned);
    if (rangeMatch != null) {
      return 'EP ${rangeMatch.group(1)!}-${rangeMatch.group(2)!}';
    }

    // 3) ตอนเดี่ยวทั่วไป / สำรอง
    final singleMatches = epToken.allMatches(cleaned).toList();
    if (singleMatches.isNotEmpty) {
      return 'EP ${singleMatches.last.group(1)!}';
    }

    return 'EP ${fallbackIndex + 1}';
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final columns = _responsiveColumns(mediaQuery.size.width);
    final maxHeight = mediaQuery.size.height * 0.62;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.playlist_play_rounded,
                    color: Colors.amber,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      seriesGroupName?.trim().isNotEmpty == true
                          ? seriesGroupName!.trim()
                          : 'เลือกตอนรับชม',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${episodes.length} ตอน',
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            Flexible(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                itemCount: episodes.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: columns <= 3 ? 2.25 : 2.4,
                ),
                itemBuilder: (_, idx) {
                  final ep = episodes[idx];
                  final isCurrent = idx == activeEpisodeIndex;
                  final epLabel = _formatEpisodeLabel(ep.name, idx);

                  return Tooltip(
                    message:
                        ep.name.trim().isNotEmpty ? ep.name.trim() : epLabel,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        Navigator.pop(context);
                        if (!isCurrent) {
                          onSelectEpisode(idx);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? Colors.amber.withValues(alpha: 0.18)
                              : const Color(0xFF1C1F26),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isCurrent ? Colors.amber : Colors.white12,
                            width: isCurrent ? 1.4 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (isCurrent) ...[
                              const Icon(
                                Icons.graphic_eq_rounded,
                                color: Colors.amber,
                                size: 15,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                epLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color:
                                      isCurrent ? Colors.amber : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
