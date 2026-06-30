import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../services/backup_service.dart';
import '../services/update_service.dart';
import '../widgets/update_dialog.dart';
import '../theme/app_theme.dart';
import 'equalizer_screen.dart';
import 'onboarding_screen.dart';
import 'stats_screen.dart';
import 'theme_settings_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'profile_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _avatarType;
  String? _premiumAvatarId;
  String? _localImagePath;
  bool _showcaseStarted = false;

  @override
  void initState() {
    super.initState();
    _loadProfileLocal();
  }

  Future<void> _loadProfileLocal() async {
    final user = AuthService().currentUser;
    if (user == null) return;

    final prefs = await SharedPreferences.getInstance();
    
    // Use user-specific key for profile image path, with fallback to global key
    String? localPath = prefs.getString('custom_profile_image_path_${user.uid}');
    if (localPath == null) {
      localPath = prefs.getString('custom_profile_image_path');
      if (localPath != null) {
        await prefs.setString('custom_profile_image_path_${user.uid}', localPath);
      }
    }
    
    final localAvatarType = prefs.getString('user_avatar_type_${user.uid}');
    final localPremiumId = prefs.getString('user_premium_avatar_id_${user.uid}');

    setState(() {
      _localImagePath = localPath;
      _avatarType = localAvatarType;
      _premiumAvatarId = localPremiumId;
    });
  }

  Widget _buildAvatarWidget(String? avatarType, String? premiumAvatarId, String? localImagePath, String? googlePhotoUrl, String initial, double radius) {
    if (avatarType == 'google' && googlePhotoUrl != null) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: NetworkImage(googlePhotoUrl),
      );
    } else if (avatarType == 'custom' && localImagePath != null && File(localImagePath).existsSync()) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: FileImage(File(localImagePath)),
      );
    } else if (avatarType == 'premium' && premiumAvatarId != null) {
      final colors = _getPremiumAvatarColors(premiumAvatarId);
      final icon = _getPremiumAvatarIcon(premiumAvatarId);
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

  @override
  Widget build(BuildContext context) {
    return ShowCaseWidget(
      builder: (showcaseContext) {
        // Trigger showcase tour for profile card once settings page is loaded
        if (!_showcaseStarted) {
          _showcaseStarted = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            Future.delayed(const Duration(milliseconds: 650), () {
              if (!mounted) return;
              if (TourKeys.settingsProfile.currentContext != null) {
                try {
                  ShowCaseWidget.of(showcaseContext).startShowCase([TourKeys.settingsProfile]);
                } catch (e) {
                  debugPrint('[Tour] Settings showcase error: $e');
                }
              }
            });
          });
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: const Text('Pengaturan')),
          body: ListView(
            children: [
              Showcase(
                key: TourKeys.settingsProfile,
                title: 'Lyrion Cloud & Profil',
                description: 'Akses profil cloud Anda untuk mengganti bio, foto profil premium, banner kustom/video, serta mengelola pertemanan & chat.',
                child: StreamBuilder<User?>(
                  stream: AuthService().authStateChanges,
                  initialData: AuthService().currentUser,
                  builder: (context, snapshot) {
                    final user = snapshot.data;
                    if (user != null) {
                      final displayName = user.displayName ?? user.email?.split('@').first ?? 'User Lyrion';
                      final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';
                      return InkWell(
                        onTap: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
                          _loadProfileLocal();
                        },
                        child: Container(
                          margin: const EdgeInsets.all(16),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.divider, width: 1),
                          ),
                          child: Row(
                            children: [
                              Hero(
                                tag: 'profile_avatar_tag',
                                child: _buildAvatarWidget(
                                  _avatarType,
                                  _premiumAvatarId,
                                  _localImagePath,
                                  user.photoURL,
                                  initial,
                                  28,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      style: TextStyle(color: AppColors.onBackground, fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      user.email ?? '',
                                      style: TextStyle(color: AppColors.onSurface, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right, color: AppColors.onSurface),
                            ],
                          ),
                        ),
                      );
                    } else {
                      return Container(
                        margin: const EdgeInsets.all(16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.divider.withValues(alpha: 0.5), width: 1),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: AppColors.onSurface.withValues(alpha: 0.1),
                              child: Icon(Icons.person_outline, color: AppColors.onSurface),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Masuk ke Lyrion Cloud',
                                    style: TextStyle(color: AppColors.onBackground, fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Bagikan playlist & nikmati fitur cloud.',
                                    style: TextStyle(color: AppColors.onSurface, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              ),
                              child: const Text('Masuk', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      );
                    }
                  },
                ),
              ),
              _section('Pemutaran'),
              // Sleep Timer
              Consumer<PlayerProvider>(
                builder: (_, player, __) {
                  final active = player.sleepTimerActive;
                  final remaining = player.sleepTimeRemaining;
                  return _tile(
                    icon: Icons.bedtime_outlined,
                    title: 'Sleep Timer',
                    subtitle: active && remaining != null
                        ? 'Aktif: ${remaining.inMinutes} menit lagi'
                        : 'Matikan musik otomatis',
                    trailing: active
                        ? Icon(Icons.check_circle, color: AppColors.primary)
                        : null,
                    onTap: () => _showSleepTimer(context, player),
                  );
                },
              ),
              // Playback Speed
              Consumer<PlayerProvider>(
                builder: (_, player, __) => _tile(
                  icon: Icons.speed,
                  title: 'Kecepatan Pemutaran',
                  subtitle: '${player.speed}x',
                  onTap: () => _showSpeedPicker(context, player),
                ),
              ),
              // Crossfade
              Consumer<PlayerProvider>(
                builder: (_, player, __) => _tile(
                  icon: Icons.swap_horizontal_circle_outlined,
                  title: 'Crossfade',
                  subtitle: player.crossfadeSeconds > 0
                      ? '${player.crossfadeSeconds} detik'
                      : 'Mati (lagu langsung berganti)',
                  onTap: () => _showCrossfadePicker(context, player),
                ),
              ),
              // Equalizer
              _tile(
                icon: Icons.equalizer,
                title: 'Equalizer',
                subtitle: 'Atur bass, treble, dan preset',
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const EqualizerScreen())),
              ),

              _section('Tampilan'),
              _tile(
                icon: Icons.palette_outlined,
                title: 'Tema',
                subtitle: 'Preset & warna aksen custom',
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ThemeSettingsScreen())),
              ),

              _section('Library'),
              _tile(
                icon: Icons.bar_chart,
                title: 'Statistik & Riwayat',
                subtitle: 'Lagu terbanyak diputar & baru diputar',
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const StatsScreen())),
              ),

              _section('Data'),
              _tile(
                icon: Icons.backup_outlined,
                title: 'Backup Data',
                subtitle: 'Pilih: semua, favorit, playlist, atau album',
                onTap: () => _doBackup(context),
              ),
              _tile(
                icon: Icons.restore,
                title: 'Restore Data',
                subtitle: 'Pulihkan dari file backup (.zip) — bisa antar device',
                onTap: () => _doRestore(context),
              ),
              _tile(
                icon: Icons.cleaning_services_outlined,
                title: 'Scan & Bersihkan Library',
                subtitle: 'Cari lagu yang file-nya hilang & hapus dari library',
                onTap: () => _doScanAndClean(context),
              ),

              _section('Bantuan'),
              _tile(
                icon: Icons.school_outlined,
                title: 'Lihat Tutorial Lagi',
                subtitle: 'Slide pengenalan fitur (per halaman)',
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const OnboardingScreen(isReview: true))),
              ),
              _tile(
                icon: Icons.tour_outlined,
                title: 'Mulai Tur Interaktif',
                subtitle: 'Tunjukkan tombol & fitur langsung di app',
                onTap: () async {
                  TourController.switchTab?.call(0);
                  Navigator.pop(context);
                  await Future.delayed(const Duration(milliseconds: 1000));
                  final ctx = TourController.showcaseContext;
                  if (ctx == null) {
                    debugPrint('[Tour] Settings: showcase context null');
                    return;
                  }
                  // Filter key yang valid (currentContext tidak null)
                  final allKeys = [
                    TourKeys.addBtn,
                    TourKeys.settingsBtn,
                    TourKeys.favCard,
                    TourKeys.songList,
                    TourKeys.navBar,
                  ];
                  final valid =
                      allKeys.where((k) => k.currentContext != null).toList();
                  debugPrint(
                      '[Tour] Settings: ${valid.length}/${allKeys.length} keys valid');
                  if (valid.isEmpty) return;
                  try {
                    ShowCaseWidget.of(ctx).startShowCase(valid);
                  } catch (e) {
                    debugPrint('[Tour] Settings start error: $e');
                  }
                },
              ),

              _section('Aplikasi'),
              _tile(
                icon: Icons.system_update_alt,
                title: 'Cek Pembaruan',
                subtitle: 'Periksa apakah ada versi terbaru',
                onTap: () => _checkForUpdate(context),
              ),

              const SizedBox(height: 24),
              Center(
                child: Text('Lyrion v1.0',
                    style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  // ── Sleep Timer picker ─────────────────────────────────────────────────────
  void _showSleepTimer(BuildContext context, PlayerProvider player) {
    final options = [15, 30, 45, 60, 90];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          Text('Sleep Timer',
              style: TextStyle(
                  color: AppColors.onBackground,
                  fontSize: 16,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...options.map((m) => ListTile(
                leading: Icon(Icons.bedtime, color: AppColors.onSurface),
                title: Text('$m menit',
                    style: TextStyle(color: AppColors.onBackground)),
                onTap: () {
                  player.startSleepTimer(Duration(minutes: m));
                  Navigator.pop(ctx);
                },
              )),
          if (player.sleepTimerActive)
            ListTile(
              leading: Icon(Icons.cancel, color: AppColors.error),
              title: Text('Matikan Timer',
                  style: TextStyle(color: AppColors.error)),
              onTap: () {
                player.cancelSleepTimer();
                Navigator.pop(ctx);
              },
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ── Crossfade picker ────────────────────────────────────────────────────────
  void _showCrossfadePicker(BuildContext context, PlayerProvider player) {
    final options = [0, 3, 5, 8, 10, 12];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          Text('Crossfade',
              style: TextStyle(
                  color: AppColors.onBackground,
                  fontSize: 16,
                  fontWeight: FontWeight.bold)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
            child: Text(
              'Transisi mulus antar lagu — fade out + fade in dengan durasi tertentu',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.onSurface, fontSize: 12),
            ),
          ),
          ...options.map((s) => ListTile(
                title: Text(s == 0 ? 'Mati' : '$s detik',
                    style: TextStyle(
                        color: player.crossfadeSeconds == s
                            ? AppColors.primary
                            : AppColors.onBackground,
                        fontWeight: player.crossfadeSeconds == s
                            ? FontWeight.bold
                            : FontWeight.normal)),
                trailing: player.crossfadeSeconds == s
                    ? Icon(Icons.check, color: AppColors.primary)
                    : null,
                onTap: () {
                  player.setCrossfadeSeconds(s);
                  Navigator.pop(ctx);
                },
              )),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ── Speed picker ────────────────────────────────────────────────────────────
  void _showSpeedPicker(BuildContext context, PlayerProvider player) {
    final speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          Text('Kecepatan Pemutaran',
              style: TextStyle(
                  color: AppColors.onBackground,
                  fontSize: 16,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...speeds.map((s) => ListTile(
                title: Text('${s}x',
                    style: TextStyle(
                        color: player.speed == s
                            ? AppColors.primary
                            : AppColors.onBackground,
                        fontWeight: player.speed == s
                            ? FontWeight.bold
                            : FontWeight.normal)),
                trailing: player.speed == s
                    ? Icon(Icons.check, color: AppColors.primary)
                    : null,
                onTap: () {
                  player.setSpeed(s);
                  Navigator.pop(ctx);
                },
              )),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ── Backup ──────────────────────────────────────────────────────────────────
  Future<void> _doBackup(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);

    // Pilih scope backup
    final scope = await showModalBottomSheet<BackupScope>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          Text('Pilih Cakupan Backup',
              style: TextStyle(
                  color: AppColors.onBackground,
                  fontSize: 16,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _backupOption(ctx, BackupScope.all, Icons.backup, AppColors.primary),
          _backupOption(
              ctx, BackupScope.favorites, Icons.favorite, Colors.redAccent),
          _backupOption(ctx, BackupScope.playlists, Icons.queue_music,
              AppColors.primary),
          _backupOption(
              ctx, BackupScope.albums, Icons.album, AppColors.primary),
          const SizedBox(height: 16),
        ],
      ),
    );
    if (scope == null) return;

    // Loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Card(
          color: AppColors.surfaceVariant,
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.primary),
                SizedBox(height: 16),
                Text('Membuat backup...',
                    style: TextStyle(color: AppColors.onBackground)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final svc = BackupService();
      final zipPath = await svc.exportAndShare(scope: scope);
      if (context.mounted) Navigator.pop(context); // tutup loading
      _showBackupResult(context, zipPath, scope);
    } catch (e) {
      if (context.mounted) Navigator.pop(context); // tutup loading
      messenger.showSnackBar(SnackBar(
        content: Text('Gagal backup: $e'),
        backgroundColor: Colors.redAccent,
      ));
    }
  }

  // Tampilkan dialog hasil backup dengan path & tombol share
  void _showBackupResult(BuildContext context, String zipPath, BackupScope scope) {
    final fileSize = File(zipPath).lengthSync();
    final sizeMb = (fileSize / 1024 / 1024).toStringAsFixed(1);
    final fileName = zipPath.split(RegExp(r'[\\/]')).last;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.primary, size: 22),
            SizedBox(width: 8),
            Text('Backup Berhasil',
                style: TextStyle(color: AppColors.onBackground, fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Backup ${scope.label.toLowerCase()} ($sizeMb MB)',
                style: TextStyle(color: AppColors.onBackground)),
            const SizedBox(height: 12),
            Text('Tersimpan di:',
                style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                zipPath,
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 11,
                    fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 12),
            Text('Nama file: $fileName',
                style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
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
  }

  Widget _backupOption(
          BuildContext ctx, BackupScope scope, IconData icon, Color color) =>
      ListTile(
        leading: Icon(icon, color: color),
        title: Text(scope.label,
            style: TextStyle(color: AppColors.onBackground)),
        subtitle: Text(scope.description,
            style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
        onTap: () => Navigator.pop(ctx, scope),
      );

  // ── Scan & Clean Missing Songs ────────────────────────────────────────────
  Future<void> _doScanAndClean(BuildContext context) async {
    final library = context.read<LibraryProvider>();
    final messenger = ScaffoldMessenger.of(context);

    // Tampilkan loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    final missing = await library.findMissingSongs();
    if (!context.mounted) return;
    Navigator.pop(context); // close loading

    if (missing.isEmpty) {
      messenger.showSnackBar(SnackBar(
        content: const Text('✅ Library bersih — semua file ditemukan.'),
        backgroundColor: AppColors.primary,
      ));
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Text('${missing.length} lagu hilang',
            style: TextStyle(color: AppColors.onBackground)),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'File audio berikut tidak ditemukan di perangkat. Hapus dari library?',
                style: TextStyle(color: AppColors.onSurface, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: missing.length,
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '• ${missing[i].title} — ${missing[i].artist}',
                      style: TextStyle(
                          color: AppColors.onBackground, fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal',
                style: TextStyle(color: AppColors.onSurface)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: Text('Hapus ${missing.length} Lagu'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    final count = await library.cleanMissingSongs(missing);
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(
      content: Text('🗑️ $count lagu dihapus dari library.'),
      backgroundColor: AppColors.primary,
    ));
  }

  // ── Restore ───────────────────────────────────────────────────────────────────
  Future<void> _doRestore(BuildContext context) async {
    final library = context.read<LibraryProvider>();
    final messenger = ScaffoldMessenger.of(context);

    // Pilih sumber: ZIP atau Folder
    final source = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          Text('Restore Data',
              style: TextStyle(
                  color: AppColors.onBackground,
                  fontSize: 16,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Data lama akan diganti. Lagu, cover, video & lirik akan dipulihkan.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.onSurface, fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: Icon(Icons.folder_zip,
                color: AppColors.onBackground),
            title: Text('Pilih file ZIP',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text('File backup .zip dari Lyrion',
                style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () => Navigator.pop(ctx, 'zip'),
          ),
          ListTile(
            leading: Icon(Icons.description_outlined,
                color: AppColors.onBackground),
            title: Text('Pilih file data.json',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text(
                'Dari folder hasil extract ZIP (untuk kasus ZIP rusak)',
                style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () => Navigator.pop(ctx, 'folder'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
    if (source == null) return;

    // Loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Card(
          color: AppColors.surfaceVariant,
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.primary),
                SizedBox(height: 16),
                Text('Memulihkan data...',
                    style: TextStyle(color: AppColors.onBackground)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final svc = BackupService();
      final result = source == 'zip'
          ? await svc.importFromZipFile()
          : await svc.importFromFolder();

      if (context.mounted) Navigator.pop(context); // tutup loading

      if (result.cancelled) {
        messenger.showSnackBar(
            const SnackBar(content: Text('Restore dibatalkan')));
        return;
      }

      await library.loadAll();
      messenger.showSnackBar(SnackBar(
        content: Text(
            '✓ Restore selesai! ${result.totalMediaFiles} file dipulihkan\n${result.summary}'),
        backgroundColor: AppColors.primary,
        duration: const Duration(seconds: 4),
      ));
    } catch (e) {
      if (context.mounted) Navigator.pop(context); // tutup loading
      messenger.showSnackBar(SnackBar(
        content: Text('Gagal restore: $e'),
        backgroundColor: Colors.redAccent,
        duration: const Duration(seconds: 5),
      ));
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────────
  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Text(title,
            style: TextStyle(
                color: AppColors.primary,
                fontSize: 13,
                fontWeight: FontWeight.bold)),
      );

  // ── Cek Pembaruan manual ───────────────────────────────────────────────────
  Future<void> _checkForUpdate(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(
      content: Text('Memeriksa pembaruan…'),
      duration: Duration(seconds: 2),
    ));

    final info = await UpdateService().fetchLatest();
    if (!context.mounted) return;

    if (info == null) {
      messenger.showSnackBar(SnackBar(
        content: const Text('Tidak dapat memeriksa pembaruan saat ini. '
            'Pastikan info versi sudah dikonfigurasi & koneksi aktif.'),
        backgroundColor: AppColors.error,
      ));
      return;
    }

    final available = await UpdateService().isUpdateAvailable(info);
    if (!context.mounted) return;

    if (available) {
      await UpdateDialog.show(context, info);
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text('Kamu sudah memakai versi terbaru (v${info.latestVersion}).'),
        backgroundColor: AppColors.primary,
      ));
    }
  }

  Widget _tile({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    required VoidCallback onTap,
  }) =>
      ListTile(
        leading: Icon(icon, color: AppColors.onBackground),
        title: Text(title, style: TextStyle(color: AppColors.onBackground)),
        subtitle: subtitle != null
            ? Text(subtitle,
                style: TextStyle(color: AppColors.onSurface, fontSize: 12))
            : null,
        trailing: trailing ??
            Icon(Icons.chevron_right, color: AppColors.onSurface),
        onTap: onTap,
      );
}
