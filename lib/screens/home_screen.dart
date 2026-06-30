import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:video_player/video_player.dart';
import '../app.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/cover_art.dart';
import '../widgets/song_tile.dart';
import 'add_song_screen.dart';
import 'album_detail_screen.dart';
import 'liked_songs_screen.dart';
import 'playlist_detail_screen.dart';
import 'settings_screen.dart';

enum SongSort { recent, title, artist, mostPlayed }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SongSort _sort = SongSort.recent;
  VideoPlayerController? _bgVideoCtrl;
  String? _loadedBgVideo;

  @override
  void dispose() {
    _bgVideoCtrl?.dispose();
    super.dispose();
  }

  // Init video background sesuai pengaturan.
  // [source] bisa berupa path file (custom user) atau asset:// prefix untuk preset.
  Future<void> _syncVideoBg(String? source) async {
    if (source == _loadedBgVideo) return;
    final old = _bgVideoCtrl;
    if (source == null) {
      _bgVideoCtrl = null;
      _loadedBgVideo = null;
      await old?.dispose();
      if (mounted) setState(() {});
      return;
    }
    try {
      final VideoPlayerController ctrl;
      if (source.startsWith('asset://')) {
        final assetPath = source.substring('asset://'.length);
        ctrl = VideoPlayerController.asset(
          assetPath,
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      } else {
        ctrl = VideoPlayerController.file(
          File(source),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      }
      await ctrl.initialize();
      ctrl.setLooping(true);
      ctrl.setVolume(0);
      await ctrl.play();
      _bgVideoCtrl = ctrl;
      _loadedBgVideo = source;
      await old?.dispose();
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Error init home bg video: $e');
      // Tandai source ini sudah dicoba agar build() tidak memanggil _syncVideoBg
      // berulang tiap frame (rebuild-loop/freeze) saat video gagal dimuat.
      _loadedBgVideo = source;
      if (mounted) setState(() {});
    }
  }

  List<Song> _sortedSongs(List<Song> songs) {
    final list = List<Song>.from(songs);
    switch (_sort) {
      case SongSort.recent:
        list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      case SongSort.title:
        list.sort((a, b) =>
            a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case SongSort.artist:
        list.sort((a, b) =>
            a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
      case SongSort.mostPlayed:
        list.sort((a, b) => b.playCount.compareTo(a.playCount));
    }
    return list;
  }

  String get _sortLabel {
    switch (_sort) {
      case SongSort.recent:
        return 'Terbaru';
      case SongSort.title:
        return 'Judul';
      case SongSort.artist:
        return 'Artis';
      case SongSort.mostPlayed:
        return 'Terbanyak';
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final player = context.watch<PlayerProvider>();
    final tp = context.watch<ThemeProvider>();

    final isTablet = Responsive.isTablet(context);
    final hp = Responsive.horizontalPadding(context);
    final sortedSongs = _sortedSongs(library.songs);

    // Sync video background — kalau aktif & ada custom file pakai file,
    // kalau aktif tanpa file pakai preset asset bawaan
    String? wantedVideo;
    if (tp.homeVideoActive) {
      wantedVideo = tp.homeVideoPath ??
          'asset://${ThemeProvider.defaultPresetVideoAsset}';
    }
    if (wantedVideo != _loadedBgVideo) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _syncVideoBg(wantedVideo));
    }
    final hasVideoBg = _bgVideoCtrl != null && _bgVideoCtrl!.value.isInitialized;
    final hasPhotoBg = tp.homeBgPhotoActive && tp.homeBgPhotoPath != null;
    final hasBg = hasVideoBg || hasPhotoBg;

    // Warna teks: kalau ada bg → pakai overlay color (default putih, bisa custom user)
    final overlayColor = tp.effectiveHomeOverlayText;
    final textColor = hasBg ? overlayColor : AppColors.onBackground;
    final subColor =
        hasBg ? overlayColor.withValues(alpha: 0.7) : AppColors.onSurface;

    final scaffold = Scaffold(
      backgroundColor:
          hasBg ? Colors.transparent : AppColors.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor:
                hasBg ? Colors.black.withValues(alpha: 0.4) : AppColors.background,
            expandedHeight: 60,
            title: Text('Good listening',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: textColor)),
            actions: [
              Showcase(
                key: TourKeys.addBtn,
                title: 'Tambah Lagu',
                description:
                    'Tap di sini untuk import file MP3 dari HP atau download dari YouTube.',
                child: IconButton(
                  icon: Icon(Icons.add, color: textColor),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const AddSongScreen())),
                ),
              ),
              Showcase(
                key: TourKeys.settingsBtn,
                title: 'Pengaturan',
                description:
                    'Atur tema, sleep timer, equalizer, backup data, dan banyak lagi.',
                child: IconButton(
                  icon: Icon(Icons.settings_outlined, color: textColor),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const SettingsScreen())),
                ),
              ),
            ],
          ),
          if (library.isLoading)
            SliverFillRemaining(
                child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary)))
          else if (library.songs.isEmpty)
            SliverFillRemaining(
              child: _EmptyState(
                onAdd: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AddSongScreen())),
              ),
            )
          else ...[
            // ── Liked Songs shortcut ───────────────────────────────────────
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hp, 16, hp, 0),
              sliver: SliverToBoxAdapter(
                child: Consumer<LibraryProvider>(
                  builder: (_, lib, __) {
                    final favs = lib.favoriteSongs;
                    // Cover custom > lagu favorit pertama yang punya cover
                    String? favCover = lib.likedCoverPath;
                    if (favCover == null) {
                      for (final s in favs) {
                        if (s.coverPath != null) {
                          favCover = s.coverPath;
                          break;
                        }
                      }
                    }
                    return Showcase(
                      key: TourKeys.favCard,
                      title: 'Lagu Favorit',
                      description:
                          'Tap ♥ pada lagu untuk menandai favorit. Semua favorit muncul di sini.',
                      child: GestureDetector(
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const LikedSongsScreen())),
                      child: Container(
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          children: [
                            // Cover: gambar lagu favorit, atau icon hati jika belum ada
                            ClipRRect(
                              borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(6)),
                              child: favCover != null
                                  ? Stack(
                                      children: [
                                        CoverArt(
                                            path: favCover,
                                            size: 56,
                                            borderRadius: 0),
                                        // Overlay hati transparan di pojok
                                        Positioned(
                                          right: 3,
                                          bottom: 3,
                                          child: Icon(Icons.favorite,
                                              color: Colors.redAccent
                                                  .withValues(alpha: 0.9),
                                              size: 14),
                                        ),
                                      ],
                                    )
                                  : Container(
                                      width: 56,
                                      height: 56,
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color(0xFF1a237e),
                                            Color(0xFF3949ab)
                                          ],
                                        ),
                                      ),
                                      child: const Icon(Icons.favorite,
                                          color: Colors.redAccent, size: 24),
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Lagu Favorit  •  ${favs.length} lagu',
                              style: TextStyle(
                                  color: textColor,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600),
                            ),
                            const Spacer(),
                            Icon(Icons.chevron_right,
                                color: subColor, size: 20),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    ),
                    );
                  },
                ),
              ),
            ),

            // ── Recently Added — grid compact 2 kolom (Spotify style) ──────
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hp, 20, hp, 12),
              sliver: SliverToBoxAdapter(
                child: Text('Recently Added',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(color: textColor))
                    .animate().fadeIn(duration: 300.ms),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: hp),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: isTablet ? 3 : 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 56, // tinggi compact card
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) {
                    final song = library.songs[i];
                    return GestureDetector(
                      onTap: () =>
                          player.playQueue(library.songs, startIndex: i),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          children: [
                            // Cover art
                            ClipRRect(
                              borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(6)),
                              child: CoverArt(
                                  path: song.coverPath,
                                  size: 56,
                                  borderRadius: 0),
                            ),
                            const SizedBox(width: 10),
                            // Judul
                            Expanded(
                              child: Text(
                                song.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: textColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                        ),
                      ),
                    ).animate()
                        .fadeIn(delay: (i * 40).ms, duration: 250.ms);
                  },
                  childCount: library.songs.take(isTablet ? 12 : 8).length,
                ),
              ),
            ),

            // ── Playlist ───────────────────────────────────────────────────
            if (library.playlists.isNotEmpty) ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hp, 24, hp, 12),
                sliver: SliverToBoxAdapter(
                  child: Text('Playlist Kamu',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: textColor)),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 184,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: hp),
                    itemCount: library.playlists.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (ctx, i) {
                      final p = library.playlists[i];
                      return GestureDetector(
                        onTap: () => Navigator.push(
                            ctx,
                            MaterialPageRoute(
                                builder: (_) =>
                                    PlaylistDetailScreen(playlist: p))),
                        child: SizedBox(
                          width: 130,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: CoverArt(
                                    path: p.coverPath,
                                    size: 130,
                                    borderRadius: 8),
                              ),
                              const SizedBox(height: 8),
                              Text(p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: textColor,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                              Text('Playlist',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: subColor,
                                      fontSize: 11)),
                            ],
                          ),
                        ),
                      ).animate().fadeIn(delay: (i * 50).ms, duration: 300.ms);
                    },
                  ),
                ),
              ),
            ],

            // ── Album ──────────────────────────────────────────────────────
            if (library.albums.isNotEmpty) ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hp, 24, hp, 12),
                sliver: SliverToBoxAdapter(
                  child: Text('Album',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: textColor)),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 184,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: hp),
                    itemCount: library.albums.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (ctx, i) {
                      final a = library.albums[i];
                      return GestureDetector(
                        onTap: () => Navigator.push(
                            ctx,
                            MaterialPageRoute(
                                builder: (_) => AlbumDetailScreen(album: a))),
                        child: SizedBox(
                          width: 130,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: CoverArt(
                                    path: a.coverPath,
                                    size: 130,
                                    borderRadius: 8),
                              ),
                              const SizedBox(height: 8),
                              Text(a.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: textColor,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                              Text(a.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: subColor,
                                      fontSize: 11)),
                            ],
                          ),
                        ),
                      ).animate().fadeIn(delay: (i * 50).ms, duration: 300.ms);
                    },
                  ),
                ),
              ),
            ],

            // ── All Songs ─────────────────────────────────────────────────
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hp, 24, hp, 8),
              sliver: SliverToBoxAdapter(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Showcase(
                      key: TourKeys.songList,
                      title: 'Daftar Lagu',
                      description:
                          'Semua lagumu di sini. Tap untuk putar, ♥ untuk favorit, ⋮ untuk edit/hapus.',
                      child: Text('All Songs',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(color: textColor)),
                    ),
                    Row(
                      children: [
                        // Tombol Sort
                        PopupMenuButton<SongSort>(
                          color: AppColors.surfaceVariant,
                          onSelected: (s) => setState(() => _sort = s),
                          child: Row(
                            children: [
                              Icon(Icons.sort, color: subColor, size: 18),
                              const SizedBox(width: 4),
                              Text(_sortLabel,
                                  style: TextStyle(
                                      color: subColor, fontSize: 12)),
                            ],
                          ),
                          itemBuilder: (_) => [
                            _sortItem(SongSort.recent, 'Terbaru'),
                            _sortItem(SongSort.title, 'Judul (A-Z)'),
                            _sortItem(SongSort.artist, 'Artis (A-Z)'),
                            _sortItem(SongSort.mostPlayed, 'Terbanyak Diputar'),
                          ],
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => player.playQueue(sortedSongs),
                          child: Text('Shuffle All',
                              style: TextStyle(color: AppColors.primary)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            isTablet
                ? SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: hp),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 0,
                        mainAxisExtent: 72,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (ctx, i) => SongTile(
                          song: sortedSongs[i],
                          queue: sortedSongs,
                          index: i,
                          overrideTextColor: hasBg ? overlayColor : null,
                        ),
                        childCount: sortedSongs.length,
                      ),
                    ),
                  )
                : SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (ctx, i) => SongTile(
                        song: sortedSongs[i],
                        queue: sortedSongs,
                        index: i,
                        overrideTextColor: hasBg ? overlayColor : null,
                      ),
                      childCount: sortedSongs.length,
                    ),
                  ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
          ],
        ],
      ),
    );

    // Bungkus dengan Stack agar background terlihat di belakang konten
    if (!hasBg) return scaffold;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Background — video atau foto
        Positioned.fill(
          child: hasVideoBg
              ? FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _bgVideoCtrl!.value.size.width,
                    height: _bgVideoCtrl!.value.size.height,
                    child: VideoPlayer(_bgVideoCtrl!),
                  ),
                )
              : Image.file(
                  File(tp.homeBgPhotoPath!),
                  fit: BoxFit.cover,
                  // Decode selebar layar, bukan resolusi penuh foto.
                  cacheWidth: (MediaQuery.sizeOf(context).width *
                          MediaQuery.devicePixelRatioOf(context))
                      .round(),
                  filterQuality: FilterQuality.low,
                  errorBuilder: (_, __, ___) =>
                      Container(color: AppColors.background),
                ),
        ),
        // Overlay gelap agar konten tetap terbaca
        Positioned.fill(
          child: Container(color: Colors.black.withValues(alpha: 0.55)),
        ),
        // Scaffold dengan background transparan
        scaffold,
      ],
    );
  }

  PopupMenuItem<SongSort> _sortItem(SongSort value, String label) =>
      PopupMenuItem(
        value: value,
        child: Row(
          children: [
            if (_sort == value)
              Icon(Icons.check, color: AppColors.primary, size: 16)
            else
              const SizedBox(width: 16),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    color: _sort == value
                        ? AppColors.primary
                        : AppColors.onBackground)),
          ],
        ),
      );
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.library_music_outlined,
              size: 80, color: AppColors.onSurface),
          const SizedBox(height: 16),
          Text('Your library is empty',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.onBackground)),
          const SizedBox(height: 8),
          Text('Add your music files to get started',
              style: TextStyle(color: AppColors.onSurface)),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('Add Songs'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms).scale(begin: const Offset(0.9, 0.9));
  }
}
