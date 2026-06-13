import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path/path.dart' as p;
import 'package:video_player/video_player.dart';
import 'package:intl/intl.dart';
import '../services/auth_service.dart';
import '../services/cloud_service.dart';
import '../theme/app_theme.dart';
import 'public_profile_screen.dart';
import 'chat_screen.dart';

class PremiumAvatar {
  final String id;
  final String name;
  final List<Color> gradientColors;
  final IconData icon;

  const PremiumAvatar({
    required this.id,
    required this.name,
    required this.gradientColors,
    required this.icon,
  });
}

final List<PremiumAvatar> premiumAvatars = [
  const PremiumAvatar(
    id: 'cyber_vinyl',
    name: 'Cyber Vinyl',
    gradientColors: [Color(0xFF8A2387), Color(0xFFE94057)],
    icon: Icons.album,
  ),
  const PremiumAvatar(
    id: 'retro_cassette',
    name: 'Retro Cassette',
    gradientColors: [Color(0xFFF7971E), Color(0xFFFFD200)],
    icon: Icons.radio,
  ),
  const PremiumAvatar(
    id: 'acoustic_sunrise',
    name: 'Acoustic Sunrise',
    gradientColors: [Color(0xFFFF5F6D), Color(0xFFFFC371)],
    icon: Icons.music_note,
  ),
  const PremiumAvatar(
    id: 'electronic_neon',
    name: 'Electronic Neon',
    gradientColors: [Color(0xFF00B4DB), Color(0xFF0083B0)],
    icon: Icons.graphic_eq,
  ),
  const PremiumAvatar(
    id: 'lofi_chill',
    name: 'Lo-Fi Chill',
    gradientColors: [Color(0xFF02AAB0), Color(0xFF00CDAC)],
    icon: Icons.bedtime,
  ),
  const PremiumAvatar(
    id: 'classic_piano',
    name: 'Classic Piano',
    gradientColors: [Color(0xFF2C3E50), Color(0xFF3498DB)],
    icon: Icons.volume_up,
  ),
];

final List<List<Color>> bannerGradients = [
  [const Color(0xFF1F1C2C), const Color(0xFF928DAB)], // Midnight Slate
  [const Color(0xFF8A2387), const Color(0xFFE94057), const Color(0xFFF27121)], // Sunset Fire
  [const Color(0xFF00B4DB), const Color(0xFF0083B0)], // Cyan Breeze
  [const Color(0xFF02AAB0), const Color(0xFF00CDAC)], // Teal Mint
  [const Color(0xFF11998e), const Color(0xFF38ef7d)], // Emerald Gold
  [const Color(0xFF642B73), const Color(0xFFC5796D)], // Vintage Velvet
];

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _authService = AuthService();
  final _cloudService = CloudService();
  
  bool _isLoading = false;
  List<Map<String, dynamic>> _myContributions = [];

  // Profile data
  String _displayName = '';
  String? _avatarType;
  String? _premiumAvatarId;
  String? _localImagePath;
  int _bannerGradientIndex = 0;
  String _bio = '';
  String _bannerType = 'gradient'; // 'gradient', 'custom', or 'video'
  String? _localBannerPath;
  String? _avatarUrl;
  String? _bannerUrl;

  // Video Banner controller
  VideoPlayerController? _videoController;

  // Active Tab Index
  int _activeTab = 0; // 0: Kontribusi, 1: Teman, 2: Chat

  @override
  void initState() {
    super.initState();
    _loadProfileData();
    _loadMyContributions();
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _initVideoBanner(String path) async {
    if (_videoController != null) {
      await _videoController!.dispose();
      _videoController = null;
    }
    
    final controller = VideoPlayerController.file(File(path));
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
      debugPrint('Error initializing banner video: $e');
    }
  }

  Future<void> _loadProfileData() async {
    final user = _authService.currentUser;
    if (user == null) return;

    setState(() {
      _displayName = user.displayName ?? user.email?.split('@').first ?? 'User Lyrion';
    });

    final prefs = await SharedPreferences.getInstance();
    
    // Use user-specific key for profile image path, with fallback to global key
    String? localPath = prefs.getString('custom_profile_image_path_${user.uid}');
    if (localPath == null) {
      localPath = prefs.getString('custom_profile_image_path');
      if (localPath != null) {
        await prefs.setString('custom_profile_image_path_${user.uid}', localPath);
      }
    }
    
    final localBio = prefs.getString('user_bio_${user.uid}') ?? '';
    final localAvatarType = prefs.getString('user_avatar_type_${user.uid}') ?? (user.photoURL != null ? 'google' : 'initial');
    final localPremiumId = prefs.getString('user_premium_avatar_id_${user.uid}') ?? 'cyber_vinyl';
    final localBannerIndex = prefs.getInt('user_banner_gradient_${user.uid}') ?? 0;
    final localBannerType = prefs.getString('user_banner_type_${user.uid}') ?? 'gradient';
    final localBannerPath = prefs.getString('custom_profile_banner_path_${user.uid}');

    setState(() {
      _localImagePath = localPath;
      _bio = localBio;
      _avatarType = localAvatarType;
      _premiumAvatarId = localPremiumId;
      _bannerGradientIndex = localBannerIndex;
      _bannerType = localBannerType;
      _localBannerPath = localBannerPath;
    });

    // Initialize Video Player if active
    if (_bannerType == 'video' && _localBannerPath != null && File(_localBannerPath!).existsSync()) {
      await _initVideoBanner(_localBannerPath!);
    }

    // Sync from Firestore in background
    try {
      final cloudData = await _cloudService.getUserProfile(user.uid);
      if (cloudData != null) {
        setState(() {
          if (cloudData['bio'] != null) _bio = cloudData['bio'];
          
          // Prevent overwriting local custom image if it exists and is valid
          if (cloudData['avatarType'] != null) {
            final isLocalCustomAvatarValid = _localImagePath != null && File(_localImagePath!).existsSync();
            if (cloudData['avatarType'] != 'initial' || !isLocalCustomAvatarValid) {
              _avatarType = cloudData['avatarType'];
            }
          }
          
          if (cloudData['premiumAvatarId'] != null) _premiumAvatarId = cloudData['premiumAvatarId'];
          if (cloudData['bannerGradientIndex'] != null) _bannerGradientIndex = cloudData['bannerGradientIndex'];
          
          // Prevent overwriting local custom banner if it exists and is valid
          if (cloudData['bannerType'] != null) {
            final isLocalCustomBannerValid = _localBannerPath != null && File(_localBannerPath!).existsSync();
            if (cloudData['bannerType'] != 'gradient' || !isLocalCustomBannerValid) {
              _bannerType = cloudData['bannerType'];
            }
          }
          
          _avatarUrl = cloudData['avatarUrl'] as String?;
          _bannerUrl = cloudData['bannerUrl'] as String?;
        });

        // Update local prefs
        await prefs.setString('user_bio_${user.uid}', _bio);
        await prefs.setString('user_avatar_type_${user.uid}', _avatarType!);
        await prefs.setString('user_premium_avatar_id_${user.uid}', _premiumAvatarId!);
        await prefs.setInt('user_banner_gradient_${user.uid}', _bannerGradientIndex);
        await prefs.setString('user_banner_type_${user.uid}', _bannerType);

        if (_bannerType == 'video' && _localBannerPath != null && _videoController == null) {
          await _initVideoBanner(_localBannerPath!);
        }

        if (cloudData['displayName'] == null || cloudData['displayName'] != _displayName) {
          await _cloudService.updateUserProfile(displayName: _displayName);
        }
      } else {
        // Create Firestore profile document
        await _cloudService.updateUserProfile(
          displayName: _displayName,
          bio: _bio,
          avatarType: _avatarType ?? 'initial',
          premiumAvatarId: _premiumAvatarId ?? 'cyber_vinyl',
          bannerGradientIndex: _bannerGradientIndex,
          bannerType: _bannerType,
        );
      }
    } catch (e) {
      debugPrint('Error loading cloud profile data: $e');
    }
  }

  Future<void> _loadMyContributions() async {
    final user = _authService.currentUser;
    if (user == null) return;

    setState(() => _isLoading = true);
    try {
      final all = await _cloudService.fetchContributions();
      final mine = all.where((item) => item['creatorId'] == user.uid).toList();
      setState(() {
        _myContributions = mine;
      });
    } catch (e) {
      debugPrint('Error loading contributions: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteContribution(String docId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: const Text('Hapus Kontribusi'),
        content: const Text('Apakah Anda yakin ingin menghapus kontribusi ini dari komunitas cloud publik?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Batal', style: TextStyle(color: AppColors.onSurface)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _cloudService.deleteContribution(docId);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Kontribusi berhasil dihapus.'),
            backgroundColor: AppColors.primary,
          ),
        );
        _loadMyContributions();
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _signOut() async {
    try {
      await _authService.signOut();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Berhasil keluar.'),
            backgroundColor: AppColors.primary,
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _saveAvatarType(String type) async {
    final user = _authService.currentUser;
    if (user == null) return;
    
    setState(() {
      _avatarType = type;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_avatar_type_${user.uid}', type);
    await _cloudService.updateUserProfile(avatarType: type);
  }

  Future<void> _savePremiumAvatar(String avatarId) async {
    final user = _authService.currentUser;
    if (user == null) return;
    
    setState(() {
      _avatarType = 'premium';
      _premiumAvatarId = avatarId;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_avatar_type_${user.uid}', 'premium');
    await prefs.setString('user_premium_avatar_id_${user.uid}', avatarId);
    await _cloudService.updateUserProfile(avatarType: 'premium', premiumAvatarId: avatarId);
  }

  Future<void> _saveBannerIndex(int index) async {
    final user = _authService.currentUser;
    if (user == null) return;

    _videoController?.dispose();
    _videoController = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('user_banner_gradient_${user.uid}', index);
    await prefs.setString('user_banner_type_${user.uid}', 'gradient');
    setState(() {
      _bannerType = 'gradient';
      _bannerGradientIndex = index;
    });
    await _cloudService.updateUserProfile(bannerGradientIndex: index, bannerType: 'gradient');
  }

  Future<void> _pickBannerImageFromGallery() async {
    final user = _authService.currentUser;
    if (user == null) return;

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      if (result != null && result.files.single.path != null) {
        _videoController?.dispose();
        _videoController = null;

        final selectedPath = result.files.single.path!;
        
        final appDir = await getApplicationDocumentsDirectory();
        final ext = p.extension(selectedPath);
        final fileName = 'banner_${user.uid}_${DateTime.now().millisecondsSinceEpoch}$ext';
        final savedFile = await File(selectedPath).copy('${appDir.path}/$fileName');

        setState(() {
          _localBannerPath = savedFile.path;
          _bannerType = 'custom';
        });

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('custom_profile_banner_path_${user.uid}', savedFile.path);
        await prefs.setString('user_banner_type_${user.uid}', 'custom');

        // Upload ke Firebase Storage agar bisa dilihat user lain
        final url = await _cloudService.uploadBannerImage(savedFile.path);
        if (mounted && url != null) {
          setState(() {
            _bannerUrl = url;
          });
        }
      }
    } catch (e) {
      debugPrint('Error picking banner image: $e');
    }
  }

  Future<void> _pickBannerVideoFromGallery() async {
    final user = _authService.currentUser;
    if (user == null) return;

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
      );
      if (result != null && result.files.single.path != null) {
        final selectedPath = result.files.single.path!;
        
        final appDir = await getApplicationDocumentsDirectory();
        final ext = p.extension(selectedPath);
        final fileName = 'banner_video_${user.uid}_${DateTime.now().millisecondsSinceEpoch}$ext';
        final savedFile = await File(selectedPath).copy('${appDir.path}/$fileName');

        setState(() {
          _localBannerPath = savedFile.path;
          _bannerType = 'video';
        });

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('custom_profile_banner_path_${user.uid}', savedFile.path);
        await prefs.setString('user_banner_type_${user.uid}', 'video');

        // Upload ke Cloudinary agar bisa dilihat user lain
        final url = await _cloudService.uploadBannerVideo(savedFile.path);
        if (mounted && url != null) {
          setState(() {
            _bannerUrl = url;
          });
        }

        // Initialize looping video player
        await _initVideoBanner(savedFile.path);
      }
    } catch (e) {
      debugPrint('Error picking banner video: $e');
    }
  }

  Future<void> _saveBio(String bioText) async {
    final user = _authService.currentUser;
    if (user == null) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_bio_${user.uid}', bioText);
    await _cloudService.updateUserProfile(bio: bioText);
  }

  Future<void> _saveUsername(String name) async {
    final user = _authService.currentUser;
    if (user == null) return;

    try {
      await user.updateDisplayName(name);
      await user.reload();
      setState(() {
        _displayName = name;
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_display_name_${user.uid}', name);
    } catch (e) {
      debugPrint('Error updating display name: $e');
    }
  }

  Future<void> _pickImageFromGallery() async {
    final user = _authService.currentUser;
    if (user == null) return;

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      if (result != null && result.files.single.path != null) {
        final selectedPath = result.files.single.path!;
        
        final appDir = await getApplicationDocumentsDirectory();
        final ext = p.extension(selectedPath);
        final fileName = 'profile_${user.uid}_${DateTime.now().millisecondsSinceEpoch}$ext';
        final savedFile = await File(selectedPath).copy('${appDir.path}/$fileName');

        setState(() {
          _localImagePath = savedFile.path;
          _avatarType = 'custom';
        });

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('custom_profile_image_path_${user.uid}', savedFile.path);
        await prefs.setString('user_avatar_type_${user.uid}', 'custom');

        // Upload ke Firebase Storage agar bisa dilihat user lain
        final url = await _cloudService.uploadProfileImage(savedFile.path);
        if (mounted && url != null) {
          setState(() {
            _avatarUrl = url;
          });
        }
      }
    } catch (e) {
      debugPrint('Error picking profile image: $e');
    }
  }

  void _showAvatarPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final user = _authService.currentUser;
        final hasGooglePhoto = user?.photoURL != null;

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 16),
              Text(
                'Pilih Foto Profil',
                style: TextStyle(
                  color: AppColors.onBackground,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (hasGooglePhoto)
                ListTile(
                  leading: Icon(Icons.account_circle, color: AppColors.primary),
                  title: const Text('Gunakan Foto Akun Google'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _saveAvatarType('google');
                  },
                ),
              ListTile(
                leading: Icon(Icons.photo_library_outlined, color: AppColors.primary),
                title: const Text('Pilih dari Galeri'),
                onTap: () async {
                  Navigator.pop(context);
                  await _pickImageFromGallery();
                },
              ),
              ListTile(
                leading: Icon(Icons.style_outlined, color: AppColors.primary),
                title: const Text('Gunakan Avatar Premium Lyrion'),
                onTap: () {
                  Navigator.pop(context);
                  _showPremiumAvatarSelector();
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                title: const Text('Reset ke Inisial Nama', style: TextStyle(color: Colors.redAccent)),
                onTap: () async {
                  Navigator.pop(context);
                  await _saveAvatarType('initial');
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _showPremiumAvatarSelector() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Avatar Premium Lyrion',
                    style: TextStyle(
                      color: AppColors.onBackground,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Flexible(
                    child: GridView.builder(
                      shrinkWrap: true,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: 1.0,
                      ),
                      itemCount: premiumAvatars.length,
                      itemBuilder: (context, index) {
                        final avatar = premiumAvatars[index];
                        final isSelected = _premiumAvatarId == avatar.id;
                        
                        return GestureDetector(
                          onTap: () async {
                            setModalState(() {
                              _premiumAvatarId = avatar.id;
                            });
                            await _savePremiumAvatar(avatar.id);
                            if (mounted) Navigator.pop(context);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSelected ? AppColors.primary : Colors.transparent,
                                width: 3,
                              ),
                            ),
                            child: Card(
                              elevation: 4,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              clipBehavior: Clip.antiAlias,
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: avatar.gradientColors,
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(avatar.icon, color: Colors.white, size: 28),
                                    const SizedBox(height: 4),
                                    Text(
                                      avatar.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showBannerSelector() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Text(
                    'Pilih Banner Profil',
                    style: TextStyle(
                      color: AppColors.onBackground,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                
                // Option 1: Gallery Image Banner Picker
                ListTile(
                  leading: Icon(Icons.photo_library_outlined, color: AppColors.primary),
                  title: const Text('Pilih Banner Gambar dari Galeri'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _pickBannerImageFromGallery();
                  },
                ),

                // Option 2: Gallery Video Banner Picker
                ListTile(
                  leading: Icon(Icons.video_library_outlined, color: AppColors.primary),
                  title: const Text('Pilih Banner Video dari Galeri'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _pickBannerVideoFromGallery();
                  },
                ),
                
                const Divider(),
                const SizedBox(height: 8),
                Text(
                  'Gradien Preset Lyrion',
                  style: TextStyle(
                    color: AppColors.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 60,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: bannerGradients.length,
                    itemBuilder: (context, index) {
                      final gradient = bannerGradients[index];
                      final isSelected = _bannerType == 'gradient' && _bannerGradientIndex == index;

                      return GestureDetector(
                        onTap: () async {
                          await _saveBannerIndex(index);
                          if (mounted) Navigator.pop(context);
                        },
                        child: Container(
                          width: 60,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected ? AppColors.primary : Colors.transparent,
                              width: 3,
                            ),
                            gradient: LinearGradient(
                              colors: gradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showEditBioDialog() {
    final controller = TextEditingController(text: _bio);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: const Text('Edit Bio'),
        content: TextField(
          controller: controller,
          maxLength: 100,
          autofocus: true,
          style: TextStyle(color: AppColors.onBackground),
          decoration: InputDecoration(
            hintText: 'Tulis selera musik Anda...',
            hintStyle: TextStyle(color: AppColors.onSurface.withValues(alpha: 0.6)),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.divider)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.primary)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Batal', style: TextStyle(color: AppColors.onSurface)),
          ),
          ElevatedButton(
            onPressed: () async {
              final newBio = controller.text.trim();
              setState(() {
                _bio = newBio;
              });
              await _saveBio(newBio);
              if (mounted) Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Simpan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showEditUsernameDialog() {
    final controller = TextEditingController(text: _displayName);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: const Text('Edit Nama Tampilan'),
        content: TextField(
          controller: controller,
          maxLength: 30,
          autofocus: true,
          style: TextStyle(color: AppColors.onBackground),
          decoration: InputDecoration(
            hintText: 'Nama baru...',
            hintStyle: TextStyle(color: AppColors.onSurface.withValues(alpha: 0.6)),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.divider)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.primary)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Batal', style: TextStyle(color: AppColors.onSurface)),
          ),
          ElevatedButton(
            onPressed: () async {
              final newName = controller.text.trim();
              if (newName.isNotEmpty) {
                await _saveUsername(newName);
              }
              if (mounted) Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Simpan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _getContributorBadge(int contributions) {
    if (contributions >= 6) {
      return {
        'label': 'Lyrion Legend',
        'color': const Color(0xFFFFD700), // Gold
        'icon': Icons.star,
        'glow': true,
      };
    } else if (contributions >= 3) {
      return {
        'label': 'Playlist Master',
        'color': const Color(0xFF00E5FF), // Cyan
        'icon': Icons.flash_on,
        'glow': false,
      };
    } else if (contributions >= 1) {
      return {
        'label': 'Music Contributor',
        'color': const Color(0xFF00E676), // Green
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

  Widget _buildAvatarWidget(String? avatarType, String? premiumAvatarId, String? localImagePath, String? googlePhotoUrl, String initial, double radius) {
    if (avatarType == 'google' && googlePhotoUrl != null) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: NetworkImage(googlePhotoUrl),
      );
    } else if (avatarType == 'custom') {
      if (localImagePath != null && File(localImagePath).existsSync()) {
        return CircleAvatar(
          radius: radius,
          backgroundImage: FileImage(File(localImagePath)),
        );
      } else if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
        return CircleAvatar(
          radius: radius,
          backgroundImage: NetworkImage(_avatarUrl!),
          backgroundColor: AppColors.surfaceVariant,
        );
      }
    } else if (avatarType == 'premium' && premiumAvatarId != null) {
      final avatar = premiumAvatars.firstWhere((a) => a.id == premiumAvatarId, orElse: () => premiumAvatars[0]);
      return Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: avatar.gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Icon(avatar.icon, color: Colors.white, size: radius * 0.9),
      );
    }
    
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

  Widget _buildUserAvatar({
    required String? avatarType,
    required String? premiumAvatarId,
    required String? avatarUrl,
    required String initial,
    double radius = 20,
  }) {
    if (avatarType == 'custom' && avatarUrl != null && avatarUrl.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: NetworkImage(avatarUrl),
        backgroundColor: AppColors.surfaceVariant,
      );
    } else if (avatarType == 'premium' && premiumAvatarId != null) {
      final avatar = premiumAvatars.firstWhere((a) => a.id == premiumAvatarId, orElse: () => premiumAvatars[0]);
      return Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: avatar.gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Icon(avatar.icon, color: Colors.white, size: radius * 0.9),
      );
    } else {
      return CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
        child: Text(
          initial.toUpperCase(),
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
    } else if (_bannerType == 'custom') {
      if (_localBannerPath != null && File(_localBannerPath!).existsSync()) {
        return Container(
          height: 160,
          width: double.infinity,
          decoration: BoxDecoration(
            image: DecorationImage(
              image: FileImage(File(_localBannerPath!)),
              fit: BoxFit.cover,
            ),
          ),
        );
      } else if (_bannerUrl != null && _bannerUrl!.isNotEmpty) {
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
      }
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

  void _showSearchUsersBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.8,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          expand: false,
          builder: (context, scrollController) {
            return _SearchUsersWidget(
              cloudService: _cloudService,
              buildAvatarHelper: _buildUserAvatar,
            );
          },
        );
      },
    ).then((_) {
      if (mounted) {
        setState(() {}); // Refresh list
      }
    });
  }

  // PANEL NAVIGATION TAB ITEMS
  Widget _buildTabItem(int index, String label, IconData icon) {
    final isSelected = _activeTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _activeTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isSelected ? AppColors.primary : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: index == 2
              ? StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _cloudService.getActiveChatsStream(),
                  builder: (context, snapshot) {
                    final chats = snapshot.data ?? [];
                    final hasUnread = chats.any((chat) {
                      final lastMessageSender = chat['lastMessageSender'] as String?;
                      final lastMessageSeen = chat['lastMessageSeen'] as bool? ?? true;
                      final isMe = lastMessageSender == _authService.currentUser?.uid;
                      return !isMe && !lastMessageSeen;
                    });

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(icon, size: 16, color: isSelected ? AppColors.primary : AppColors.onSurface),
                            if (hasUnread)
                              Positioned(
                                right: -4,
                                top: -4,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Colors.redAccent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: TextStyle(
                            color: isSelected ? AppColors.primary : AppColors.onSurface,
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ],
                    );
                  },
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 16, color: isSelected ? AppColors.primary : AppColors.onSurface),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        color: isSelected ? AppColors.primary : AppColors.onSurface,
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  // TAB 1: KONTRIBUSI SAYA
  Widget _buildContributionsTab() {
    if (_myContributions.isEmpty && !_isLoading) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40),
        width: double.infinity,
        alignment: Alignment.center,
        child: Column(
          children: [
            Icon(Icons.cloud_upload_outlined, size: 48, color: AppColors.onSurface.withValues(alpha: 0.4)),
            const SizedBox(height: 12),
            Text(
              'Belum ada kontribusi playlist/album.',
              style: TextStyle(color: AppColors.onSurface, fontSize: 13),
            ),
          ],
        ),
      );
    }
    
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _myContributions.length,
      separatorBuilder: (_, __) => Divider(color: AppColors.divider.withValues(alpha: 0.5), height: 1),
      itemBuilder: (context, index) {
        final item = _myContributions[index];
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
          trailing: IconButton(
            icon: Icon(Icons.delete_outline, color: AppColors.error, size: 20),
            onPressed: () => _deleteContribution(item['id']),
          ),
        );
      },
    );
  }

  // TAB 2: DAFTAR TEMAN
  Widget _buildFriendsTab() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _cloudService.fetchFriends(),
      builder: (context, friendsSnapshot) {
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: _cloudService.fetchPendingRequests(),
          builder: (context, pendingSnapshot) {
            if (friendsSnapshot.connectionState == ConnectionState.waiting ||
                pendingSnapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 40.0),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final friends = friendsSnapshot.data ?? [];
            final pending = pendingSnapshot.data ?? [];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Cari & Tambah Teman Button
                ElevatedButton.icon(
                  onPressed: _showSearchUsersBottomSheet,
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('Cari & Tambah Teman'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Pending Friend Requests Section
                if (pending.isNotEmpty) ...[
                  Text(
                    'Permintaan Pertemanan (${pending.length})',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: pending.length,
                    itemBuilder: (context, index) {
                      final item = pending[index];
                      final name = item['displayName'] as String;
                      final uid = item['uid'] as String;
                      final avatarType = item['avatarType'] as String?;
                      final premiumAvatarId = item['premiumAvatarId'] as String?;
                      final avatarUrl = item['avatarUrl'] as String?;

                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: _buildUserAvatar(
                          avatarType: avatarType,
                          premiumAvatarId: premiumAvatarId,
                          avatarUrl: avatarUrl,
                          initial: name.isNotEmpty ? name[0] : 'U',
                          radius: 20,
                        ),
                        title: Text(name, style: TextStyle(color: AppColors.onBackground, fontWeight: FontWeight.bold, fontSize: 14)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.check_circle_outline, color: Colors.green, size: 22),
                              onPressed: () async {
                                await _cloudService.acceptFriendRequest(uid);
                                setState(() {}); // Refresh
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.cancel_outlined, color: Colors.redAccent, size: 22),
                              onPressed: () async {
                                await _cloudService.removeFriend(uid);
                                setState(() {}); // Refresh
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),
                ],

                // Active Friends List Section
                Text(
                  'Teman Saya (${friends.length})',
                  style: TextStyle(
                    color: AppColors.onBackground,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 12),
                if (friends.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32.0),
                    child: Center(
                      child: Text(
                        'Belum ada teman. Cari teman Anda sekarang!',
                        style: TextStyle(color: AppColors.onSurface, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: friends.length,
                    itemBuilder: (context, index) {
                      final item = friends[index];
                      final name = item['displayName'] as String;
                      final bio = item['bio'] as String;
                      final uid = item['uid'] as String;
                      final avatarType = item['avatarType'] as String?;
                      final premiumAvatarId = item['premiumAvatarId'] as String?;
                      final avatarUrl = item['avatarUrl'] as String?;

                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PublicProfileScreen(uid: uid, fallbackName: name),
                            ),
                          ).then((_) => setState(() {}));
                        },
                        leading: _buildUserAvatar(
                          avatarType: avatarType,
                          premiumAvatarId: premiumAvatarId,
                          avatarUrl: avatarUrl,
                          initial: name.isNotEmpty ? name[0] : 'U',
                          radius: 20,
                        ),
                        title: Text(name, style: TextStyle(color: AppColors.onBackground, fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(
                          bio.isNotEmpty ? bio : 'Tidak ada bio.',
                          style: TextStyle(color: AppColors.onSurface, fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right, size: 18),
                      );
                    },
                  ),
              ],
            );
          },
        );
      },
    );
  }

  // TAB 3: INBOX PESAN CHAT
  Widget _buildChatsTab() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _cloudService.getActiveChatsStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 40.0),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        
        final chats = snapshot.data ?? [];
        if (chats.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 40.0),
            child: Center(
              child: Text(
                'Belum ada pesan obrolan. Hubungi teman Anda untuk mulai chat!',
                style: TextStyle(color: AppColors.onSurface, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: chats.length,
          separatorBuilder: (_, __) => Divider(color: AppColors.divider.withValues(alpha: 0.3)),
          itemBuilder: (context, index) {
            final chat = chats[index];
            final friendUid = chat['friendUid'] as String;
            final friendName = chat['friendName'] as String;
            final lastMessage = chat['lastMessage'] as String;
            final lastMessageSender = chat['lastMessageSender'] as String;
            final lastMessageTime = chat['lastMessageTime'] as Timestamp?;
            final lastMessageSeen = chat['lastMessageSeen'] as bool? ?? true;
            final isMe = lastMessageSender == _authService.currentUser?.uid;

            String timeStr = '';
            if (lastMessageTime != null) {
              timeStr = DateFormat('HH:mm').format(lastMessageTime.toDate());
            }

            final avatarType = chat['avatarType'] as String?;
            final premiumAvatarId = chat['premiumAvatarId'] as String?;
            final avatarUrl = chat['avatarUrl'] as String?;

            final isUnread = !isMe && !lastMessageSeen;

            return ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(friendUid: friendUid, friendName: friendName),
                  ),
                ).then((_) => setState(() {}));
              },
              leading: _buildUserAvatar(
                avatarType: avatarType,
                premiumAvatarId: premiumAvatarId,
                avatarUrl: avatarUrl,
                initial: friendName.isNotEmpty ? friendName[0] : 'U',
                radius: 20,
              ),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    friendName,
                    style: TextStyle(
                      color: AppColors.onBackground,
                      fontWeight: isUnread ? FontWeight.w900 : FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  if (timeStr.isNotEmpty)
                    Text(
                      timeStr,
                      style: TextStyle(
                        color: isUnread ? AppColors.primary : AppColors.onSurface,
                        fontWeight: isUnread ? FontWeight.bold : FontWeight.normal,
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
              subtitle: Text(
                isMe ? 'Anda: $lastMessage' : lastMessage,
                style: TextStyle(
                  color: isUnread ? AppColors.onBackground : AppColors.onSurface,
                  fontWeight: isUnread ? FontWeight.w600 : FontWeight.normal,
                  fontSize: 12,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isUnread)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Colors.redAccent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: isUnread ? AppColors.primary : AppColors.onSurface,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Profil Pengguna')),
        body: Center(
          child: Text('Anda belum masuk.', style: TextStyle(color: AppColors.onSurface)),
        ),
      );
    }

    final initial = _displayName.isNotEmpty ? _displayName[0].toUpperCase() : 'U';
    final badgeInfo = _getContributorBadge(_myContributions.length);
    final bannerColors = bannerGradients[_bannerGradientIndex];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadProfileData();
          await _loadMyContributions();
        },
        color: AppColors.primary,
        backgroundColor: AppColors.surface,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. BANNER & PROFILE PHOTO SECTION
              Stack(
                clipBehavior: Clip.none,
                children: [
                  // Banner background rendering
                  _buildBannerBackground(bannerColors),
                  
                  // Top overlay options
                  Positioned.fill(
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.15), // Subtle overlay
                    ),
                  ),

                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back, color: Colors.white),
                            onPressed: () => Navigator.pop(context),
                          ),
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.palette, color: Colors.white),
                                tooltip: 'Pilih Banner',
                                onPressed: _showBannerSelector,
                              ),
                              IconButton(
                                icon: Icon(Icons.logout, color: AppColors.error),
                                tooltip: 'Keluar Akun',
                                onPressed: _signOut,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Profile Photo (Overlap)
                  Positioned(
                    bottom: -50,
                    left: 24,
                    child: Stack(
                      children: [
                        GestureDetector(
                          onTap: _showAvatarPicker,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.background, width: 4),
                            ),
                            child: Hero(
                              tag: 'profile_avatar_tag',
                              child: _buildAvatarWidget(
                                _avatarType,
                                _premiumAvatarId,
                                _localImagePath,
                                user.photoURL,
                                initial,
                                48,
                              ),
                            ),
                          ),
                        ),
                        // Small camera edit badge
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: _showAvatarPicker,
                            child: CircleAvatar(
                              radius: 14,
                              backgroundColor: AppColors.primary,
                              child: const Icon(Icons.camera_alt, size: 12, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 60),

              // 2. NAME, BADGE & BIO SECTION
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Display Name & Edit Icon
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: _showEditUsernameDialog,
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    _displayName,
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.onBackground,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(Icons.edit, size: 16, color: AppColors.onSurface),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 6),

                    // Contributor Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (badgeInfo['color'] as Color).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: (badgeInfo['color'] as Color).withValues(alpha: 0.3),
                          width: 1,
                        ),
                        boxShadow: badgeInfo['glow'] == true
                            ? [
                                BoxShadow(
                                  color: (badgeInfo['color'] as Color).withValues(alpha: 0.2),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                )
                              ]
                            : null,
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
                    ).animate().scale(duration: 400.ms, curve: Curves.easeOutBack),

                    const SizedBox(height: 16),

                    // Bio Card (Click to Edit)
                    GestureDetector(
                      onTap: _showEditBioDialog,
                      child: Container(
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Bio',
                                  style: TextStyle(
                                    color: AppColors.onSurface,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                Icon(Icons.edit, size: 12, color: AppColors.onSurface),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _bio.trim().isEmpty ? 'Tambah biodata kustom untuk profil musik Anda...' : _bio,
                              style: TextStyle(
                                color: _bio.trim().isEmpty ? AppColors.onSurface.withValues(alpha: 0.6) : AppColors.onBackground,
                                fontSize: 13,
                                fontStyle: _bio.trim().isEmpty ? FontStyle.italic : FontStyle.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // 3. TAB SELECTOR PANEL
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  children: [
                    _buildTabItem(0, 'Kontribusi', Icons.library_music_outlined),
                    _buildTabItem(1, 'Teman', Icons.people_outline),
                    _buildTabItem(2, 'Chat', Icons.chat_bubble_outline),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 4. ACTIVE TAB PANEL CONTENT
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: AnimatedSwitcher(
                  duration: 250.ms,
                  child: _activeTab == 0
                      ? _buildContributionsTab()
                      : _activeTab == 1
                          ? _buildFriendsTab()
                          : _buildChatsTab(),
                ),
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchUsersWidget extends StatefulWidget {
  final CloudService cloudService;
  final Widget Function({
    required String? avatarType,
    required String? premiumAvatarId,
    required String? avatarUrl,
    required String initial,
    double radius,
  }) buildAvatarHelper;

  const _SearchUsersWidget({
    required this.cloudService,
    required this.buildAvatarHelper,
  });

  @override
  State<_SearchUsersWidget> createState() => _SearchUsersWidgetState();
}

class _SearchUsersWidgetState extends State<_SearchUsersWidget> {
  final _controller = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  bool _searching = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _performSearch() async {
    final query = _controller.text.trim();
    if (query.isEmpty) {
      setState(() => _results = []);
      return;
    }
    setState(() => _searching = true);
    try {
      final list = await widget.cloudService.searchUsers(query);
      setState(() {
        _results = list;
      });
    } catch (e) {
      debugPrint('Error searching users: $e');
    } finally {
      setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Drag indicator
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.divider.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          
          Text(
            'Cari Teman',
            style: TextStyle(
              color: AppColors.onBackground,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          
          // Search input field
          TextField(
            controller: _controller,
            style: TextStyle(color: AppColors.onBackground),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _performSearch(),
            decoration: InputDecoration(
              hintText: 'Cari nama pengguna...',
              hintStyle: TextStyle(color: AppColors.onSurface.withValues(alpha: 0.6)),
              prefixIcon: Icon(Icons.search, color: AppColors.onSurface),
              suffixIcon: IconButton(
                icon: Icon(Icons.clear, color: AppColors.onSurface),
                onPressed: () {
                  _controller.clear();
                  _performSearch();
                },
              ),
              filled: true,
              fillColor: AppColors.surfaceVariant.withValues(alpha: 0.4),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide(color: AppColors.divider.withValues(alpha: 0.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide(color: AppColors.primary),
              ),
            ),
          ),
          const SizedBox(height: 16),
          
          // Results
          Expanded(
            child: _searching
                ? Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation(AppColors.primary),
                    ),
                  )
                : _results.isEmpty
                    ? Center(
                        child: Text(
                          _controller.text.trim().isEmpty
                              ? 'Ketik nama teman Anda untuk mencari'
                              : 'Tidak ada pengguna ditemukan',
                          style: TextStyle(color: AppColors.onSurface, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _results.length,
                        itemBuilder: (context, index) {
                          final item = _results[index];
                          final name = item['displayName'] as String;
                          final bio = item['bio'] as String;
                          final uid = item['uid'] as String;
                          
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(vertical: 4),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => PublicProfileScreen(
                                    uid: uid,
                                    fallbackName: name,
                                  ),
                                ),
                              ).then((_) {
                                // Re-run search/refresh to reflect friendship changes
                                _performSearch();
                              });
                            },
                            leading: widget.buildAvatarHelper(
                              avatarType: item['avatarType'] as String?,
                              premiumAvatarId: item['premiumAvatarId'] as String?,
                              avatarUrl: item['avatarUrl'] as String?,
                              initial: name.isNotEmpty ? name[0] : 'U',
                              radius: 20,
                            ),
                            title: Text(
                              name,
                              style: TextStyle(
                                color: AppColors.onBackground,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              bio.isNotEmpty ? bio : 'Ketuk untuk melihat profil & berteman',
                              style: TextStyle(color: AppColors.onSurface, fontSize: 11),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Icon(Icons.chevron_right, size: 16, color: AppColors.onSurface),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
