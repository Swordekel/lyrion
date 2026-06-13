import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  static const _kPresetKey = 'theme_preset_id';
  static const _kCustomAccentKey = 'theme_custom_accent';
  static const _kCustomBackgroundKey = 'theme_custom_background';
  static const _kHomeVideoKey = 'home_video_path';
  static const _kHomeVideoEnabledKey = 'home_video_enabled';
  static const _kHomePhotoKey = 'home_photo_path';
  static const _kHomePhotoEnabledKey = 'home_photo_enabled';
  static const _kHomeOverlayTextKey = 'home_overlay_text_color';
  static const _kFirstRunKey = 'first_run_done';

  // Preset video bawaan (asset path)
  static const String defaultPresetVideoAsset =
      'assets/video/video_background_home/preset1.mp4';

  LyrionPalette _palette = ThemePresets.lyrionBlue;
  Color? _customAccent; // Override warna primary (warna utama/aksen)
  Color? _customBackground; // Override warna latar (background + surface)
  bool _initialized = false;
  String? _homeVideoPath;
  bool _homeVideoEnabled = false;
  String? _homeBgPhotoPath;
  bool _homeBgPhotoEnabled = false;
  Color? _homeOverlayTextColor; // null = default putih saat ada bg

  LyrionPalette get palette => _palette;
  Color? get customAccent => _customAccent;
  Color? get customBackground => _customBackground;
  bool get initialized => _initialized;
  String? get homeVideoPath => _homeVideoPath;
  bool get homeVideoEnabled => _homeVideoEnabled;

  /// Aktif jika switch ON (custom file ada ATAU pakai preset asset)
  bool get homeVideoActive => _homeVideoEnabled;

  /// True jika sedang pakai preset bawaan (bukan video custom user)
  bool get usingPresetVideo => _homeVideoEnabled && _homeVideoPath == null;

  String? get homeBgPhotoPath => _homeBgPhotoPath;
  bool get homeBgPhotoEnabled => _homeBgPhotoEnabled;
  bool get homeBgPhotoActive =>
      _homeBgPhotoEnabled && _homeBgPhotoPath != null && !homeVideoActive;
  Color? get homeOverlayTextColor => _homeOverlayTextColor;

  /// Warna teks efektif untuk Home saat ada background aktif.
  /// Default putih kalau user belum pilih.
  Color get effectiveHomeOverlayText =>
      _homeOverlayTextColor ?? Colors.white;

  /// Palette efektif: preset dengan custom override jika diset
  LyrionPalette get effectivePalette {
    if (_customAccent == null && _customBackground == null) return _palette;

    Color? surface;
    Color? surfaceVariant;
    Color? onBackground;
    Color? onSurface;
    Color? divider;
    Color? playerBar;

    if (_customBackground != null) {
      final bg = _customBackground!;
      surface = _lighten(bg, 0.05);
      surfaceVariant = _lighten(bg, 0.10);
      divider = _lighten(bg, 0.12);
      playerBar = _lighten(bg, 0.03);
      // Auto-detect dark vs light berdasarkan brightness
      final isLight = bg.computeLuminance() > 0.5;
      onBackground = isLight ? const Color(0xFF111111) : const Color(0xFFFFFFFF);
      onSurface = isLight ? const Color(0xFF555555) : const Color(0xFFB3B3B3);
    }

    return _palette.copyWith(
      primary: _customAccent,
      background: _customBackground,
      surface: surface,
      surfaceVariant: surfaceVariant,
      onBackground: onBackground,
      onSurface: onSurface,
      divider: divider,
      playerBar: playerBar,
    );
  }

  // Helper: terangkan/gelapkan warna sesuai brightness
  Color _lighten(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    final isLight = c.computeLuminance() > 0.5;
    // Light bg → gelapkan; Dark bg → terangkan
    final newLight = isLight
        ? (hsl.lightness - amount).clamp(0.0, 1.0)
        : (hsl.lightness + amount).clamp(0.0, 1.0);
    return hsl.withLightness(newLight).toColor();
  }

  /// ThemeData untuk MaterialApp
  ThemeData get themeData => AppTheme.fromPalette(effectivePalette);

  /// Panggil sekali saat app start (di main.dart sebelum runApp)
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final presetId = prefs.getString(_kPresetKey);
    if (presetId != null) {
      _palette = ThemePresets.byId(presetId);
    }
    final customHex = prefs.getInt(_kCustomAccentKey);
    if (customHex != null) {
      _customAccent = Color(customHex);
    }
    final customBgHex = prefs.getInt(_kCustomBackgroundKey);
    if (customBgHex != null) {
      _customBackground = Color(customBgHex);
    }
    _homeVideoPath = prefs.getString(_kHomeVideoKey);
    _homeVideoEnabled = prefs.getBool(_kHomeVideoEnabledKey) ?? false;
    _homeBgPhotoPath = prefs.getString(_kHomePhotoKey);
    _homeBgPhotoEnabled = prefs.getBool(_kHomePhotoEnabledKey) ?? false;
    final overlayHex = prefs.getInt(_kHomeOverlayTextKey);
    if (overlayHex != null) _homeOverlayTextColor = Color(overlayHex);

    // First run: aktifkan default preset video
    final firstRunDone = prefs.getBool(_kFirstRunKey) ?? false;
    if (!firstRunDone) {
      _homeVideoEnabled = true;
      // _homeVideoPath sengaja null → effectiveHomeVideoPath() return asset
      await prefs.setBool(_kHomeVideoEnabledKey, true);
      await prefs.setBool(_kFirstRunKey, true);
    }
    _applyToAppColors();
    _initialized = true;
    notifyListeners();
  }

  Future<void> setHomeVideoPath(String? path) async {
    _homeVideoPath = path;
    final prefs = await SharedPreferences.getInstance();
    if (path == null) {
      await prefs.remove(_kHomeVideoKey);
      // Switch tetap ON → akan fallback ke preset bawaan
    } else {
      await prefs.setString(_kHomeVideoKey, path);
    }
    notifyListeners();
  }

  Future<void> setHomeVideoEnabled(bool value) async {
    _homeVideoEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHomeVideoEnabledKey, value);
    // Mutually exclusive: aktifkan video → matikan foto
    if (value) {
      _homeBgPhotoEnabled = false;
      await prefs.setBool(_kHomePhotoEnabledKey, false);
    }
    notifyListeners();
  }

  // ── Background Foto Home ───────────────────────────────────────────────────
  Future<void> setHomeBgPhotoPath(String? path) async {
    _homeBgPhotoPath = path;
    final prefs = await SharedPreferences.getInstance();
    if (path == null) {
      await prefs.remove(_kHomePhotoKey);
      _homeBgPhotoEnabled = false;
      await prefs.setBool(_kHomePhotoEnabledKey, false);
    } else {
      await prefs.setString(_kHomePhotoKey, path);
    }
    notifyListeners();
  }

  Future<void> setHomeOverlayTextColor(Color? color) async {
    _homeOverlayTextColor = color;
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove(_kHomeOverlayTextKey);
    } else {
      // ignore: deprecated_member_use
      await prefs.setInt(_kHomeOverlayTextKey, color.value);
    }
    notifyListeners();
  }

  Future<void> setHomeBgPhotoEnabled(bool value) async {
    _homeBgPhotoEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHomePhotoEnabledKey, value);
    // Mutually exclusive: aktifkan foto → matikan video
    if (value) {
      _homeVideoEnabled = false;
      await prefs.setBool(_kHomeVideoEnabledKey, false);
    }
    notifyListeners();
  }

  Future<void> setPreset(LyrionPalette p) async {
    _palette = p;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPresetKey, p.id);
    _applyToAppColors();
    notifyListeners();
  }

  Future<void> setCustomAccent(Color? color) async {
    _customAccent = color;
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove(_kCustomAccentKey);
    } else {
      // ignore: deprecated_member_use
      await prefs.setInt(_kCustomAccentKey, color.value);
    }
    _applyToAppColors();
    notifyListeners();
  }

  Future<void> setCustomBackground(Color? color) async {
    _customBackground = color;
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove(_kCustomBackgroundKey);
    } else {
      // ignore: deprecated_member_use
      await prefs.setInt(_kCustomBackgroundKey, color.value);
    }
    _applyToAppColors();
    notifyListeners();
  }

  void _applyToAppColors() {
    AppColors.apply(effectivePalette);
  }
}
