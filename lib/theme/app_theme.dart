import 'package:flutter/material.dart';

/// Palette warna untuk satu tema lengkap.
class LyrionPalette {
  final String id;
  final String name;
  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color primary;
  final Color primaryDark;
  final Color onBackground;
  final Color onSurface;
  final Color divider;
  final Color playerBar;
  final Color error;

  const LyrionPalette({
    required this.id,
    required this.name,
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.primary,
    required this.primaryDark,
    required this.onBackground,
    required this.onSurface,
    required this.divider,
    required this.playerBar,
    required this.error,
  });

  LyrionPalette copyWith({
    Color? primary,
    Color? primaryDark,
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? onBackground,
    Color? onSurface,
    Color? divider,
    Color? playerBar,
  }) =>
      LyrionPalette(
        id: id,
        name: name,
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceVariant: surfaceVariant ?? this.surfaceVariant,
        primary: primary ?? this.primary,
        primaryDark: primaryDark ?? this.primaryDark,
        onBackground: onBackground ?? this.onBackground,
        onSurface: onSurface ?? this.onSurface,
        divider: divider ?? this.divider,
        playerBar: playerBar ?? this.playerBar,
        error: error,
      );
}

/// Daftar preset tema bawaan.
class ThemePresets {
  static const lyrionBlue = LyrionPalette(
    id: 'lyrion_blue',
    name: 'Lyrion Blue',
    background: Color(0xFF121212),
    surface: Color(0xFF1E1E1E),
    surfaceVariant: Color(0xFF2A2A2A),
    primary: Color(0xFF5BAED6),
    primaryDark: Color(0xFF3A8AB8),
    onBackground: Color(0xFFFFFFFF),
    onSurface: Color(0xFFB3B3B3),
    divider: Color(0xFF282828),
    playerBar: Color(0xFF181818),
    error: Color(0xFFCF6679),
  );

  static const spotifyGreen = LyrionPalette(
    id: 'spotify_green',
    name: 'Spotify Green',
    background: Color(0xFF121212),
    surface: Color(0xFF1E1E1E),
    surfaceVariant: Color(0xFF2A2A2A),
    primary: Color(0xFF1DB954),
    primaryDark: Color(0xFF158A3E),
    onBackground: Color(0xFFFFFFFF),
    onSurface: Color(0xFFB3B3B3),
    divider: Color(0xFF282828),
    playerBar: Color(0xFF181818),
    error: Color(0xFFCF6679),
  );

  static const sunsetOrange = LyrionPalette(
    id: 'sunset_orange',
    name: 'Sunset Orange',
    background: Color(0xFF1A1311),
    surface: Color(0xFF26201D),
    surfaceVariant: Color(0xFF332B26),
    primary: Color(0xFFFF7043),
    primaryDark: Color(0xFFD05028),
    onBackground: Color(0xFFFFFFFF),
    onSurface: Color(0xFFC4ADA1),
    divider: Color(0xFF2E2723),
    playerBar: Color(0xFF1F1816),
    error: Color(0xFFCF6679),
  );

  static const purpleDream = LyrionPalette(
    id: 'purple_dream',
    name: 'Purple Dream',
    background: Color(0xFF150F1F),
    surface: Color(0xFF1E1A29),
    surfaceVariant: Color(0xFF2A2538),
    primary: Color(0xFFB388FF),
    primaryDark: Color(0xFF7C4DFF),
    onBackground: Color(0xFFFFFFFF),
    onSurface: Color(0xFFB8B0CC),
    divider: Color(0xFF2A2538),
    playerBar: Color(0xFF1A1525),
    error: Color(0xFFCF6679),
  );

  static const oledBlack = LyrionPalette(
    id: 'oled_black',
    name: 'OLED Black',
    background: Color(0xFF000000),
    surface: Color(0xFF0D0D0D),
    surfaceVariant: Color(0xFF1A1A1A),
    primary: Color(0xFF5BAED6),
    primaryDark: Color(0xFF3A8AB8),
    onBackground: Color(0xFFFFFFFF),
    onSurface: Color(0xFFAAAAAA),
    divider: Color(0xFF1A1A1A),
    playerBar: Color(0xFF000000),
    error: Color(0xFFCF6679),
  );

  static const lightMode = LyrionPalette(
    id: 'light_mode',
    name: 'Light Mode',
    background: Color(0xFFFAFAFA),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFF0F0F0),
    primary: Color(0xFF5BAED6),
    primaryDark: Color(0xFF3A8AB8),
    onBackground: Color(0xFF111111),
    onSurface: Color(0xFF555555),
    divider: Color(0xFFE0E0E0),
    playerBar: Color(0xFFFFFFFF),
    error: Color(0xFFB00020),
  );

  static const List<LyrionPalette> all = [
    lyrionBlue,
    spotifyGreen,
    sunsetOrange,
    purpleDream,
    oledBlack,
    lightMode,
  ];

  static LyrionPalette byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => lyrionBlue);
}

/// AppColors — proxy ke palette aktif. Field non-const agar bisa berubah.
/// Untuk perubahan theme, panggil [AppColors.apply].
class AppColors {
  static Color background = ThemePresets.lyrionBlue.background;
  static Color surface = ThemePresets.lyrionBlue.surface;
  static Color surfaceVariant = ThemePresets.lyrionBlue.surfaceVariant;
  static Color primary = ThemePresets.lyrionBlue.primary;
  static Color primaryDark = ThemePresets.lyrionBlue.primaryDark;
  static Color onBackground = ThemePresets.lyrionBlue.onBackground;
  static Color onSurface = ThemePresets.lyrionBlue.onSurface;
  static Color divider = ThemePresets.lyrionBlue.divider;
  static Color playerBar = ThemePresets.lyrionBlue.playerBar;
  static Color error = ThemePresets.lyrionBlue.error;

  static void apply(LyrionPalette p) {
    background = p.background;
    surface = p.surface;
    surfaceVariant = p.surfaceVariant;
    primary = p.primary;
    primaryDark = p.primaryDark;
    onBackground = p.onBackground;
    onSurface = p.onSurface;
    divider = p.divider;
    playerBar = p.playerBar;
    error = p.error;
  }
}

class AppTheme {
  static ThemeData fromPalette(LyrionPalette p) => ThemeData(
        brightness: p.id == 'light_mode' ? Brightness.light : Brightness.dark,
        scaffoldBackgroundColor: p.background,
        colorScheme: ColorScheme(
          brightness: p.id == 'light_mode' ? Brightness.light : Brightness.dark,
          primary: p.primary,
          onPrimary: Colors.white,
          secondary: p.primaryDark,
          onSecondary: Colors.white,
          surface: p.surface,
          onSurface: p.onBackground,
          error: p.error,
          onError: Colors.white,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: p.background,
          foregroundColor: p.onBackground,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: p.onBackground,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
          backgroundColor: p.playerBar,
          selectedItemColor: p.onBackground,
          unselectedItemColor: p.onSurface,
          type: BottomNavigationBarType.fixed,
          elevation: 0,
        ),
        textTheme: TextTheme(
          headlineLarge: TextStyle(
              color: p.onBackground,
              fontWeight: FontWeight.bold,
              fontSize: 28),
          headlineMedium: TextStyle(
              color: p.onBackground,
              fontWeight: FontWeight.bold,
              fontSize: 22),
          titleLarge: TextStyle(
              color: p.onBackground,
              fontWeight: FontWeight.w600,
              fontSize: 16),
          titleMedium: TextStyle(color: p.onBackground, fontSize: 14),
          bodyLarge: TextStyle(color: p.onBackground, fontSize: 14),
          bodyMedium: TextStyle(color: p.onSurface, fontSize: 13),
          labelSmall: TextStyle(color: p.onSurface, fontSize: 11),
        ),
        iconTheme: IconThemeData(color: p.onSurface),
        sliderTheme: SliderThemeData(
          activeTrackColor: p.onBackground,
          inactiveTrackColor: p.onSurface.withValues(alpha: 0.3),
          thumbColor: p.onBackground,
          overlayColor: p.onBackground.withValues(alpha: 0.1),
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
          trackHeight: 3,
        ),
        useMaterial3: true,
      );

  // Backward compatibility
  static ThemeData get dark => fromPalette(ThemePresets.lyrionBlue);
}
