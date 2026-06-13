import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../services/cloud_service.dart';
import '../theme/app_theme.dart';
import 'public_profile_screen.dart';

/// Halaman detail kontribusi komunitas — tampilkan isi playlist/album publik
/// dengan list lagu, info kreator, deskripsi, dan tombol Impor.
class ContributionDetailScreen extends StatefulWidget {
  final Map<String, dynamic> item;
  const ContributionDetailScreen({super.key, required this.item});

  @override
  State<ContributionDetailScreen> createState() =>
      _ContributionDetailScreenState();
}

class _ContributionDetailScreenState extends State<ContributionDetailScreen> {
  bool _importing = false;
  final _cloudService = CloudService();

  Map<String, dynamic> get item => widget.item;

  String get _name => item['name'] as String? ?? 'Kontribusi';
  String get _description => item['description'] as String? ?? '';
  String get _type => item['type'] as String? ?? 'playlist';
  String get _artist => item['artist'] as String? ?? 'Unknown Artist';
  String get _creator =>
      item['creatorName'] as String? ?? 'Pengguna';
  String get _creatorId => item['creatorId'] as String? ?? '';
  List<Map<String, dynamic>> get _songs =>
      (item['songs'] as List?)?.cast<Map<String, dynamic>>() ?? [];
  int get _downloads => (item['downloadsCount'] as num?)?.toInt() ?? 0;

  bool get _isPlaylist => _type == 'playlist';

  String? _coverFromFirstSong() {
    for (final s in _songs) {
      final cp = s['coverPath'] as String?;
      if (cp != null && cp.startsWith('http')) return cp;
      final yid = s['youtubeId'] as String?;
      if (yid != null && yid.isNotEmpty) {
        return 'https://img.youtube.com/vi/$yid/0.jpg';
      }
    }
    return null;
  }

  Future<void> _importContribution() async {
    if (_songs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Kontribusi tidak berisi lagu.'),
        backgroundColor: AppColors.error,
      ));
      return;
    }

    final library = context.read<LibraryProvider>();
    setState(() => _importing = true);
    try {
      if (_isPlaylist) {
        final playlist = await library.createPlaylist(_name,
            description: _description);
        await library.importSongsFromText(_songs, playlistId: playlist.id);
      } else {
        final album = await library.createAlbum(_name, _artist,
            year: DateTime.now().year);
        await library.importSongsFromText(_songs, albumId: album.id);
      }
      final id = item['id'] as String?;
      if (id != null) await _cloudService.incrementDownload(id);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('🎉 Berhasil mengimpor "$_name" ke Library Anda!'),
        backgroundColor: AppColors.primary,
      ));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Gagal mengimpor: $e'),
        backgroundColor: AppColors.error,
      ));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final coverUrl = _coverFromFirstSong();
    final gradientColors = _isPlaylist
        ? [const Color(0xFF8A2387), const Color(0xFFE94057)]
        : [const Color(0xFF00B4DB), const Color(0xFF0083B0)];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          // ── Header: cover besar + nama + creator ──
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            backgroundColor: AppColors.background,
            iconTheme: IconThemeData(color: AppColors.onBackground),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (coverUrl != null)
                    Image.network(
                      coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: gradientColors,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                    ),
                  // Gradient gelap agar teks terbaca
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          AppColors.background.withValues(alpha: 0.85),
                          AppColors.background,
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: AppColors.primary
                                    .withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            _isPlaylist ? 'PLAYLIST PUBLIK' : 'ALBUM PUBLIK',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _name,
                          style: TextStyle(
                            color: AppColors.onBackground,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            shadows: const [
                              Shadow(
                                  color: Colors.black,
                                  blurRadius: 8,
                                  offset: Offset(0, 1)),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Info section ──
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Creator (tap untuk buka profil)
                  GestureDetector(
                    onTap: _creatorId.isEmpty
                        ? null
                        : () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PublicProfileScreen(
                                  uid: _creatorId,
                                  fallbackName: _creator,
                                ),
                              ),
                            ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: AppColors.surfaceVariant,
                          child: Text(
                            _creator.isNotEmpty
                                ? _creator[0].toUpperCase()
                                : 'U',
                            style: TextStyle(
                                color: AppColors.onBackground, fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('Dibuat oleh',
                            style: TextStyle(
                                color: AppColors.onSurface, fontSize: 12)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _creator,
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(Icons.chevron_right,
                            color: AppColors.onSurface, size: 16),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Description
                  if (_description.isNotEmpty) ...[
                    Text(
                      _description,
                      style: TextStyle(
                          color: AppColors.onSurface, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Stats row
                  Row(
                    children: [
                      _stat(Icons.music_note, '${_songs.length} Lagu'),
                      const SizedBox(width: 16),
                      _stat(Icons.file_download_outlined,
                          '$_downloads Unduhan'),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Import button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _importing ? null : _importContribution,
                      icon: _importing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                    AlwaysStoppedAnimation(Colors.white),
                              ),
                            )
                          : const Icon(Icons.file_download, size: 18),
                      label: Text(_importing
                          ? 'Mengimpor...'
                          : 'Impor ke Library Saya'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Section header ──
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                'Daftar Lagu',
                style: TextStyle(
                  color: AppColors.onBackground,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),

          // ── Songs list ──
          if (_songs.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(
                    'Tidak ada lagu di kontribusi ini',
                    style: TextStyle(color: AppColors.onSurface),
                  ),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (ctx, i) {
                  final s = _songs[i];
                  final title = s['title'] as String? ?? 'Tanpa Judul';
                  final artist = s['artist'] as String? ?? 'Unknown';
                  final yid = s['youtubeId'] as String?;
                  final cp = s['coverPath'] as String?;
                  final thumb = cp != null && cp.startsWith('http')
                      ? cp
                      : (yid != null && yid.isNotEmpty
                          ? 'https://img.youtube.com/vi/$yid/default.jpg'
                          : null);
                  final durMs = (s['duration'] as num?)?.toInt() ?? 0;

                  return ListTile(
                    leading: SizedBox(
                      width: 44,
                      height: 44,
                      child: thumb != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.network(
                                thumb,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _placeholder(),
                              ),
                            )
                          : _placeholder(),
                    ),
                    title: Text(
                      title,
                      style: TextStyle(
                          color: AppColors.onBackground, fontSize: 14),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      artist,
                      style: TextStyle(
                          color: AppColors.onSurface, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: durMs > 0
                        ? Text(
                            _formatDuration(durMs),
                            style: TextStyle(
                                color: AppColors.onSurface, fontSize: 11),
                          )
                        : null,
                  ).animate().fadeIn(
                      delay: (i * 30).ms, duration: 250.ms);
                },
                childCount: _songs.length,
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    );
  }

  Widget _placeholder() => Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(Icons.music_note,
            color: AppColors.onSurface, size: 22),
      );

  Widget _stat(IconData icon, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.onSurface, size: 14),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
        ],
      );

  String _formatDuration(int ms) {
    final total = Duration(milliseconds: ms);
    final m = total.inMinutes;
    final s = total.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
