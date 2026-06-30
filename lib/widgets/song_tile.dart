import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../screens/add_song_screen.dart';
import '../theme/app_theme.dart';
import 'cover_art.dart';

class SongTile extends StatelessWidget {
  final Song song;
  final List<Song> queue;
  final int index;
  /// Kalau diisi → menu delete akan hapus dari playlist/album (bukan dari library)
  /// Kalau null → menu delete hapus dari library dengan konfirmasi
  final VoidCallback? onDelete;
  /// Override warna teks (untuk Home dengan background photo/video aktif)
  final Color? overrideTextColor;

  const SongTile({
    super.key,
    required this.song,
    required this.queue,
    required this.index,
    this.onDelete,
    this.overrideTextColor,
  });

  @override
  Widget build(BuildContext context) {
    // Hanya rebuild tile ini saat status "sedang diputar" berubah — bukan
    // pada setiap notifikasi PlayerProvider (play/pause/posisi). Aksi tap
    // memakai context.read agar tidak ikut memicu rebuild.
    final isCurrent = context.select<PlayerProvider, bool>(
      (p) => p.currentSong?.id == song.id,
    );
    final titleColor = overrideTextColor ?? AppColors.onBackground;
    final subColor = overrideTextColor != null
        ? overrideTextColor!.withValues(alpha: 0.7)
        : AppColors.onSurface;

    return ListTile(
      onTap: () =>
          context.read<PlayerProvider>().playQueue(queue, startIndex: index),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: CoverArt(path: song.coverPath, size: 48),
      title: Text(
        song.title,
        style: TextStyle(
          color: isCurrent ? AppColors.primary : titleColor,
          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
          fontSize: 14,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        song.artist,
        style: TextStyle(color: subColor, fontSize: 12),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCurrent)
            Icon(Icons.equalizer, color: AppColors.primary, size: 18),
          // Tombol Like
          GestureDetector(
            onTap: () => context.read<LibraryProvider>().toggleFavorite(song),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                song.isFavorite ? Icons.favorite : Icons.favorite_border,
                color: song.isFavorite ? Colors.redAccent : subColor,
                size: 18,
              ),
            ),
          ),
          Text(song.durationFormatted,
              style: TextStyle(color: subColor, fontSize: 12)),
          const SizedBox(width: 4),
          _MoreMenu(song: song, onDelete: onDelete),
        ],
      ),
    );
  }
}

class _MoreMenu extends StatelessWidget {
  final Song song;
  final VoidCallback? onDelete;
  const _MoreMenu({required this.song, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final library = context.read<LibraryProvider>();

    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert, color: AppColors.onSurface, size: 20),
      color: AppColors.surfaceVariant,
      onSelected: (v) async {
        switch (v) {
          case 'next':
            player.playNext(song);
          case 'queue':
            player.addToQueue(song);
          case 'edit':
            final result = await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => AddSongScreen(editSong: song)),
            );
            if (result == true) await library.loadAll();
          case 'favorite':
            library.toggleFavorite(song);
          case 'delete':
            if (onDelete != null) {
              // Mode playlist/album: hapus dari koleksi saja
              onDelete!();
            } else {
              // Mode library: konfirmasi lalu hapus permanen
              _confirmDeleteFromLibrary(context, library);
            }
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'next',
          child: Row(children: [
            Icon(Icons.queue_play_next, size: 18, color: AppColors.onBackground),
            SizedBox(width: 10),
            Text('Play Next', style: TextStyle(color: AppColors.onBackground)),
          ]),
        ),
        PopupMenuItem(
          value: 'queue',
          child: Row(children: [
            Icon(Icons.add_to_queue, size: 18, color: AppColors.onBackground),
            SizedBox(width: 10),
            Text('Add to Queue', style: TextStyle(color: AppColors.onBackground)),
          ]),
        ),
        PopupMenuItem(
          value: 'edit',
          child: Row(children: [
            Icon(Icons.edit, size: 18, color: AppColors.onBackground),
            SizedBox(width: 10),
            Text('Edit Song', style: TextStyle(color: AppColors.onBackground)),
          ]),
        ),
        PopupMenuItem(
          value: 'favorite',
          child: Row(children: [
            Icon(
              song.isFavorite ? Icons.favorite : Icons.favorite_border,
              size: 18,
              color: song.isFavorite ? Colors.redAccent : AppColors.onBackground,
            ),
            const SizedBox(width: 10),
            Text(
              song.isFavorite ? 'Hapus dari Favorit' : 'Tambah ke Favorit',
              style: TextStyle(color: AppColors.onBackground),
            ),
          ]),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(children: [
            Icon(Icons.delete_outline, size: 18, color: AppColors.error),
            SizedBox(width: 10),
            Text('Hapus', style: TextStyle(color: AppColors.error)),
          ]),
        ),
      ],
    );
  }

  void _confirmDeleteFromLibrary(BuildContext context, LibraryProvider library) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Text('Hapus Lagu',
            style: TextStyle(color: AppColors.onBackground, fontSize: 16)),
        content: Text(
          'Hapus "${song.title}" dari library?\nLagu tidak dapat dikembalikan.',
          style: TextStyle(color: AppColors.onSurface, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Batal',
                style: TextStyle(color: AppColors.onSurface)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              library.deleteSong(song.id!);
            },
            child: Text('Hapus',
                style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
