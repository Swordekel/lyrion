import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:showcaseview/showcaseview.dart';
import '../app.dart';
import '../services/cloud_service.dart';
import '../providers/library_provider.dart';
import '../theme/app_theme.dart';

import 'public_profile_screen.dart';
import 'contribution_detail_screen.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _cloudService = CloudService();
  final _searchController = TextEditingController();

  List<Map<String, dynamic>> _contributions = [];
  bool _isLoading = false;
  String _activeCategory = 'Semua'; // 'Semua', 'Playlist', 'Album'

  @override
  void initState() {
    super.initState();
    _loadContributions();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadContributions() async {
    setState(() => _isLoading = true);
    try {
      final list = await _cloudService.fetchContributions(
        search: _searchController.text,
      );
      for (final c in list) {
        debugPrint('[COMMUNITY_DEBUG] CONTRIBUTION: ${c['name']}');
        final songs = c['songs'] as List?;
        if (songs != null) {
          for (final s in songs) {
            debugPrint('[COMMUNITY_DEBUG]   SONG: ${s['title']} | coverPath: ${s['coverPath']} | youtubeId: ${s['youtubeId']}');
          }
        }
      }
      setState(() {
        _contributions = list;
      });
    } catch (e) {
      debugPrint('Error loading community contributions: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredContributions {
    if (_activeCategory == 'Semua') return _contributions;
    final type = _activeCategory.toLowerCase();
    return _contributions.where((c) => c['type'] == type).toList();
  }

  Future<void> _importContribution(Map<String, dynamic> item) async {
    final libraryProvider = Provider.of<LibraryProvider>(context, listen: false);

    final id = item['id'] as String;
    final name = item['name'] as String? ?? 'Kontribusi';
    final type = item['type'] as String? ?? 'playlist';
    final description = item['description'] as String? ?? '';
    final artist = item['artist'] as String? ?? 'Unknown Artist';
    final songs = (item['songs'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    if (songs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Gagal mengimpor: Kontribusi tidak berisi lagu.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (type == 'playlist') {
        final playlist = await libraryProvider.createPlaylist(name, description: description);
        await libraryProvider.importSongsFromText(songs, playlistId: playlist.id);
      } else {
        final album = await libraryProvider.createAlbum(name, artist, year: DateTime.now().year);
        await libraryProvider.importSongsFromText(songs, albumId: album.id);
      }

      // Increment download counter
      await _cloudService.incrementDownload(id);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('🎉 Berhasil mengimpor $type "$name" ke Library Anda!'),
            backgroundColor: AppColors.primary,
          ),
        );
        _loadContributions();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengimpor: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildUserAvatar({
    required String? avatarType,
    required String? premiumAvatarId,
    required String? avatarUrl,
    required String initial,
    double size = 24,
  }) {
    final radius = size / 2;
    if (avatarType == 'custom' && avatarUrl != null && avatarUrl.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: NetworkImage(avatarUrl),
        backgroundColor: AppColors.surfaceVariant,
      );
    } else if (avatarType == 'premium' && premiumAvatarId != null) {
      List<Color> colors;
      IconData icon;
      switch (premiumAvatarId) {
        case 'cyber_vinyl':
          colors = [const Color(0xFF8A2387), const Color(0xFFE94057)];
          icon = Icons.album;
          break;
        case 'retro_cassette':
          colors = [const Color(0xFFF7971E), const Color(0xFFFFD200)];
          icon = Icons.radio;
          break;
        case 'acoustic_sunrise':
          colors = [const Color(0xFFFF5F6D), const Color(0xFFFFC371)];
          icon = Icons.music_note;
          break;
        case 'electronic_neon':
          colors = [const Color(0xFF00B4DB), const Color(0xFF0083B0)];
          icon = Icons.graphic_eq;
          break;
        case 'lofi_chill':
          colors = [const Color(0xFF02AAB0), const Color(0xFF00CDAC)];
          icon = Icons.bedtime;
          break;
        case 'classic_piano':
          colors = [const Color(0xFF2C3E50), const Color(0xFF3498DB)];
          icon = Icons.volume_up;
          break;
        default:
          colors = [const Color(0xFF8A2387), const Color(0xFFE94057)];
          icon = Icons.album;
      }
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.72),
      );
    } else {
      return CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
        child: Text(
          initial.toUpperCase(),
          style: TextStyle(
            fontSize: size * 0.55,
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _filteredContributions;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Komunitas Lyrion'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadContributions,
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Showcase(
              key: TourKeys.commSearch,
              title: 'Cari Kontribusi',
              description: 'Temukan playlist, album, atau pembuat musik kontributor di komunitas Lyrion Cloud.',
              child: TextField(
                controller: _searchController,
                style: TextStyle(color: AppColors.onBackground),
                decoration: InputDecoration(
                  hintText: 'Cari playlist, album, atau pembuat...',
                  hintStyle: TextStyle(color: AppColors.onSurface.withValues(alpha: 0.7)),
                  prefixIcon: Icon(Icons.search, color: AppColors.onSurface),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear, color: AppColors.onSurface),
                          onPressed: () {
                            _searchController.clear();
                            _loadContributions();
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.surfaceVariant.withValues(alpha: 0.5),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide(color: AppColors.divider.withValues(alpha: 0.3)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide(color: AppColors.primary),
                  ),
                ),
                onSubmitted: (_) => _loadContributions(),
              ),
            ),
          ),

          // Categories Chips
          Showcase(
            key: TourKeys.commCats,
            title: 'Kategori Kontribusi',
            description: 'Saring kontribusi yang ditampilkan berdasarkan Semua, Playlist, atau Album.',
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
              child: Row(
                children: ['Semua', 'Playlist', 'Album'].map((cat) {
                  final active = _activeCategory == cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: ChoiceChip(
                      label: Text(cat),
                      selected: active,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.surfaceVariant.withValues(alpha: 0.5),
                      labelStyle: TextStyle(
                        color: active ? Colors.white : AppColors.onBackground,
                        fontWeight: active ? FontWeight.bold : FontWeight.normal,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      onSelected: (val) {
                        if (val) {
                          setState(() {
                            _activeCategory = cat;
                          });
                        }
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Main Content List
          Expanded(
            child: Showcase(
              key: TourKeys.commList,
              title: 'Daftar Kontribusi',
              description: 'Klik playlist atau album untuk mengimpor dan mengunduh lagu-lagunya ke library lokal Anda.',
              child: RefreshIndicator(
              onRefresh: _loadContributions,
              color: AppColors.primary,
              backgroundColor: AppColors.surface,
              child: _isLoading && list.isEmpty
                  ? Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation(AppColors.primary),
                      ),
                    )
                  : list.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.cloud_off, size: 64, color: AppColors.onSurface.withValues(alpha: 0.4)),
                              const SizedBox(height: 16),
                              Text(
                                'Tidak ada kontribusi ditemukan.',
                                style: TextStyle(color: AppColors.onSurface, fontSize: 16),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: list.length,
                          itemBuilder: (context, index) {
                            final item = list[index];
                            final isPlaylist = item['type'] == 'playlist';
                            final name = item['name'] as String? ?? '';
                            final creator = item['creatorName'] as String? ?? 'User';
                            final downloads = item['downloadsCount'] ?? 0;
                            final songsCount = (item['songs'] as List?)?.length ?? 0;
                            final description = item['description'] as String? ?? '';

                            // Extract cover path from songs list if available (with youtubeId fallback)
                            String? coverUrl;
                            final songsList = item['songs'] as List?;
                            if (songsList != null && songsList.isNotEmpty) {
                              for (final s in songsList) {
                                if (s is Map) {
                                  final cp = s['coverPath'] as String?;
                                  if (cp != null && cp.startsWith('http')) {
                                    coverUrl = cp;
                                    break;
                                  }
                                  final yid = s['youtubeId'] as String?;
                                  if (yid != null && yid.isNotEmpty) {
                                    coverUrl = 'https://img.youtube.com/vi/$yid/0.jpg';
                                    break;
                                  }
                                }
                              }
                            }

                            return GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ContributionDetailScreen(item: item),
                                  ),
                                );
                              },
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: AppColors.divider.withValues(alpha: 0.4),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.15),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    // Cover Art with dynamic background gradients or cover image
                                    Container(
                                      width: 60,
                                      height: 60,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        gradient: coverUrl == null
                                            ? LinearGradient(
                                                colors: isPlaylist
                                                    ? [const Color(0xFF8A2387), const Color(0xFFE94057)]
                                                    : [const Color(0xFF00B4DB), const Color(0xFF0083B0)],
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                              )
                                            : null,
                                        image: coverUrl != null
                                            ? DecorationImage(
                                                image: NetworkImage(coverUrl),
                                                fit: BoxFit.cover,
                                              )
                                            : null,
                                        boxShadow: [
                                          BoxShadow(
                                            color: (isPlaylist ? const Color(0xFFE94057) : const Color(0xFF00B4DB))
                                                .withValues(alpha: 0.25),
                                            blurRadius: 8,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: coverUrl == null
                                          ? Icon(
                                              isPlaylist ? Icons.playlist_play : Icons.album,
                                              color: Colors.white,
                                              size: 32,
                                            )
                                          : null,
                                    ),

                                    const SizedBox(width: 14),

                                    // Details Info Section
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            style: TextStyle(
                                              color: AppColors.onBackground,
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.3,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 6),
                                          
                                          // Row Creator Profile Info — tap untuk buka profil kreator
                                          GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              final creatorId =
                                                  item['creatorId'] as String? ?? '';
                                              if (creatorId.isEmpty) return;
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) => PublicProfileScreen(
                                                    uid: creatorId,
                                                    fallbackName: creator,
                                                  ),
                                                ),
                                              );
                                            },
                                            child: Row(
                                              children: [
                                                _buildUserAvatar(
                                                  avatarType: item['creatorAvatarType'] as String?,
                                                  premiumAvatarId: item['creatorPremiumAvatarId'] as String?,
                                                  avatarUrl: item['creatorAvatarUrl'] as String?,
                                                  initial: creator.isNotEmpty ? creator[0] : 'U',
                                                  size: 20,
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    creator,
                                                    style: TextStyle(
                                                      color: AppColors.onBackground.withValues(alpha: 0.8),
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          
                                          if (description.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              description,
                                              style: TextStyle(
                                                color: AppColors.onSurface.withValues(alpha: 0.6),
                                                fontSize: 11,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                          const SizedBox(height: 8),
                                          
                                          // Badge information
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: AppColors.primary.withValues(alpha: 0.15),
                                                  borderRadius: BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: AppColors.primary.withValues(alpha: 0.3),
                                                    width: 1,
                                                  ),
                                                ),
                                                child: Text(
                                                  '${isPlaylist ? 'Playlist' : 'Album'} • $songsCount Lagu',
                                                  style: TextStyle(
                                                    color: AppColors.primary,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: AppColors.onSurface.withValues(alpha: 0.05),
                                                  borderRadius: BorderRadius.circular(12),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(Icons.file_download, size: 10, color: AppColors.onSurface),
                                                    const SizedBox(width: 3),
                                                    Text(
                                                      '$downloads Unduhan',
                                                      style: TextStyle(
                                                        color: AppColors.onSurface,
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),

                                    const SizedBox(width: 8),

                                    // Import Action
                                    ElevatedButton.icon(
                                      onPressed: () => _importContribution(item),
                                      icon: const Icon(Icons.file_download_outlined, size: 14, color: Colors.white),
                                      label: const Text(
                                        'Impor',
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                        elevation: 0,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ).animate().fadeIn(delay: (index * 50).ms).slideY(begin: 0.05);
                          },
                        ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
