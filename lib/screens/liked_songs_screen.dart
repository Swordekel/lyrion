import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../services/backup_service.dart';
import '../services/file_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_player_bar.dart';
import '../widgets/cover_art.dart';
import '../widgets/song_tile.dart';

class LikedSongsScreen extends StatelessWidget {
  const LikedSongsScreen({super.key});

  /// Cover efektif: custom > lagu favorit pertama yang punya cover > null
  String? _effectiveCover(LibraryProvider library, List songs) {
    if (library.likedCoverPath != null) return library.likedCoverPath;
    for (final s in songs) {
      if (s.coverPath != null) return s.coverPath as String;
    }
    return null;
  }

  Future<void> _exportFavorites(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Card(
          color: AppColors.surfaceVariant,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.primary),
                const SizedBox(height: 16),
                Text('Membungkus lagu favorit...',
                    style: TextStyle(color: AppColors.onBackground)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final svc = BackupService();
      final zipPath = await svc.exportAndShare(scope: BackupScope.favorites);
      if (context.mounted) Navigator.pop(context);

      final size = File(zipPath).lengthSync();
      final sizeMb = (size / 1024 / 1024).toStringAsFixed(1);
      if (!context.mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceVariant,
          title: Row(
            children: [
              Icon(Icons.check_circle, color: AppColors.primary, size: 22),
              const SizedBox(width: 8),
              Text('Lagu Favorit Siap Dibagikan',
                  style: TextStyle(
                      color: AppColors.onBackground, fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$sizeMb MB berhasil diekspor.',
                  style: TextStyle(color: AppColors.onBackground)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(zipPath,
                    style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontFamily: 'monospace')),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('OK',
                  style: TextStyle(color: AppColors.onSurface)),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await BackupService().shareBackupFile(zipPath);
              },
              icon: const Icon(Icons.share, size: 16),
              label: const Text('Bagikan'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(
        content: Text('Gagal export: $e'),
        backgroundColor: Colors.redAccent,
      ));
    }
  }

  Future<void> _editCover(BuildContext context) async {
    final library = context.read<LibraryProvider>();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                  color: AppColors.onSurface,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 12),
          ListTile(
            leading: Icon(Icons.image, color: AppColors.onBackground),
            title: Text('Pilih Gambar Cover',
                style: TextStyle(color: AppColors.onBackground)),
            onTap: () async {
              Navigator.pop(ctx);
              final path = await FileService().pickAndCopyImage();
              if (path != null) await library.setLikedCover(path);
            },
          ),
          if (library.likedCoverPath != null)
            ListTile(
              leading: Icon(Icons.restore, color: AppColors.error),
              title: Text('Hapus Cover Custom',
                  style: TextStyle(color: AppColors.error)),
              subtitle: Text('Kembali ke cover otomatis',
                  style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
              onTap: () async {
                Navigator.pop(ctx);
                await library.setLikedCover(null);
              },
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final player = context.read<PlayerProvider>();
    final songs = library.favoriteSongs;
    final cover = _effectiveCover(library, songs);

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const BottomPlayerBar(),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            backgroundColor: AppColors.background,
            actions: [
              IconButton(
                icon: Icon(Icons.download_outlined,
                    color: AppColors.onBackground),
                tooltip: 'Bagikan Lagu Favorit',
                onPressed: () => _exportFavorites(context),
              ),
              IconButton(
                icon: Icon(Icons.edit, color: AppColors.onBackground),
                tooltip: 'Ganti Cover',
                onPressed: () => _editCover(context),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              title: const Text('Lagu Favorit',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Background: cover efektif, atau gradient
                  if (cover != null)
                    CoverArt(
                      path: cover,
                      size: double.infinity,
                      borderRadius: 0,
                    )
                  else
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF1a237e), Color(0xFF0F1923)],
                        ),
                      ),
                      child: const Center(
                        child: Icon(Icons.favorite,
                            size: 80, color: Colors.redAccent),
                      ),
                    ),
                  // Gradient gelap dari bawah agar judul terbaca
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.3),
                          AppColors.background,
                        ],
                        stops: const [0.5, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Text('${songs.length} lagu',
                      style: TextStyle(
                          color: AppColors.onSurface, fontSize: 13)),
                  const Spacer(),
                  if (songs.isNotEmpty)
                    ElevatedButton.icon(
                      onPressed: () => player.playQueue(songs),
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text('Putar Semua'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (songs.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.favorite_border, size: 64, color: AppColors.onSurface),
                    SizedBox(height: 16),
                    Text('Belum ada lagu favorit',
                        style: TextStyle(
                            color: AppColors.onBackground,
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    Text('Tap ❤ pada lagu untuk menambahkan',
                        style: TextStyle(color: AppColors.onSurface)),
                  ],
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (ctx, i) => SongTile(
                  song: songs[i],
                  queue: songs,
                  index: i,
                ),
                childCount: songs.length,
              ),
            ),
        ],
      ),
    );
  }
}
