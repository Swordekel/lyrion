import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../services/backup_service.dart';
import '../services/file_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_player_bar.dart';
import '../widgets/cover_art.dart';
import '../widgets/song_tile.dart';
import 'package:flutter/services.dart';
import '../services/share_service.dart';
import '../services/auth_service.dart';
import '../services/cloud_service.dart';
import 'login_screen.dart';

class PlaylistDetailScreen extends StatefulWidget {
  final Playlist playlist;
  const PlaylistDetailScreen({super.key, required this.playlist});

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  List<Song> _songs = [];
  bool _loading = true;
  late Playlist _playlist;

  @override
  void initState() {
    super.initState();
    _playlist = widget.playlist;
    _load();
  }

  Future<void> _load() async {
    final List<Song> songs;
    if (_playlist.id == -1) {
      songs = context.read<LibraryProvider>().songs;
    } else if (_playlist.id == -2) {
      songs = await context.read<LibraryProvider>().getMostPlayed(limit: 100);
    } else if (_playlist.id == -3) {
      songs = await context.read<LibraryProvider>().getRecentlyPlayed(limit: 100);
    } else {
      songs = await context.read<LibraryProvider>().getPlaylistSongs(_playlist.id!);
    }
    setState(() {
      _songs = songs;
      _loading = false;
    });
  }

  // ── Edit Playlist ──────────────────────────────────────────────────────────
  void _showEditDialog() {
    final isSmart = _playlist.id! < 0;
    final nameCtrl = TextEditingController(text: _playlist.name);
    final descCtrl = TextEditingController(text: _playlist.description ?? '');
    String? coverPath = _playlist.coverPath;
    final fileService = FileService();

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
              left: 20, right: 20, top: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                    color: AppColors.onSurface,
                    borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 16),
              Text(isSmart ? 'Edit Sampul' : 'Edit Playlist',
                  style: TextStyle(
                      color: AppColors.onBackground,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              // Cover
              GestureDetector(
                onTap: () async {
                  final path = await fileService.pickAndCopyImage();
                  if (path != null) setModal(() => coverPath = path);
                },
                child: Stack(
                  children: [
                    CoverArt(
                      path: coverPath,
                      size: 100,
                      borderRadius: 10,
                      smartId: _playlist.id,
                    ),
                    Positioned(
                      bottom: 0, right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                            color: AppColors.primary, shape: BoxShape.circle),
                        child: const Icon(Icons.edit,
                            color: Colors.white, size: 14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (!isSmart) ...[
                _field(nameCtrl, 'Nama playlist'),
                const SizedBox(height: 10),
                _field(descCtrl, 'Deskripsi (opsional)'),
                const SizedBox(height: 16),
              ],
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    if (isSmart) {
                      await context
                          .read<LibraryProvider>()
                          .setSmartPlaylistCover(_playlist.id!, coverPath);
                      final updated = _playlist.copyWith(coverPath: coverPath);
                      setState(() => _playlist = updated);
                    } else {
                      if (nameCtrl.text.trim().isEmpty) return;
                      final updated = _playlist.copyWith(
                        name: nameCtrl.text.trim(),
                        description: descCtrl.text.trim().isEmpty
                            ? null
                            : descCtrl.text.trim(),
                        coverPath: coverPath,
                      );
                      await context.read<LibraryProvider>().updatePlaylist(updated);
                      setState(() => _playlist = updated);
                    }
                    if (mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Simpan',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ── Hapus Playlist ─────────────────────────────────────────────────────────
  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Text('Hapus Playlist',
            style: TextStyle(color: AppColors.onBackground)),
        content: Text(
            'Yakin ingin menghapus "${_playlist.name}"? Lagu tidak akan terhapus.',
            style: TextStyle(color: AppColors.onSurface)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Batal',
                style: TextStyle(color: AppColors.onSurface)),
          ),
          TextButton(
            onPressed: () async {
              await context
                  .read<LibraryProvider>()
                  .deletePlaylist(_playlist.id!);
              if (mounted) {
                Navigator.pop(context); // close dialog
                Navigator.pop(context); // back to library
              }
            },
            child: Text('Hapus',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
  }

  // ── Export Playlist (untuk dibagikan ke user lain) ────────────────────────
  Future<void> _exportPlaylist({bool metadataOnly = false}) async {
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
                Text('Membungkus playlist...',
                    style: TextStyle(color: AppColors.onBackground)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final svc = BackupService();
      final zipPath =
          await svc.exportPlaylistById(_playlist.id!, _playlist.name, metadataOnly: metadataOnly);
      if (mounted) Navigator.pop(context);

      final size = File(zipPath).lengthSync();
      final String sizeStr;
      if (size > 1024 * 1024) {
        sizeStr = '${(size / 1024 / 1024).toStringAsFixed(1)} MB';
      } else {
        sizeStr = '${(size / 1024).toStringAsFixed(1)} KB';
      }
      if (!mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceVariant,
          title: Row(
            children: [
              Icon(Icons.check_circle,
                  color: AppColors.primary, size: 22),
              const SizedBox(width: 8),
              Text('Playlist Siap Dibagikan',
                  style: TextStyle(
                      color: AppColors.onBackground, fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Playlist "${_playlist.name}" ($sizeStr) berhasil diekspor.',
                  style: TextStyle(color: AppColors.onBackground)),
              const SizedBox(height: 12),
              Text('Tersimpan di:',
                  style: TextStyle(
                      color: AppColors.onSurface, fontSize: 12)),
              const SizedBox(height: 4),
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
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(
        content: Text('Gagal export: $e'),
        backgroundColor: Colors.redAccent,
      ));
    }
  }

  void _showShareMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40, height: 4,
            decoration: BoxDecoration(
              color: AppColors.onSurface,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Bagikan Playlist',
            style: TextStyle(
              color: AppColors.onBackground,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: Icon(Icons.cloud_upload_outlined, color: AppColors.primary),
            title: Text('Unggah ke Komunitas Cloud', style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text('Bagikan playlist ini secara publik di Lyrion Cloud', style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () async {
              Navigator.pop(ctx);
              final user = AuthService().currentUser;
              if (user == null) {
                _showLoginPrompt();
                return;
              }
              _uploadToCloud();
            },
          ),
          Divider(height: 1, color: AppColors.divider),
          ListTile(
            leading: Icon(Icons.link, color: AppColors.primary),
            title: Text('Salin Tautan Berbagi (Teks Instan)', style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text('Bagikan daftar lagu via teks chat tanpa mengirim file', style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () async {
              Navigator.pop(ctx);
              final token = await ShareService().generatePlaylistShareToken(_playlist.id!);
              if (token != null) {
                await Clipboard.setData(ClipboardData(text: token));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Tautan berbagi berhasil disalin ke Clipboard!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } else {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Gagal membuat tautan berbagi.'),
                      backgroundColor: Colors.redAccent,
                    ),
                  );
                }
              }
            },
          ),
          Divider(height: 1, color: AppColors.divider),
          ListTile(
            leading: Icon(Icons.cloud_done_outlined, color: AppColors.primary),
            title: Text('Bagikan ZIP Ringan (Sangat Hemat Memori)', style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text('Hanya membagikan metadata & lirik (.lrc)', style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () {
              Navigator.pop(ctx);
              _exportPlaylist(metadataOnly: true);
            },
          ),
          Divider(height: 1, color: AppColors.divider),
          ListTile(
            leading: Icon(Icons.folder_zip_outlined, color: AppColors.primary),
            title: Text('Bagikan ZIP Lengkap (Ukuran Besar)', style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text('Menyertakan semua file musik (.m4a) & video latar belakang', style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () {
              Navigator.pop(ctx);
              _exportPlaylist(metadataOnly: false);
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  void _showLoginPrompt() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Text('Login Diperlukan', style: TextStyle(color: AppColors.onBackground)),
        content: Text('Anda harus masuk/login terlebih dahulu untuk mengunggah kontribusi ke komunitas.', style: TextStyle(color: AppColors.onSurface)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Batal', style: TextStyle(color: AppColors.onSurface)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Masuk', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _uploadToCloud() async {
    // Cek dulu apakah playlist ini sudah pernah di-upload user
    Map<String, dynamic>? existing;
    if (_playlist.id != null) {
      existing = await CloudService().findExistingContribution(
        type: 'playlist',
        localId: _playlist.id!,
      );
    }

    bool isUpdate = false;
    if (existing != null && mounted) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceVariant,
          title: Row(
            children: [
              Icon(Icons.cloud_done_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              Text('Sudah Pernah Diunggah',
                  style: TextStyle(color: AppColors.onBackground, fontSize: 16)),
            ],
          ),
          content: Text(
            'Playlist "${_playlist.name}" sudah pernah Anda unggah ke komunitas. '
            'Ingin memperbarui unggahan tersebut atau membuat unggahan baru?',
            style: TextStyle(color: AppColors.onSurface, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'),
              child: Text('Batal', style: TextStyle(color: AppColors.onSurface)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'new'),
              child: Text('Buat Baru', style: TextStyle(color: AppColors.primary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, 'update'),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
              child: const Text('Update', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (choice == null || choice == 'cancel') return;
      isUpdate = choice == 'update';
    }

    if (!mounted) return;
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
                Text(
                  isUpdate
                      ? 'Memperbarui unggahan...'
                      : 'Mengunggah ke komunitas...',
                  style: TextStyle(color: AppColors.onBackground),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final songDataList = <Map<String, dynamic>>[];
      for (final s in _songs) {
        // Sertakan isi lirik (.lrc) agar ikut terbagikan saat di-impor user lain.
        String? lrcContent;
        if (s.lrcPath != null) {
          final resolved = await FileService().resolvePath(s.lrcPath);
          if (resolved != null) lrcContent = await FileService().readLrc(resolved);
        }
        songDataList.add({
          'title': s.title,
          'artist': s.artist,
          'album': s.album,
          'filePath': s.filePath.startsWith('youtube:') ? s.filePath : (s.youtubeId != null ? 'youtube:${s.youtubeId}' : ''),
          'coverPath': s.coverPath != null && s.coverPath!.startsWith('http') ? s.coverPath : null,
          'videoPath': s.videoPath != null && s.videoPath!.startsWith('youtube:') ? s.videoPath : (s.youtubeId != null ? 'youtube:${s.youtubeId}' : null),
          'duration': s.duration,
          'youtubeId': s.youtubeId,
          'lrc': lrcContent,
        });
      }

      if (isUpdate && existing != null) {
        await CloudService().updateContribution(
          docId: existing['id'] as String,
          name: _playlist.name,
          description: _playlist.description,
          songs: songDataList,
        );
      } else {
        await CloudService().uploadContribution(
          type: 'playlist',
          name: _playlist.name,
          description: _playlist.description,
          songs: songDataList,
          localId: _playlist.id,
        );
      }

      if (mounted) {
        Navigator.pop(context); // Tutup loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isUpdate
                ? 'Unggahan playlist berhasil diperbarui!'
                : 'Berhasil membagikan playlist ke komunitas!'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Tutup loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  // ── Tambah Lagu ────────────────────────────────────────────────────────────
  Future<void> _showAddSongsDialog() async {
    final library = context.read<LibraryProvider>();
    final allSongs = library.songs;
    final addedIds = _songs.map((s) => s.id).toSet();
    String searchQuery = '';

    await showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => StatefulBuilder(
        builder: (context, setModalState) {
          final filteredSongs = allSongs.where((song) {
            final title = song.title.toLowerCase();
            final artist = song.artist.toLowerCase();
            final q = searchQuery.toLowerCase();
            return title.contains(q) || artist.contains(q);
          }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            maxChildSize: 0.9,
            builder: (_, ctrl) => Column(
              children: [
                const SizedBox(height: 12),
                Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: AppColors.onSurface,
                        borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 12),
                Text('Tambah Lagu',
                    style: TextStyle(
                        color: AppColors.onBackground,
                        fontWeight: FontWeight.bold,
                        fontSize: 16)),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: TextField(
                    style: TextStyle(color: AppColors.onBackground),
                    decoration: InputDecoration(
                      hintText: 'Cari judul lagu atau artis...',
                      hintStyle: TextStyle(color: AppColors.onSurface.withValues(alpha: 0.6)),
                      prefixIcon: Icon(Icons.search, color: AppColors.onSurface),
                      filled: true,
                      fillColor: AppColors.surfaceVariant.withValues(alpha: 0.5),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (val) {
                      setModalState(() {
                        searchQuery = val;
                      });
                    },
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: ctrl,
                    itemCount: filteredSongs.length,
                    itemBuilder: (ctx, i) {
                      final song = filteredSongs[i];
                      final added = addedIds.contains(song.id);
                      return ListTile(
                        leading: CoverArt(path: song.coverPath, size: 44),
                        title: Text(song.title,
                            style: TextStyle(
                                color: AppColors.onBackground, fontSize: 13)),
                        subtitle: Text(song.artist,
                            style: TextStyle(
                                color: AppColors.onSurface, fontSize: 11)),
                        trailing: added
                            ? Icon(Icons.check, color: AppColors.primary)
                            : Icon(Icons.add, color: AppColors.onSurface),
                        onTap: added
                            ? null
                            : () async {
                                await library.addSongToPlaylist(
                                    _playlist.id!, song.id!);
                                addedIds.add(song.id);
                                setModalState(() {});
                                setState(() => _songs = [..._songs, song]);
                              },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const BottomPlayerBar(),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 280,
            pinned: true,
            backgroundColor: AppColors.background,
            actions: [
              if (_playlist.id! >= 0)
                IconButton(
                  icon: Icon(Icons.share_outlined,
                      color: AppColors.onBackground),
                  onPressed: _showShareMenu,
                  tooltip: 'Bagikan Playlist',
                ),
              IconButton(
                icon: Icon(Icons.edit, color: AppColors.onBackground),
                onPressed: _showEditDialog,
                tooltip: _playlist.id! < 0 ? 'Edit Sampul' : 'Edit Playlist',
              ),
              if (_playlist.id! >= 0)
                IconButton(
                  icon: Icon(Icons.delete_outline, color: AppColors.error),
                  onPressed: _confirmDelete,
                  tooltip: 'Hapus Playlist',
                ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.pin,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  CoverArt(
                      path: _playlist.coverPath,
                      size: double.infinity,
                      borderRadius: 0,
                      smartId: _playlist.id),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.3),
                          AppColors.background,
                        ],
                        stops: const [0.3, 0.7, 1.0],
                      ),
                    ),
                  ),
                  // Nama & deskripsi di pojok kiri bawah
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _playlist.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (_playlist.description != null &&
                            _playlist.description!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            _playlist.description!,
                            style: TextStyle(
                                color: AppColors.onSurface, fontSize: 13),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 2),
                        Text(
                          'Playlist',
                          style: TextStyle(color: AppColors.onSurface, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('${_songs.length} lagu',
                          style: TextStyle(
                              color: AppColors.onSurface, fontSize: 13)),
                      const Spacer(),
                      if (_songs.isNotEmpty)
                        ElevatedButton.icon(
                          onPressed: () => player.playQueue(_songs),
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: const Text('Putar Semua'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                          ),
                        ),
                      const SizedBox(width: 8),
                      if (_playlist.id! >= 0)
                        IconButton(
                          icon: Icon(Icons.add,
                              color: AppColors.onBackground),
                          onPressed: _showAddSongsDialog,
                          tooltip: 'Tambah Lagu',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            SliverFillRemaining(
                child: Center(
                    child: CircularProgressIndicator(
                        color: AppColors.primary)))
          else if (_songs.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.queue_music,
                        size: 60, color: AppColors.onSurface),
                    SizedBox(height: 12),
                    Text('Playlist kosong',
                        style: TextStyle(
                            color: AppColors.onSurface, fontSize: 15)),
                    SizedBox(height: 6),
                    Text('Tap + untuk menambah lagu',
                        style: TextStyle(
                            color: AppColors.onSurface, fontSize: 13)),
                  ],
                ),
              ),
            )
          else if (_playlist.id! < 0)
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (ctx, i) {
                  final song = _songs[i];
                  return SongTile(
                    song: song,
                    queue: _songs,
                    index: i,
                  );
                },
                childCount: _songs.length,
              ),
            )
          else
            SliverReorderableList(
              itemCount: _songs.length,
              onReorder: _onReorder,
              itemBuilder: (ctx, i) {
                final song = _songs[i];
                return Material(
                  key: ValueKey(song.id),
                  color: Colors.transparent,
                  child: Row(
                    children: [
                      Expanded(
                        child: SongTile(
                          song: song,
                          queue: _songs,
                          index: i,
                          onDelete: () async {
                            await context
                                .read<LibraryProvider>()
                                .removeSongFromPlaylist(
                                    _playlist.id!, song.id!);
                            setState(() => _songs.removeAt(i));
                          },
                        ),
                      ),
                      // Handle drag
                      ReorderableDragStartListener(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 12, left: 4),
                          child: Icon(Icons.drag_handle,
                              color: AppColors.onSurface),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // Simpan urutan baru ke database
  Future<void> _onReorder(int oldIndex, int newIndex) async {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final song = _songs.removeAt(oldIndex);
      _songs.insert(newIndex, song);
    });
    final ids = _songs.map((s) => s.id!).toList();
    await context.read<LibraryProvider>()
        .reorderPlaylistSongs(_playlist.id!, ids);
  }

  Widget _field(TextEditingController ctrl, String hint) => TextField(
        controller: ctrl,
        style: TextStyle(color: AppColors.onBackground),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.onSurface),
          filled: true,
          fillColor: AppColors.background,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide.none),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );
}
