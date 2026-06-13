import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app.dart';
import '../theme/app_theme.dart';

/// Tutorial pengenalan fitur saat user pertama kali install app.
/// Bisa di-skip kapan saja. Setelah selesai, flag disimpan agar tidak muncul lagi.
class OnboardingScreen extends StatefulWidget {
  /// Saat true (dari Settings/Bantuan), keluar pakai pop biasa.
  /// Saat false (dari splash first-run), navigasi ke VibeApp.
  final bool isReview;
  const OnboardingScreen({super.key, this.isReview = false});

  static const _kOnboardingDoneKey = 'onboarding_done';

  /// Apakah user sudah pernah lihat onboarding?
  static Future<bool> isDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kOnboardingDoneKey) ?? false;
  }

  static Future<void> markDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboardingDoneKey, true);
  }

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageCtrl = PageController();
  int _currentPage = 0;

  final List<_OnboardingPage> _pages = const [
    _OnboardingPage(
      icon: Icons.music_note,
      iconColor: Color(0xFF5BAED6),
      title: 'Selamat Datang di Lyrion',
      description:
          'Pemutar musik lokal dengan lirik sinkron, video background, dan banyak fitur lainnya.',
    ),
    _OnboardingPage(
      icon: Icons.library_music,
      iconColor: Color(0xFFFF7043),
      title: 'Tambah Lagu Kamu',
      description:
          'Tap ➕ di Home untuk import MP3 dari HP, atau cari & download lagu online lewat Search.',
    ),
    _OnboardingPage(
      icon: Icons.queue_music,
      iconColor: Color(0xFFB388FF),
      title: 'Playlist & Album',
      description:
          'Kelompokkan lagu kesukaan ke dalam playlist atau album. Tap ♥ untuk tandai favorit.',
    ),
    _OnboardingPage(
      icon: Icons.lyrics,
      iconColor: Color(0xFF1DB954),
      title: 'Lirik Sinkron',
      description:
          'Di Now Playing, tap ikon 📝 untuk lirik berjalan otomatis. Bisa edit timestamp lirik sendiri lewat LRC Editor.',
    ),
    _OnboardingPage(
      icon: Icons.palette,
      iconColor: Color(0xFFFF80AB),
      title: 'Personalisasi Tampilan',
      description:
          'Atur tema, warna aksen, dan pasang video atau foto sebagai background Home dari Settings → Tema.',
    ),
    _OnboardingPage(
      icon: Icons.share,
      iconColor: Color(0xFFFFD54F),
      title: 'Bagikan ke Teman',
      description:
          'Tap ⬇ di album/playlist/favorit untuk export ke file ZIP. Teman tinggal Restore Data — selesai!',
    ),
    _OnboardingPage(
      icon: Icons.tune,
      iconColor: Color(0xFF4FC3F7),
      title: 'Fitur Pelengkap',
      description:
          'Sleep timer, equalizer, crossfade, kecepatan putar, dan masih banyak lagi tersedia di Settings.',
    ),
  ];

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await OnboardingScreen.markDone();
    if (!mounted) return;

    // Mode review (dari Settings) → cukup pop
    if (widget.isReview) {
      Navigator.pop(context);
      return;
    }

    // Mode first-run → tanya dulu mau tur interaktif atau langsung
    final wantTour = await _askInteractiveTour();
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => VibeApp(startTour: wantTour ?? false),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  Future<bool?> _askInteractiveTour() async {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Row(
          children: [
            Icon(Icons.tour, color: AppColors.primary, size: 22),
            const SizedBox(width: 8),
            Text('Tur Singkat?',
                style: TextStyle(
                    color: AppColors.onBackground, fontSize: 16)),
          ],
        ),
        content: Text(
          'Mau lihat tur interaktif yang menunjukkan tombol & fitur langsung di dalam app?',
          style: TextStyle(color: AppColors.onSurface, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Nanti Saja',
                style: TextStyle(color: AppColors.onSurface)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Ya, Tunjukkan!'),
          ),
        ],
      ),
    );
  }

  void _next() {
    if (_currentPage < _pages.length - 1) {
      _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _currentPage == _pages.length - 1;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar: tombol Skip
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  const Spacer(),
                  TextButton(
                    onPressed: _finish,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.onSurface,
                    ),
                    child: const Text('Lewati',
                        style: TextStyle(fontSize: 14)),
                  ),
                ],
              ),
            ),

            // PageView: tutorial pages
            Expanded(
              child: PageView.builder(
                controller: _pageCtrl,
                onPageChanged: (i) => setState(() => _currentPage = i),
                itemCount: _pages.length,
                itemBuilder: (_, i) => _OnboardingPageView(page: _pages[i]),
              ),
            ),

            // Indicator dots
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pages.length, (i) {
                  final selected = i == _currentPage;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: selected ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary
                          : AppColors.onSurface.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
            ),

            // Bottom buttons: Kembali + Lanjut/Selesai
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: Row(
                children: [
                  // Tombol Kembali (hilang di page pertama)
                  if (_currentPage > 0)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pageCtrl.previousPage(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeOutCubic,
                        ),
                        style: OutlinedButton.styleFrom(
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          side: BorderSide(
                              color: AppColors.onSurface
                                  .withValues(alpha: 0.4)),
                        ),
                        child: Text('Kembali',
                            style: TextStyle(
                                color: AppColors.onBackground,
                                fontSize: 14)),
                      ),
                    )
                  else
                    const Expanded(child: SizedBox()),
                  const SizedBox(width: 12),
                  // Tombol Lanjut atau Mulai
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _next,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        isLast ? 'Mulai Pakai' : 'Lanjut',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingPage {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;

  const _OnboardingPage({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
  });
}

class _OnboardingPageView extends StatelessWidget {
  final _OnboardingPage page;
  const _OnboardingPageView({required this.page});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Icon besar dengan background lingkaran
          Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: page.iconColor.withValues(alpha: 0.15),
              boxShadow: [
                BoxShadow(
                  color: page.iconColor.withValues(alpha: 0.3),
                  blurRadius: 30,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: Icon(
              page.icon,
              size: 72,
              color: page.iconColor,
            ),
          )
              .animate()
              .scale(
                  duration: 600.ms,
                  curve: Curves.elasticOut,
                  begin: const Offset(0.5, 0.5))
              .fadeIn(duration: 400.ms),

          const SizedBox(height: 40),

          // Title
          Text(
            page.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.onBackground,
              fontSize: 26,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          )
              .animate()
              .fadeIn(delay: 200.ms, duration: 500.ms)
              .slideY(begin: 0.3, end: 0),

          const SizedBox(height: 16),

          // Description
          Text(
            page.description,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.onSurface,
              fontSize: 15,
              height: 1.6,
            ),
          )
              .animate()
              .fadeIn(delay: 400.ms, duration: 500.ms)
              .slideY(begin: 0.3, end: 0),
        ],
      ),
    );
  }
}
