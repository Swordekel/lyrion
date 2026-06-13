import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../services/auth_service.dart';
import '../services/cloud_service.dart';
import '../theme/app_theme.dart';
import 'chat_screen.dart';

final List<List<Color>> publicBannerGradients = [
  [const Color(0xFF1F1C2C), const Color(0xFF928DAB)], // Midnight Slate
  [const Color(0xFF8A2387), const Color(0xFFE94057), const Color(0xFFF27121)], // Sunset Fire
  [const Color(0xFF00B4DB), const Color(0xFF0083B0)], // Cyan Breeze
  [const Color(0xFF02AAB0), const Color(0xFF00CDAC)], // Teal Mint
  [const Color(0xFF11998e), const Color(0xFF38ef7d)], // Emerald Gold
  [const Color(0xFF642B73), const Color(0xFFC5796D)], // Vintage Velvet
];

class PublicProfileScreen extends StatefulWidget {
  final String uid;
  final String fallbackName;

  const PublicProfileScreen({
    super.key,
    required this.uid,
    required this.fallbackName,
  });

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  final _cloudService = CloudService();
  final _authService = AuthService();

  bool _isLoadingContributions = true;
  String _displayName = '';
  String _bio = '';
  String _avatarType = 'initial';
  String _premiumAvatarId = 'cyber_vinyl';
  int _bannerGradientIndex = 0;
  String? _avatarUrl;   // URL foto profil dari Firebase Storage
  String? _bannerUrl;   // URL banner dari Firebase Storage
  String _bannerType = 'gradient'; // 'gradient', 'custom', or 'video'
  VideoPlayerController? _videoController;

  List<Map<String, dynamic>> _contributions = [];
  String _friendshipStatus = 'none'; // 'none', 'pending_sent', 'pending_received', 'accepted', 'self'

  @override
  void initState() {
    super.initState();
    _displayName = widget.fallbackName;
    _loadProfileData();
    _loadContributions();
    _checkFriendshipStatus();
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _initVideoBanner(String url) async {
    if (_videoController != null) {
      await _videoController!.dispose();
      _videoController = null;
    }
    
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0.0); // Muted
      await controller.play();
      if (mounted) {
        setState(() {
          _videoController = controller;
        });
      }
    } catch (e) {
      debugPrint('Error initializing public banner video: $e');
    }
  }

  Future<void> _loadProfileData() async {
    try {
      final profile = await _cloudService.getUserProfile(widget.uid);
      if (profile != null && mounted) {
        setState(() {
          _displayName = profile['displayName'] ?? widget.fallbackName;
          _bio = profile['bio'] ?? '';
          _avatarType = profile['avatarType'] ?? 'initial';
          _premiumAvatarId = profile['premiumAvatarId'] ?? 'cyber_vinyl';
          _bannerGradientIndex = profile['bannerGradientIndex'] ?? 0;
          _bannerType = profile['bannerType'] ?? 'gradient';
          _avatarUrl = profile['avatarUrl'] as String?;
          _bannerUrl = profile['bannerUrl'] as String?;
        });

        if (_bannerType == 'video' && _bannerUrl != null && _bannerUrl!.isNotEmpty) {
          await _initVideoBanner(_bannerUrl!);
        }
      }
    } catch (e) {
      debugPrint('Error loading public profile: $e');
    }
  }

  Future<void> _loadContributions() async {
    try {
      final all = await _cloudService.fetchContributions();
      final mine = all.where((item) => item['creatorId'] == widget.uid).toList();
      if (mounted) {
        setState(() {
          _contributions = mine;
        });
      }
    } catch (e) {
      debugPrint('Error loading public contributions: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingContributions = false);
      }
    }
  }

  Future<void> _checkFriendshipStatus() async {
    try {
      final status = await _cloudService.getFriendshipStatus(widget.uid);
      if (mounted) {
        setState(() {
          _friendshipStatus = status;
        });
      }
    } catch (e) {
      debugPrint('Error checking friendship status: $e');
    }
  }

  Future<void> _handleFriendshipAction() async {
    final user = _authService.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anda harus login terlebih dahulu.')),
      );
      return;
    }

    try {
      if (_friendshipStatus == 'none') {
        await _cloudService.sendFriendRequest(widget.uid);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permintaan pertemanan terkirim!'), backgroundColor: Colors.green),
        );
      } else if (_friendshipStatus == 'pending_received') {
        await _cloudService.acceptFriendRequest(widget.uid);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sekarang Anda berteman!'), backgroundColor: Colors.green),
        );
      } else if (_friendshipStatus == 'pending_sent' || _friendshipStatus == 'accepted') {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: AppColors.surfaceVariant,
            title: Text(_friendshipStatus == 'accepted' ? 'Hapus Teman' : 'Batalkan Permintaan'),
            content: Text('Apakah Anda yakin ingin melakukan tindakan ini?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Batal', style: TextStyle(color: AppColors.onSurface)),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
                child: const Text('Ya', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );

        if (confirm == true) {
          await _cloudService.removeFriend(widget.uid);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Pertemanan dihapus.'), backgroundColor: Colors.orange),
          );
        }
      }
      await _checkFriendshipStatus();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal melakukan aksi: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  Widget _buildAvatarWidget(String type, String premiumId, String initial, double radius) {
    // Prioritas: 1. URL foto cloud (dari Firebase Storage), 2. Premium avatar, 3. Initial
    if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: NetworkImage(_avatarUrl!),
        backgroundColor: AppColors.surfaceVariant,
      );
    } else if (type == 'premium') {
      final colors = _getPremiumAvatarColors(premiumId);
      final icon = _getPremiumAvatarIcon(premiumId);
      return Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Icon(icon, color: Colors.white, size: radius * 0.9),
      );
    } else {
      return CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
        child: Text(
          initial,
          style: TextStyle(
            fontSize: radius * 0.72,
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
          ),
        ),
      );
    }
  }

  Widget _buildBannerBackground(List<Color> bannerColors) {
    if (_bannerType == 'video' && _videoController != null && _videoController!.value.isInitialized) {
      return SizedBox(
        height: 160,
        width: double.infinity,
        child: FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: _videoController!.value.size.width,
            height: _videoController!.value.size.height,
            child: VideoPlayer(_videoController!),
          ),
        ),
      );
    } else if (_bannerType == 'custom' && _bannerUrl != null && _bannerUrl!.isNotEmpty) {
      return Container(
        height: 160,
        width: double.infinity,
        decoration: BoxDecoration(
          image: DecorationImage(
            image: NetworkImage(_bannerUrl!),
            fit: BoxFit.cover,
          ),
        ),
      );
    } else if (_bannerType == 'video' && _bannerUrl != null && _bannerUrl!.isNotEmpty) {
      return Container(
        height: 160,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: bannerColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          ),
        ),
      );
    }

    return Container(
      height: 160,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: bannerColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }

  List<Color> _getPremiumAvatarColors(String id) {
    switch (id) {
      case 'cyber_vinyl':
        return [const Color(0xFF8A2387), const Color(0xFFE94057)];
      case 'retro_cassette':
        return [const Color(0xFFF7971E), const Color(0xFFFFD200)];
      case 'acoustic_sunrise':
        return [const Color(0xFFFF5F6D), const Color(0xFFFFC371)];
      case 'electronic_neon':
        return [const Color(0xFF00B4DB), const Color(0xFF0083B0)];
      case 'lofi_chill':
        return [const Color(0xFF02AAB0), const Color(0xFF00CDAC)];
      case 'classic_piano':
        return [const Color(0xFF2C3E50), const Color(0xFF3498DB)];
      default:
        return [const Color(0xFF8A2387), const Color(0xFFE94057)];
    }
  }

  IconData _getPremiumAvatarIcon(String id) {
    switch (id) {
      case 'cyber_vinyl':
        return Icons.album;
      case 'retro_cassette':
        return Icons.radio;
      case 'acoustic_sunrise':
        return Icons.music_note;
      case 'electronic_neon':
        return Icons.graphic_eq;
      case 'lofi_chill':
        return Icons.bedtime;
      case 'classic_piano':
        return Icons.volume_up;
      default:
        return Icons.album;
    }
  }

  Map<String, dynamic> _getContributorBadge(int contributions) {
    if (contributions >= 6) {
      return {
        'label': 'Lyrion Legend',
        'color': const Color(0xFFFFD700),
        'icon': Icons.star,
        'glow': true,
      };
    } else if (contributions >= 3) {
      return {
        'label': 'Playlist Master',
        'color': const Color(0xFF00E5FF),
        'icon': Icons.flash_on,
        'glow': false,
      };
    } else if (contributions >= 1) {
      return {
        'label': 'Music Contributor',
        'color': const Color(0xFF00E676),
        'icon': Icons.workspace_premium,
        'glow': false,
      };
    } else {
      return {
        'label': 'Lyrion Listener',
        'color': Colors.grey,
        'icon': Icons.headset,
        'glow': false,
      };
    }
  }

  @override
  Widget build(BuildContext context) {
    final initial = _displayName.isNotEmpty ? _displayName[0].toUpperCase() : 'U';
    final badgeInfo = _getContributorBadge(_contributions.length);
    final bannerColors = publicBannerGradients[_bannerGradientIndex];

    // Status pertemanan label & icon
    String friendLabel = 'Tambah Teman';
    IconData friendIcon = Icons.person_add_alt_1;
    Color friendColor = AppColors.primary;

    if (_friendshipStatus == 'pending_sent') {
      friendLabel = 'Batal Permintaan';
      friendIcon = Icons.person_remove_alt_1;
      friendColor = Colors.orange;
    } else if (_friendshipStatus == 'pending_received') {
      friendLabel = 'Terima Pertemanan';
      friendIcon = Icons.how_to_reg;
      friendColor = Colors.green;
    } else if (_friendshipStatus == 'accepted') {
      friendLabel = 'Hapus Pertemanan';
      friendIcon = Icons.person_remove;
      friendColor = AppColors.error;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. BANNER & PROFILE PHOTO
            Stack(
              clipBehavior: Clip.none,
              children: [
                Stack(
                  children: [
                    _buildBannerBackground(bannerColors),
                    SafeArea(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: IconButton(
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                    ),
                  ],
                ),

                // Avatar
                Positioned(
                  bottom: -50,
                  left: 24,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.background, width: 4),
                    ),
                    child: _buildAvatarWidget(_avatarType, _premiumAvatarId, initial, 48),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 60),

            // 2. USER INFO, BADGE, BIO, ACTIONS
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _displayName,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: AppColors.onBackground,
                    ),
                  ),

                  const SizedBox(height: 6),

                  // Gelar badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (badgeInfo['color'] as Color).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: (badgeInfo['color'] as Color).withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(badgeInfo['icon'] as IconData, color: badgeInfo['color'] as Color, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          badgeInfo['label'] as String,
                          style: TextStyle(
                            color: badgeInfo['color'] as Color,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Bio Card
                  if (_bio.isNotEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.divider.withValues(alpha: 0.5),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        _bio,
                        style: TextStyle(
                          color: AppColors.onBackground,
                          fontSize: 13,
                        ),
                      ),
                    ),

                  const SizedBox(height: 24),

                  // Action Buttons (Friendship & Chat)
                  if (_friendshipStatus != 'self')
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _handleFriendshipAction,
                            icon: Icon(friendIcon, size: 18),
                            label: Text(friendLabel),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: friendColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        if (_friendshipStatus == 'accepted') ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      friendUid: widget.uid,
                                      friendName: _displayName,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.chat_bubble_outline, size: 18),
                              label: const Text('Kirim Pesan'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.surfaceVariant,
                                foregroundColor: AppColors.onBackground,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                side: BorderSide(color: AppColors.divider),
                              ),
                            ),
                          ),
                        ]
                      ],
                    ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // 3. PUBLIC CONTRIBUTIONS LIST
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kontribusi Publik (${_contributions.length})',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.onBackground,
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (_isLoadingContributions)
                    const Center(child: CircularProgressIndicator())
                  else if (_contributions.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      width: double.infinity,
                      alignment: Alignment.center,
                      child: Column(
                        children: [
                          Icon(Icons.library_music_outlined, size: 48, color: AppColors.onSurface.withValues(alpha: 0.4)),
                          const SizedBox(height: 12),
                          Text(
                            'Belum membagikan playlist atau album.',
                            style: TextStyle(color: AppColors.onSurface, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _contributions.length,
                      separatorBuilder: (_, __) => Divider(color: AppColors.divider.withValues(alpha: 0.5), height: 1),
                      itemBuilder: (context, index) {
                        final item = _contributions[index];
                        final songsCount = (item['songs'] as List?)?.length ?? 0;
                        final isPlaylist = item['type'] == 'playlist';

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceVariant,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              isPlaylist ? Icons.playlist_play : Icons.album,
                              color: AppColors.primary,
                            ),
                          ),
                          title: Text(
                            item['name'] ?? '',
                            style: TextStyle(color: AppColors.onBackground, fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: Text(
                            '${isPlaylist ? 'Playlist' : 'Album'} • $songsCount lagu • ${item['downloadsCount'] ?? 0} diunduh',
                            style: TextStyle(color: AppColors.onSurface, fontSize: 11),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
