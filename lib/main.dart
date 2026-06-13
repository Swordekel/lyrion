import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:provider/provider.dart';
import 'providers/library_provider.dart';
import 'providers/player_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Hindari red-screen Flutter ErrorWidget saat ada bug widget kecil.
  // Tampilkan placeholder transparan saja & log ke console.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    debugPrint('[ErrorWidget] ${details.exceptionAsString()}');
    return const SizedBox.shrink();
  };

  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }

  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.lyrionmusic.lyrion_music.channel.audio',
    androidNotificationChannelName: 'Lyrion Audio',
    androidNotificationOngoing: true,
    androidStopForegroundOnPause: true,
    notificationColor: const Color(0xFF1DB954),
  );

  // Load theme dulu sebelum runApp agar warna sudah benar dari awal
  final themeProvider = ThemeProvider();
  await themeProvider.load();

  // Status bar transparent — diatur ulang oleh AnnotatedRegion di MaterialApp
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
  ));

  // Orientasi: phone dikunci portrait, tablet bebas (landscape/portrait)
  // Deteksi via shortest side dari physical screen size
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  final isTablet = size.shortestSide >= 600;
  if (isTablet) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  } else {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }

  runApp(LyrionMusic(themeProvider: themeProvider));
}

class LyrionMusic extends StatelessWidget {
  final ThemeProvider themeProvider;
  const LyrionMusic({super.key, required this.themeProvider});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeProvider),
        ChangeNotifierProvider(create: (_) => LibraryProvider()..loadAll()),
        ChangeNotifierProvider(create: (_) => PlayerProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (_, tp, __) {
          final palette = tp.effectivePalette;
          final isLightBg = palette.background.computeLuminance() > 0.5;
          // Status bar icons: gelap di latar terang, terang di latar gelap
          final iconBrightness =
              isLightBg ? Brightness.dark : Brightness.light;
          final navStyleBrightness =
              isLightBg ? Brightness.light : Brightness.dark;

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: iconBrightness,
              statusBarBrightness: navStyleBrightness,
              systemNavigationBarColor: palette.playerBar,
              systemNavigationBarIconBrightness: iconBrightness,
            ),
            child: MaterialApp(
              // Rebuild MaterialApp saat theme berubah
              key: ValueKey(
                  '${tp.palette.id}_${tp.customAccent?.toARGB32() ?? 0}_${tp.customBackground?.toARGB32() ?? 0}'),
              title: 'Lyrion',
              debugShowCheckedModeBanner: false,
              theme: tp.themeData,
              home: const SplashScreen(),
            ),
          );
        },
      ),
    );
  }
}
