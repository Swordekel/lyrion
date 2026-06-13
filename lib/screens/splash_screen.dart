import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../app.dart';
import '../theme/app_theme.dart';
import 'onboarding_screen.dart';

import '../services/cloud_service.dart';
import '../services/update_service.dart';
import '../widgets/update_dialog.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Map<String, dynamic>? _updateData;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    final startTime = DateTime.now();

    try {
      final update = await CloudService().checkAppUpdate();
      if (update != null) {
        final latestVersion = update['latestVersion'] as String? ?? '1.0.0';
        final latestBuild = (update['buildNumber'] as num?)?.toInt() ?? 0;
        final pkg = await PackageInfo.fromPlatform();
        final currentBuild = int.tryParse(pkg.buildNumber) ?? 0;
        final isNewer = latestBuild > 0
            ? latestBuild > currentBuild
            : _isVersionNewer(pkg.version, latestVersion);
        if (isNewer) _updateData = update;
      }
    } catch (e) {
      debugPrint('App update check failed: $e');
    }

    final elapsed = DateTime.now().difference(startTime);
    final remaining = const Duration(milliseconds: 2500) - elapsed;

    if (remaining.inMilliseconds > 0) {
      await Future.delayed(remaining);
    }

    if (mounted) {
      if (_updateData != null) {
        _showUpdateDialog();
      } else {
        _goToApp();
      }
    }
  }

  bool _isVersionNewer(String current, String latest) {
    try {
      final currentParts = current.split('.').map(int.parse).toList();
      final latestParts = latest.split('.').map(int.parse).toList();
      for (var i = 0; i < latestParts.length; i++) {
        if (i >= currentParts.length) return true;
        if (latestParts[i] > currentParts[i]) return true;
        if (latestParts[i] < currentParts[i]) return false;
      }
    } catch (e) {
      debugPrint('Error parsing versions: $e');
    }
    return false;
  }

  void _showUpdateDialog() async {
    final info = UpdateInfo(
      latestVersion: _updateData?['latestVersion'] as String? ?? '1.0.0',
      latestBuildNumber:
          (_updateData?['buildNumber'] as num?)?.toInt() ?? 0,
      releaseNotes: _updateData?['releaseNotes'] as String? ??
          'Peningkatan performa dan perbaikan bug.',
      downloadUrl: _updateData?['downloadUrl'] as String? ?? '',
      forceUpdate: _updateData?['forceUpdate'] as bool? ?? false,
    );
    await UpdateDialog.show(context, info);
    if (mounted && !info.forceUpdate) _goToApp();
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
