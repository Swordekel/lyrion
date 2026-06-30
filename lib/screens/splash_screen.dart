import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../app.dart';
import '../theme/app_theme.dart';
import 'onboarding_screen.dart';

import '../services/update_service.dart';
import '../widgets/update_dialog.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  UpdateInfo? _pendingUpdate;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    final startTime = DateTime.now();

    try {
      // Guard berlapis: apa pun yang terjadi pada update-check (jaringan lambat,
      // Play Services bermasalah), splash tetap lanjut setelah maksimal 6 detik.
      _pendingUpdate = await UpdateService()
          .checkForUpdate()
          .timeout(const Duration(seconds: 6), onTimeout: () => null);
    } catch (e) {
      debugPrint('App update check failed: $e');
    }

    final elapsed = DateTime.now().difference(startTime);
    final remaining = const Duration(milliseconds: 2500) - elapsed;
    if (remaining.inMilliseconds > 0) {
      await Future.delayed(remaining);
    }

    if (!mounted) return;
    final update = _pendingUpdate;
    if (update != null) {
      await UpdateDialog.show(context, update);
      if (mounted && !update.forceUpdate) _goToApp();
    } else {
      _goToApp();
    }
  }

  Future<void> _goToApp() async {
    if (!mounted) return;
    // Cek dulu: user baru → ke onboarding; user lama → langsung ke app
    final done = await OnboardingScreen.isDone();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, __, ___) =>
            done ? const VibeApp() : const OnboardingScreen(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _goToApp, // tap untuk lewati
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background image full-screen
            Image.asset(
              'assets/images/splash ui/splash.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.center,
              errorBuilder: (_, __, ___) =>
                  Container(color: Colors.black),
            ),

            // Gradient gelap halus di atas agar logo terbaca
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.6),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.3),
                  ],
                  stops: const [0.0, 0.4, 1.0],
                ),
              ),
            ),

            // Konten: logo + nama app
            SafeArea(
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  // Nama app + tagline
                  Column(
                    children: [
                      // Nama app
                      const Text(
                        'Lyrion',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 44,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 3,
                        ),
                      )
                          .animate()
                          .scale(
                              duration: 700.ms,
                              curve: Curves.easeOutCubic,
                              begin: const Offset(0.8, 0.8))
                          .fadeIn(duration: 600.ms),

                      const SizedBox(height: 8),

                      // Tagline
                      Text(
                        'Music with synced lyrics',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 13,
                          letterSpacing: 1,
                        ),
                      )
                          .animate()
                          .fadeIn(delay: 800.ms, duration: 600.ms),
                    ],
                  ),
                  const Spacer(flex: 3),

                  // Loading indicator bawah
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor:
                          AlwaysStoppedAnimation(AppColors.primary),
                    ),
                  )
                      .animate()
                      .fadeIn(delay: 1200.ms, duration: 500.ms),

                  const SizedBox(height: 48),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
