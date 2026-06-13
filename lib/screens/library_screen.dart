import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import '../app.dart';
import '../providers/library_provider.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/cover_art.dart';
import 'playlist_detail_screen.dart';
import 'album_detail_screen.dart';
import 'add_playlist_screen.dart';
import 'add_album_screen.dart';
import '../services/share_service.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Your Library'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Showcase(
            key: TourKeys.libTabs,
            title: 'Koleksi Kamu',
            description:
                'Switch antara Playlist dan Album. Tap salah satu untuk lihat isinya.',
            child: TabBar(
              controller: _tabs,
              labelColor: AppColors.onBackground,
              unselectedLabelColor: AppColors.onSurface,
              indicatorColor: AppColors.primary,
              tabs: const [Tab(text: 'Playlists'), Tab(text: 'Albums')],
            ),
          ),
        ),
        actions: [
          Showcase(
            key: TourKeys.libAddBtn,
            title: 'Buat Baru',
            description:
                'Tap di sini untuk bikin playlist baru atau buat album sendiri.',
            child: IconButton(
              icon: Icon(Icons.add, color: AppColors.onBackground),
              onPressed: () => _showCreateMenu(context),
            ),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _PlaylistTab(playlists: library.allPlaylistsWithSmart),
          _AlbumTab(albums: library.albums),
        ],
      ),
    );
  }

  void _showCreateMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.onSurface, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.queue_music, color: AppColors.onBackground),
              title: Text('Create Playlist', style: TextStyle(color: AppColors.onBackground)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AddPlaylistScreen()));
              },
            ),
            ListTile(
              leading: Icon(Icons.album, color: AppColors.onBackground),
              title: Text('Create Album', style: TextStyle(color: AppColors.onBackground)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AddAlbumScreen()));
              },
            ),
            Divider(height: 1, color: AppColors.divider),
            ListTile(
              leading: Icon(Icons.download_rounded, color: AppColors.primary),
              title: Text('Impor Playlist/Album dari Kode', style: TextStyle(color: AppColors.onBackground)),
              subtitle: Text('Tempel kode Base64 hasil salin dari teman', style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
              onTap: () {
                Navigator.pop(context);
                _showImportFromCodeDialog(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showImportFromCodeDialog(BuildContext context) {
    final tokenCtrl = TextEditingController();
    final library = context.read<LibraryProvider>();
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Row(
          children: [
            Icon(Icons.download_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(
              'Impor dari Kode',
              style: TextStyle(color: AppColors.onBackground, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tempelkan kode berbagi playlist atau album di bawah ini untuk mengimpor.',
              style: TextStyle(color: AppColors.onSurface, fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: tokenCtrl,
              maxLines: 4,
              style: TextStyle(color: AppColors.onBackground, fontSize: 13, fontFamily: 'monospace'),
              decoration: InputDecoration(
                hintText: 'VIBE_PLAYLIST_... atau VIBE_ALBUM_...',
                hintStyle: TextStyle(color: AppColors.onSurface.withValues(alpha: 0.5), fontSize: 12),
                filled: true,
                fillColor: AppColors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            style: TextButton.styleFrom(foregroundColor: AppColors.onSurface),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final token = tokenCtrl.text.trim();
              if (token.isEmpty) return;

              final parsed = ShareService().parseShareToken(token);
              if (parsed == null) {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Kode berbagi tidak valid atau rusak!'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
                return;
              }

              Navigator.pop(ctx); // Close dialog first

              // Show progress indicator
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
                          Text('Mengimpor data...', style: TextStyle(color: AppColors.onBackground)),
                        ],
                      ),
                    ),
                  ),
                ),
              );

              try {
                final type = parsed['shareType'] as String;
                final songs = parsed['songs'] as List<dynamic>;

                if (type == 'playlist') {
                  final name = parsed['name'] as String? ?? 'Imported Playlist';
                  final description = parsed['description'] as String?;
                  
                  final newPlaylist = await library.createPlaylist(name, description: description);
                  await library.importSongsFromText(songs, playlistId: newPlaylist.id);
                  
                  if (context.mounted) {
                    Navigator.pop(context); // Close loading dialog
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('Playlist "$name" berhasil diimpor!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                    // Open detail screen
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlaylistDetailScreen(playlist: newPlaylist),
                      ),
                    );
                  }
                } else if (type == 'album') {
                  final title = parsed['title'] as String? ?? 'Imported Album';
                  final artist = parsed['artist'] as String? ?? 'Unknown Artist';
                  final year = parsed['year'] as int?;

                  final newAlbum = await library.createAlbum(title, artist, year: year);
                  await library.importSongsFromText(songs, albumId: newAlbum.id);

                  if (context.mounted) {
                    Navigator.pop(context); // Close loading dialog
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('Album "$title" berhasil diimpor!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                    // Open detail screen
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AlbumDetailScreen(album: newAlbum),
                      ),
                    );
                  }
                }
              } catch (e) {
                if (context.mounted) Navigator.pop(context); // Close loading
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Gagal mengimpor: $e'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Impor'),
          ),
        ],
      ),
    );
  }
}

class _PlaylistTab extends StatelessWidget {
  final List playlists;
  const _PlaylistTab({required this.playlists});

  @override
  Widget build(BuildContext context) {
    if (playlists.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.queue_music, size: 60, color: AppColors.onSurface),
            SizedBox(height: 12),
            Text('No playlists yet', style: TextStyle(color: AppColors.onSurface)),
          ],
        ),
      );
    }
    return LayoutBuilder(builder: (context, constraints) {
      final isTablet = Responsive.isTablet(context);
      if (isTablet) {
        final cols = Responsive.playlistCrossAxisCount(context);
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 88,
          ),
          itemCount: playlists.length,
          itemBuilder: (ctx, i) {
            final p = playlists[i];
            return GestureDetector(
              onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => PlaylistDetailScreen(playlist: p))),
              child: Container(
                decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    ClipRRect(borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                        child: CoverArt(path: p.coverPath, size: 88, borderRadius: 0, smartId: p.id)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(p.name, style: TextStyle(color: AppColors.onBackground, fontWeight: FontWeight.w600, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text('Playlist', style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
                      ],
                    )),
                    Icon(Icons.chevron_right, color: AppColors.onSurface, size: 18),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ).animate().fadeIn(delay: (i * 40).ms, duration: 250.ms);
          },
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: playlists.length,
        itemBuilder: (ctx, i) {
          final p = playlists[i];
          return ListTile(
            onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => PlaylistDetailScreen(playlist: p))),
            leading: CoverArt(path: p.coverPath, size: 52, borderRadius: 6, smartId: p.id),
            title: Text(p.name, style: TextStyle(color: AppColors.onBackground, fontWeight: FontWeight.w500)),
            subtitle: Text('Playlist', style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
            trailing: Icon(Icons.chevron_right, color: AppColors.onSurface),
          ).animate().fadeIn(delay: (i * 40).ms, duration: 250.ms);
        },
      );
    });
  }
}

class _AlbumTab extends StatelessWidget {
  final List albums;
  const _AlbumTab({required this.albums});

  @override
  Widget build(BuildContext context) {
    if (albums.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.album, size: 60, color: AppColors.onSurface),
            SizedBox(height: 12),
            Text('No albums yet', style: TextStyle(color: AppColors.onSurface)),
          ],
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: Responsive.albumCrossAxisCount(context),
          crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.75),
      itemCount: albums.length,
      itemBuilder: (ctx, i) {
        final a = albums[i];
        return GestureDetector(
          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => AlbumDetailScreen(album: a))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: CoverArt(path: a.coverPath, size: double.infinity, borderRadius: 8)),
              const SizedBox(height: 8),
              Text(a.title, style: TextStyle(color: AppColors.onBackground, fontWeight: FontWeight.w500, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(a.artist, style: TextStyle(color: AppColors.onSurface, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ).animate().fadeIn(delay: (i * 50).ms, duration: 300.ms);
      },
    );
  }
}
