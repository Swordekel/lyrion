import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import '../app.dart';
import '../providers/library_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import '../widgets/song_tile.dart';
import 'album_detail_screen.dart';
import 'playlist_detail_screen.dart';
import 'online_search_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with SingleTickerProviderStateMixin {
  final _ctrl = TextEditingController();
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final q = _ctrl.text.trim().toLowerCase();

    // Filter albums & playlists berdasarkan query
    final albums = q.isEmpty
        ? library.albums
        : library.albums
            .where((a) =>
                a.title.toLowerCase().contains(q) ||
                a.artist.toLowerCase().contains(q))
            .toList();

    final playlists = q.isEmpty
        ? library.playlists
        : library.playlists
            .where((p) => p.name.toLowerCase().contains(q))
            .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Cari'),
        actions: [
          Showcase(
            key: TourKeys.onlineBtn,
            title: 'Cari & Unduh Online',
            description:
                'Cari lagu langsung dari YouTube & download audio + video background.',
            child: IconButton(
              icon: const Icon(Icons.cloud_download_outlined),
              tooltip: 'Cari & Unduh Online',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OnlineSearchScreen()),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Showcase(
            key: TourKeys.searchTabs,
            title: 'Filter Pencarian',
            description:
                'Pilih kategori: cari di Lagu, Album, atau Playlist kamu.',
            child: TabBar(
              controller: _tabs,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.onSurface,
              indicatorColor: AppColors.primary,
              tabs: const [
                Tab(text: 'Lagu'),
                Tab(text: 'Album'),
                Tab(text: 'Playlist'),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Showcase(
              key: TourKeys.searchField,
              title: 'Kotak Pencarian',
              description:
                  'Ketik nama lagu, artis, album, atau playlist untuk filter library kamu.',
              child: TextField(
                controller: _ctrl,
              autofocus: true,
              style: TextStyle(color: AppColors.onBackground),
              onChanged: (q) {
                library.search(q);
                setState(() {});
              },
              decoration: InputDecoration(
                hintText: 'Cari lagu, album, playlist…',
                hintStyle: TextStyle(color: AppColors.onSurface),
                prefixIcon:
                    Icon(Icons.search, color: AppColors.onSurface),
                suffixIcon: _ctrl.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear,
                            color: AppColors.onSurface),
                        onPressed: () {
                          _ctrl.clear();
                          library.search('');
                          setState(() {});
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppColors.surfaceVariant,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 12),
              ),
            ),
            ),
          ),

          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                // ── Tab Lagu ──────────────────────────────────────────────
                _buildSongsTab(library),

                // ── Tab Album ─────────────────────────────────────────────
                _buildAlbumsTab(albums),

                // ── Tab Playlist ──────────────────────────────────────────
                _buildPlaylistsTab(playlists),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSongsTab(LibraryProvider library) {
    // Saat belum mengetik → tampilkan semua lagu. Saat mengetik → hasil pencarian.
    final isSearching = _ctrl.text.trim().isNotEmpty;
    final list = isSearching ? library.searchResults : library.songs;

    if (list.isEmpty) {
      return _emptyHint(isSearching
          ? 'Tidak ada lagu ditemukan'
          : 'Belum ada lagu di library');
    }
    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (ctx, i) => SongTile(
        song: list[i],
        queue: list,
        index: i,
      ),
    );
  }

  Widget _buildAlbumsTab(List albums) {
    if (albums.isEmpty) {
      return _emptyHint(_ctrl.text.isEmpty
          ? 'Belum ada album'
          : 'Tidak ada album ditemukan');
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.75,
      ),
      itemCount: albums.length,
      itemBuilder: (ctx, i) {
        final a = albums[i];
        return GestureDetector(
          onTap: () => Navigator.push(ctx,
              MaterialPageRoute(builder: (_) => AlbumDetailScreen(album: a))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                  child: CoverArt(
                      path: a.coverPath,
                      size: double.infinity,
                      borderRadius: 8)),
              const SizedBox(height: 6),
              Text(a.title,
                  style: TextStyle(
                      color: AppColors.onBackground,
                      fontWeight: FontWeight.w500,
                      fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              Text(a.artist,
                  style: TextStyle(
                      color: AppColors.onSurface, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlaylistsTab(List playlists) {
    if (playlists.isEmpty) {
      return _emptyHint(_ctrl.text.isEmpty
          ? 'Belum ada playlist'
          : 'Tidak ada playlist ditemukan');
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: playlists.length,
      itemBuilder: (ctx, i) {
        final p = playlists[i];
        return ListTile(
          onTap: () => Navigator.push(
              ctx,
              MaterialPageRoute(
                  builder: (_) => PlaylistDetailScreen(playlist: p))),
          leading: CoverArt(path: p.coverPath, size: 52, borderRadius: 6),
          title: Text(p.name,
              style: TextStyle(
                  color: AppColors.onBackground, fontWeight: FontWeight.w500)),
          subtitle: Text('Playlist',
              style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
          trailing: Icon(Icons.chevron_right, color: AppColors.onSurface),
        );
      },
    );
  }

  Widget _emptyHint(String msg) => Center(
        child: Text(msg,
            style: TextStyle(color: AppColors.onSurface, fontSize: 14)),
      );
}
