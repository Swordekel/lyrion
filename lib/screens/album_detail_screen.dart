import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/album.dart';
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

class AlbumDetailScreen extends StatefulWidget {
  final Album album;
  const AlbumDetailScreen({super.key, required this.album});

  @override
  State<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends State<AlbumDetailScreen> {
  List<Song> _songs = [];
  bool _loading = true;
  late Album _album;

  @override
  void initState() {
    super.initState();
    _album = widget.album;
    _load();
  }

  Future<void> _load() async {
    final songs =
        await context.read<LibraryProvider>().getAlbumSongs(_album.id!);
    setState(() {
      _songs = songs;
      _loading = false;
    });
  }

  // ── Edit Album ─────────────────────────────────────────────────────────────
  void _showEditDialog() {
    final titleCtrl = TextEditingController(text: _album.title);
    final artistCtrl = TextEditingController(text: _album.artist);
    final yearCtrl =
        TextEditingController(text: _album.year?.toString() ?? '');
    String? coverPath = _album.coverPath;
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
              Text('Edit Album',
                  style: TextStyle(
                      color: AppColors.onBackground,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () async {
                  final path = await fileService.pickAndCopyImage();
                  if (path != null) setModal(() => coverPath = path);
                },
                child: Stack(
                  children: [
                    CoverArt(path: coverPath, size: 100, borderRadius: 10),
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
              _field(titleCtrl, 'Judul album'),
              const SizedBox(height: 10),
              _field(artistCtrl, 'Artis'),
              const SizedBox(height: 10),
              _field(yearCtrl, 'Tahun (opsional)',
                  keyboard: TextInputType.number),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    final updated = _album.copyWith(
                      title: titleCtrl.text.trim(),
                      artist: artistCtrl.text.trim().isEmpty
                          ? 'Unknown Artist'
                          : artistCtrl.text.trim(),
                      coverPath: coverPath,
                      year: int.tryParse(yearCtrl.text),
                    );
                    await context
                        .read<LibraryProvider>()
                        .updateAlbum(updated);
                    setState(() => _album = updated);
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

  // ── Hapus Album ────────────────────────────────────────────────────────────
  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Text('Hapus Album',
            style: TextStyle(color: AppColors.onBackground)),
        content: Text(
            'Yakin ingin menghapus "${_album.title}"? Lagu tidak akan terhapus.',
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
                  .deleteAlbum(_album.id!);
              if (mounted) {
                Navigator.pop(context);
                Navigator.pop(context);
              }
            },
            child: Text('Hapus',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
  }

  // ── Export Album (untuk dibagikan ke user lain) ───────────────────────────
  Future<void> _exportAlbum({bool metadataOnly = false}) async {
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
                Text('Membungkus album...',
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
          await svc.exportAlbumById(_album.id!, _album.title, metadataOnly: metadataOnly);
      if (mounted) Navigator.pop(context); // tutup loading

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
              Text('Album Siap Dibagikan',
                  style: TextStyle(
                      color: AppColors.onBackground, fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Album "${_album.title}" ($sizeStr) berhasil diekspor.',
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
            'Bagikan Album',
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
            subtitle: Text('Bagikan album ini secara publik di Lyrion Cloud', style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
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
              final token = await ShareService().generateAlbumShareToken(_album.id!);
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
              _exportAlbum(metadataOnly: true);
            },
          ),
          Divider(height: 1, color: AppColors.divider),
          ListTile(
            leading: Icon(Icons.folder_zip_outlined, color: AppColors.primary),
            title: Text('Bagikan ZIP Lengkap (Ukuran Besar)', style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text('Menyertakan semua file musik (.m4a) & video latar belakang', style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () {
              Navigator.pop(ctx);
              _exportAlbum(metadataOnly: false);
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
    // Cek dulu apakah album ini sudah pernah di-upload user
    Map<String, dynamic>? existing;
    if (_album.id != null) {
      existing = await CloudService().findExistingContribution(
        type: 'album',
        localId: _album.id!,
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
            'Album "${_album.title}" sudah pernah Anda unggah ke komunitas. '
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
          name: _album.title,
          artist: _album.artist,
          songs: songDataList,
        );
      } else {
        await CloudService().uploadContribution(
          type: 'album',
          name: _album.title,
          artist: _album.artist,
          songs: songDataList,
          localId: _album.id,
        );
      }

      if (mounted) {
        Navigator.pop(context); // Tutup loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isUpdate
                ? 'Unggahan album berhasil diperbarui!'
                : 'Berhasil membagikan album ke komunitas!'),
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

  // ── Tambah Lagu ke Album ───────────────────────────────────────────────────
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
                Text('Tambah Lagu ke Album',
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
                                final updated = song.copyWith(albumId: _album.id);
                                await library.updateSong(updated);
                                addedIds.add(song.id);
                                setModalState(() {});
                                setState(() => _songs = [..._songs, updated]);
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
            expandedHeight: 300,
            pinned: true,
            backgroundColor: AppColors.background,
            actions: [
              IconButton(
                icon: Icon(Icons.share_outlined,
                    color: AppColors.onBackground),
                onPressed: _showShareMenu,
                tooltip: 'Bagikan Album',
              ),
              IconButton(
                icon: Icon(Icons.edit, color: AppColors.onBackground),
                onPressed: _showEditDialog,
                tooltip: 'Edit Album',
              ),
              IconButton(
                icon: Icon(Icons.delete_outline, color: AppColors.error),
                onPressed: _confirmDelete,
                tooltip: 'Hapus Album',
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.pin,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  CoverArt(
                      path: _album.coverPath,
                      size: double.infinity,
                      borderRadius: 0),
                  // Gradient gelap dari bawah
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
                  // Nama & artis di pojok kiri bawah
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _album.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _album.artist,
                          style: TextStyle(
                            color: AppColors.onSurface,
                            fontSize: 14,
                          ),
                        ),
                        if (_album.year != null)
                          Text(
                            'Album  •  ${_album.year}',
                            style: TextStyle(
                              color: AppColors.onSurface,
                              fontSize: 12,
                            ),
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
              child: Row(
                children: [
                  Text('${_songs.length} lagu',
                      style: TextStyle(
                          color: AppColors.onSurface, fontSize: 13)),
                  const Spacer(),
                  if (_songs.isNotEmpty)
                    ElevatedButton.icon(
                      onPressed: () => player.playQueue(_songs),
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text('Putar'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                      ),
                    ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Icon(Icons.playlist_add,
                        color: AppColors.onBackground),
                    onPressed: _showAddSongsDialog,
                    tooltip: 'Tambah Lagu',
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
                    Icon(Icons.album, size: 60, color: AppColors.onSurface),
                    SizedBox(height: 12),
                    Text('Album kosong',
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
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (ctx, i) => SongTile(
                  song: _songs[i],
                  queue: _songs,
                  index: i,
                ),
                childCount: _songs.length,
              ),
            ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController ctrl, String hint,
          {TextInputType? keyboard}) =>
      TextField(
        controller: ctrl,
        keyboardType: keyboard,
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
