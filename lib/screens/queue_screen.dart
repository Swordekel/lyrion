import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final queue = player.queue;
    final currentIdx = player.currentIndex;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: AppColors.onSurface.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
            child: Row(
              children: [
                Text('Antrian Putar',
                    style: TextStyle(
                        color: AppColors.onBackground,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                const Spacer(),
                if (queue.isNotEmpty)
                  TextButton(
                    onPressed: () {},
                    child: Text(
                      '${queue.length} lagu',
                      style: TextStyle(color: AppColors.onSurface, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          if (queue.isEmpty)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.queue_music, size: 60, color: AppColors.onSurface),
                    SizedBox(height: 12),
                    Text('Antrian kosong',
                        style: TextStyle(color: AppColors.onSurface, fontSize: 15)),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: queue.length,
                itemBuilder: (ctx, i) {
                  final song = queue[i];
                  final isCurrent = i == currentIdx;

                  return ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    leading: Stack(
                      children: [
                        CoverArt(path: song.coverPath, size: 48, borderRadius: 6),
                        if (isCurrent)
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Icon(Icons.equalizer,
                                  color: AppColors.primary, size: 20),
                            ),
                          ),
                      ],
                    ),
                    title: Text(
                      song.title,
                      style: TextStyle(
                        color: isCurrent ? AppColors.primary : AppColors.onBackground,
                        fontWeight:
                            isCurrent ? FontWeight.bold : FontWeight.normal,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      song.artist,
                      style: TextStyle(
                          color: AppColors.onSurface, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      song.durationFormatted,
                      style: TextStyle(
                          color: AppColors.onSurface, fontSize: 12),
                    ),
                    onTap: () {
                      player.playQueue(queue, startIndex: i);
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
