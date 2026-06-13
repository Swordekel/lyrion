import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import 'providers/player_provider.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/now_playing_screen.dart';
import 'screens/search_screen.dart';
import 'screens/community_screen.dart';
import 'theme/app_theme.dart';
import 'utils/responsive.dart';
import 'widgets/bottom_player_bar.dart';
import 'widgets/cover_art.dart';

/// Global keys untuk showcase tour — diakses dari HomeScreen, SearchScreen, LibraryScreen.
class TourKeys {
  // Home
  static final addBtn = GlobalKey();
  static final settingsBtn = GlobalKey();
  static final favCard = GlobalKey();
  static final songList = GlobalKey();
  // Nav bar (dipasang via overlay di app.dart)
  static final navBar = GlobalKey();
  // Search
  static final searchField = GlobalKey();
  static final searchTabs = GlobalKey();
  static final onlineBtn = GlobalKey();
  // Library
  static final libTabs = GlobalKey();
  static final libAddBtn = GlobalKey();
  // Community
  static final commSearch = GlobalKey();
  static final commCats = GlobalKey();
  static final commList = GlobalKey();
  // Settings
  static final settingsProfile = GlobalKey();
}

/// Controller global untuk akses tour dari Settings & lainnya.
class TourController {
  static BuildContext? showcaseContext;
  // ignore: prefer_function_declarations_over_variables
  static void Function(int tabIndex)? switchTab;
}

class VibeApp extends StatefulWidget {
  /// Jika true, tur otomatis dimulai setelah app masuk
  final bool startTour;
  const VibeApp({super.key, this.startTour = false});

  @override
  State<VibeApp> createState() => _VibeAppState();
}

class _VibeAppState extends State<VibeApp> {
  int _tab = 0;
  bool _tourTriggered = false;
  bool _isTransitioningTour = false;

  final _screens = [HomeScreen(), SearchScreen(), LibraryScreen(), const CommunityScreen()];

  // Filter keys yang valid (currentContext tidak null)
  List<GlobalKey> _validKeys(List<GlobalKey> keys) {
    final valid = keys.where((k) => k.currentContext != null).toList();
    debugPrint('[Tour] Valid keys: ${valid.length}/${keys.length}');
    return valid;
  }

  List<GlobalKey> _getHomeKeys() => [
        TourKeys.addBtn,
        TourKeys.settingsBtn,
        TourKeys.favCard,
        TourKeys.songList,
        TourKeys.navBar, // satu spotlight untuk seluruh bottom nav
      ];

  List<GlobalKey> _getSearchKeys() => [
        TourKeys.searchField,
        TourKeys.searchTabs,
        TourKeys.onlineBtn,
      ];

  List<GlobalKey> _getLibraryKeys() => [
        TourKeys.libTabs,
        TourKeys.libAddBtn,
      ];

  List<GlobalKey> _getCommunityKeys() => [
        TourKeys.commSearch,
        TourKeys.commCats,
        TourKeys.commList,
      ];

  // Dipanggil saat 1 set tur selesai natural (semua step ditap)
  void _onTourSetFinished() {
    if (_isTransitioningTour) {
      debugPrint('[Tour] Blocked duplicate onFinish call during transition');
      return;
    }
    debugPrint('[Tour] onFinish — tab now: $_tab');
    final ctx = TourController.showcaseContext;
    if (ctx == null || !mounted) return;

    if (_tab == 0) {
      _isTransitioningTour = true;
      _switchTabAndStartTour(1, _getSearchKeys());
    } else if (_tab == 1) {
      _isTransitioningTour = true;
      _switchTabAndStartTour(2, _getLibraryKeys());
    } else if (_tab == 2) {
      _isTransitioningTour = true;
      _switchTabAndStartTour(3, _getCommunityKeys());
    } else if (_tab == 3) {
      setState(() => _tab = 0);
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
        content: const Text('🎉 Tur selesai! Selamat menggunakan Lyrion.'),
        backgroundColor: AppColors.primary,
        duration: const Duration(seconds: 3),
      ));
    }
  }

  void _switchTabAndStartTour(int newTab, List<GlobalKey> keys) {
    setState(() => _tab = newTab);
    // Tunggu IndexedStack pindah + widget render (lebih lama untuk safety)
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      final ctx = TourController.showcaseContext;
      if (ctx == null) {
        debugPrint('[Tour] showcase context null');
        _isTransitioningTour = false;
        return;
      }
      final valid = _validKeys(keys);
      if (valid.isEmpty) {
        debugPrint('[Tour] No valid keys for tab $newTab — skip');
        _isTransitioningTour = false;
        // Tetap lanjut chain meski kosong
        _onTourSetFinished();
        return;
      }
      try {
        ShowCaseWidget.of(ctx).startShowCase(valid);
        debugPrint('[Tour] Started tour for tab $newTab with ${valid.length} keys');
      } catch (e) {
        debugPrint('[Tour] startShowCase error: $e');
      } finally {
        _isTransitioningTour = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Bungkus dengan ShowCaseWidget agar showcase bisa dipakai di seluruh app
    return ShowCaseWidget(
      onFinish: _onTourSetFinished,
      builder: (ctx) {
        // Simpan ke TourController agar bisa dipakai dari Settings juga
        TourController.showcaseContext = ctx;
        TourController.switchTab = (i) {
          if (mounted) setState(() => _tab = i);
        };

        if (widget.startTour && !_tourTriggered) {
          _tourTriggered = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            Future.delayed(const Duration(milliseconds: 1000), () {
              if (!mounted) return;
              final c = TourController.showcaseContext;
              if (c == null) return;
              final valid = _validKeys(_getHomeKeys());
              if (valid.isEmpty) {
                debugPrint('[Tour] No valid Home keys');
                return;
              }
              try {
                ShowCaseWidget.of(c).startShowCase(valid);
                debugPrint('[Tour] Started Home tour with ${valid.length} keys');
              } catch (e) {
                debugPrint('[Tour] Initial start error: $e');
              }
            });
          });
        }

        final isTablet = Responsive.isTablet(ctx);
        return isTablet
            ? _buildTabletLayout(ctx)
            : _buildPhoneLayout(ctx);
      },
    );
  }

  // ── Phone layout ──────────────────────────────────────────────────────────
  Widget _buildPhoneLayout(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(index: _tab, children: _screens),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BottomPlayerBar(),
          // Bungkus NavigationBar dengan Showcase agar bisa di-spotlight saat tour
          Showcase(
            key: TourKeys.navBar,
            title: 'Navigasi Tab',
            description:
                'Switch antara Home, Search (cari & download), dan Library (playlist & album).',
            child: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              backgroundColor: AppColors.playerBar,
              indicatorColor: Colors.transparent,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home, color: AppColors.onBackground),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search_outlined),
                  selectedIcon: Icon(Icons.search, color: AppColors.onBackground),
                  label: 'Search',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music, color: AppColors.onBackground),
                  label: 'Library',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people, color: AppColors.onBackground),
                  label: 'Komunitas',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Tablet layout ─────────────────────────────────────────────────────────
  Widget _buildTabletLayout(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final showLabels = Responsive.showSidebarLabels(context);
    final sidebarW = Responsive.sidebarWidth(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          // Side navigation
          Container(
            width: sidebarW,
            color: AppColors.playerBar,
            child: SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  // Logo
                  showLabels
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 32, height: 32,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.music_note, color: Colors.white, size: 20),
                              ),
                              const SizedBox(width: 10),
                              Text('Lyrion',
                                  style: TextStyle(color: AppColors.onBackground,
                                      fontSize: 20, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Container(
                            width: 36, height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.music_note, color: Colors.white, size: 20),
                          ),
                        ),
                  const SizedBox(height: 16),
                  // Nav items
                  _NavItem(icon: Icons.home_outlined, selectedIcon: Icons.home,
                      label: 'Home', selected: _tab == 0, showLabel: showLabels,
                      onTap: () => setState(() => _tab = 0)),
                  _NavItem(icon: Icons.search_outlined, selectedIcon: Icons.search,
                      label: 'Search', selected: _tab == 1, showLabel: showLabels,
                      onTap: () => setState(() => _tab = 1)),
                  _NavItem(icon: Icons.library_music_outlined, selectedIcon: Icons.library_music,
                      label: 'Library', selected: _tab == 2, showLabel: showLabels,
                      onTap: () => setState(() => _tab = 2)),
                  _NavItem(icon: Icons.people_outline, selectedIcon: Icons.people,
                      label: 'Komunitas', selected: _tab == 3, showLabel: showLabels,
                      onTap: () => setState(() => _tab = 3)),

                  const Spacer(),

                  // Mini player — hanya di tablet besar
                  if (player.currentSong != null && showLabels)
                    _SidebarMiniPlayer(player: player),

                  // Icon play/pause saja untuk tablet kecil
                  if (player.currentSong != null && !showLabels)
                    _IconMiniPlayer(player: player),

                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),

          Container(width: 0.5, color: AppColors.divider),

          // Konten utama
          Expanded(
            child: IndexedStack(index: _tab, children: _screens),
          ),
        ],
      ),
    );
  }
}

// ── Nav item untuk tablet ──────────────────────────────────────────────────
class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: showLabel ? '' : label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          margin: showLabel
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 4)
              : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          padding: showLabel
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 12)
              : const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary.withValues(alpha: 0.15) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: showLabel
              ? Row(
                  children: [
                    Icon(selected ? selectedIcon : icon,
                        color: selected ? AppColors.primary : AppColors.onSurface, size: 22),
                    const SizedBox(width: 14),
                    Text(label,
                        style: TextStyle(
                          color: selected ? AppColors.primary : AppColors.onSurface,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                          fontSize: 15,
                        )),
                  ],
                )
              : Center(
                  child: Icon(selected ? selectedIcon : icon,
                      color: selected ? AppColors.primary : AppColors.onSurface, size: 24),
                ),
        ),
      ),
    );
  }
}

// ── Icon mini player untuk tablet kecil (72px sidebar) ───────────────────
class _IconMiniPlayer extends StatelessWidget {
  final PlayerProvider player;
  const _IconMiniPlayer({required this.player});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: player.togglePlay,
          child: Container(
            width: 40, height: 40,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary,
            ),
            child: Icon(
              player.isPlaying ? Icons.pause : Icons.play_arrow,
              color: Colors.white, size: 22,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Mini player di sidebar tablet ─────────────────────────────────────────
class _SidebarMiniPlayer extends StatelessWidget {
  final PlayerProvider player;
  const _SidebarMiniPlayer({required this.player});

  @override
  Widget build(BuildContext context) {
    final song = player.currentSong!;
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => const NowPlayingScreen(),
          transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: CoverArt(path: song.coverPath, size: 40, borderRadius: 6),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(song.title,
                          style: TextStyle(
                              color: AppColors.onBackground,
                              fontSize: 12, fontWeight: FontWeight.w600),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(song.artist,
                          style: TextStyle(
                              color: AppColors.onSurface, fontSize: 10),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Progress bar
            StreamBuilder<Duration>(
              stream: player.player.positionStream,
              builder: (_, snap) {
                final pos = snap.data ?? Duration.zero;
                final dur = player.duration;
                final progress = dur.inMilliseconds > 0
                    ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
                    : 0.0;
                return LinearProgressIndicator(
                  value: progress,
                  backgroundColor: AppColors.divider,
                  valueColor: AlwaysStoppedAnimation(AppColors.primary),
                  minHeight: 2,
                  borderRadius: BorderRadius.circular(1),
                );
              },
            ),
            const SizedBox(height: 8),
            // Kontrol
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  icon: Icon(Icons.skip_previous, color: AppColors.onBackground, size: 20),
                  onPressed: player.skipPrevious,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                GestureDetector(
                  onTap: player.togglePlay,
                  child: Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle, color: AppColors.primary),
                    child: Icon(
                        player.isPlaying ? Icons.pause : Icons.play_arrow,
                        color: Colors.white, size: 20),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.skip_next, color: AppColors.onBackground, size: 20),
                  onPressed: player.skipNext,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
