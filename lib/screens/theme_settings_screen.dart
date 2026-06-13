import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import '../services/file_service.dart';
import '../theme/app_theme.dart';

class ThemeSettingsScreen extends StatelessWidget {
  const ThemeSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tp = context.watch<ThemeProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Tema')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          // ── Preview Card ─────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _ThemePreviewCard(palette: tp.effectivePalette),
          ),

          // ── Preset Themes ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
            child: Text('Preset Tema',
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold)),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 96,
            ),
            itemCount: ThemePresets.all.length,
            itemBuilder: (ctx, i) {
              final p = ThemePresets.all[i];
              final selected = tp.palette.id == p.id;
              return _PresetTile(
                palette: p,
                selected: selected,
                onTap: () => tp.setPreset(p),
              );
            },
          ),

          // ── Custom Accent ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
            child: Text('Warna Aksen Custom',
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold)),
          ),
          // Warna Utama (Primary)
          ListTile(
            leading: Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: tp.effectivePalette.primary,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.onSurface, width: 1),
              ),
            ),
            title: Text('Warna Utama',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text(
                tp.customAccent != null
                    ? 'Custom (#${tp.customAccent!.toARGB32().toRadixString(16).substring(2).toUpperCase()})'
                    : 'Bawaan tema',
                style:
                    TextStyle(color: AppColors.onSurface, fontSize: 12)),
            trailing: const Icon(Icons.colorize),
            onTap: () => _pickPrimaryColor(context, tp),
          ),
          // Warna Sekunder (Background)
          ListTile(
            leading: Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: tp.effectivePalette.background,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.onSurface, width: 1),
              ),
            ),
            title: Text('Warna Latar (Sekunder)',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text(
                tp.customBackground != null
                    ? 'Custom (#${tp.customBackground!.toARGB32().toRadixString(16).substring(2).toUpperCase()})'
                    : 'Bawaan tema (warna background aplikasi)',
                style:
                    TextStyle(color: AppColors.onSurface, fontSize: 12)),
            trailing: const Icon(Icons.colorize),
            onTap: () => _pickSecondaryColor(context, tp),
          ),
          if (tp.customAccent != null || tp.customBackground != null)
            ListTile(
              leading: Icon(Icons.restore, color: AppColors.error),
              title: Text('Reset ke warna tema',
                  style: TextStyle(color: AppColors.error)),
              subtitle: Text('Hapus semua warna custom',
                  style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
              onTap: () {
                tp.setCustomAccent(null);
                tp.setCustomBackground(null);
              },
            ),

          // ── Background Home ─────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 28, 16, 4),
            child: Text('Background Halaman Home',
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Hanya satu yang bisa aktif: video atau foto',
              style: TextStyle(color: AppColors.onSurface, fontSize: 11),
            ),
          ),
          const SizedBox(height: 8),

          // Foto background
          ListTile(
            leading: Icon(Icons.image_outlined,
                color: AppColors.onBackground),
            title: Text('Foto Background',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text(
                tp.homeBgPhotoPath != null
                    ? 'Foto terpilih ✓'
                    : 'Pilih foto dulu untuk mengaktifkan',
                style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
            trailing: Switch(
              value: tp.homeBgPhotoEnabled,
              activeThumbColor: AppColors.primary,
              onChanged: tp.homeBgPhotoPath == null
                  ? null
                  : (v) => tp.setHomeBgPhotoEnabled(v),
            ),
          ),
          ListTile(
            leading: Icon(Icons.photo_library_outlined,
                color: AppColors.onBackground),
            title: Text(
                tp.homeBgPhotoPath != null
                    ? 'Ganti foto background'
                    : 'Pilih foto background',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text('Foto statis sebagai background Home',
                style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () => _pickHomePhoto(context, tp),
          ),
          if (tp.homeBgPhotoPath != null)
            ListTile(
              leading: Icon(Icons.delete_outline, color: AppColors.error),
              title: Text('Hapus foto background',
                  style: TextStyle(color: AppColors.error, fontSize: 13)),
              onTap: () => tp.setHomeBgPhotoPath(null),
            ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Divider(color: AppColors.divider, height: 1),
          ),

          // Video background
          ListTile(
            leading: Icon(Icons.videocam_outlined,
                color: AppColors.onBackground),
            title: Text('Video Background',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text(
                tp.homeVideoPath != null
                    ? 'Video custom terpilih ✓'
                    : tp.usingPresetVideo
                        ? 'Pakai preset bawaan ✓'
                        : 'Aktifkan untuk pakai preset bawaan',
                style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
            trailing: Switch(
              value: tp.homeVideoEnabled,
              activeThumbColor: AppColors.primary,
              onChanged: (v) => tp.setHomeVideoEnabled(v),
            ),
          ),
          ListTile(
            leading: Icon(Icons.movie_creation_outlined,
                color: AppColors.onBackground),
            title: Text(
                tp.homeVideoPath != null
                    ? 'Ganti video background'
                    : 'Pilih video sendiri',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text(
                'Override preset bawaan dengan video custom',
                style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
            onTap: () => _pickHomeVideo(context, tp),
          ),
          if (tp.homeVideoPath != null)
            ListTile(
              leading: Icon(Icons.restore, color: AppColors.error),
              title: Text('Kembali ke preset bawaan',
                  style: TextStyle(color: AppColors.error, fontSize: 13)),
              subtitle: Text('Hapus video custom & pakai preset asli',
                  style: TextStyle(color: AppColors.onSurface, fontSize: 11)),
              onTap: () => tp.setHomeVideoPath(null),
            ),

          // ── Warna Teks Home (saat background aktif) ─────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Divider(color: AppColors.divider, height: 1),
          ),
          ListTile(
            leading: Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: tp.effectiveHomeOverlayText,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.onSurface, width: 1),
              ),
            ),
            title: Text('Warna Teks Home',
                style: TextStyle(color: AppColors.onBackground)),
            subtitle: Text(
                tp.homeOverlayTextColor != null
                    ? 'Custom (#${tp.homeOverlayTextColor!.toARGB32().toRadixString(16).substring(2).toUpperCase()})'
                    : 'Putih (saat ada background aktif)',
                style: TextStyle(color: AppColors.onSurface, fontSize: 12)),
            trailing: const Icon(Icons.colorize),
            onTap: () => _pickOverlayColor(context, tp),
          ),
          if (tp.homeOverlayTextColor != null)
            ListTile(
              leading: Icon(Icons.restore, color: AppColors.error),
              title: Text('Reset ke putih',
                  style: TextStyle(color: AppColors.error, fontSize: 13)),
              onTap: () => tp.setHomeOverlayTextColor(null),
            ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _pickOverlayColor(BuildContext context, ThemeProvider tp) async {
    final picked = await _showColorPickerDialog(
      context,
      title: 'Pilih Warna Teks Home',
      initial: tp.effectiveHomeOverlayText,
    );
    if (picked != null) await tp.setHomeOverlayTextColor(picked);
  }

  Future<void> _pickHomePhoto(BuildContext context, ThemeProvider tp) async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = FileService();
    final hasPerm = await svc.requestImagePermission();
    if (!hasPerm) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Izin foto diperlukan')));
      return;
    }
    final path = await svc.pickAndCopyImage();
    if (path == null) return;
    await tp.setHomeBgPhotoPath(path);
    await tp.setHomeBgPhotoEnabled(true);
    messenger.showSnackBar(SnackBar(
        content: const Text('Foto background aktif!'),
        backgroundColor: AppColors.primary));
  }

  Future<void> _pickHomeVideo(BuildContext context, ThemeProvider tp) async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = FileService();
    final hasPerm = await svc.requestVideoPermission();
    if (!hasPerm) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Izin video diperlukan')));
      return;
    }
    final result = await svc.pickAndCopyVideo();
    if (result == null) return;
    if (result.startsWith('SIZE_EXCEEDED:')) {
      messenger.showSnackBar(SnackBar(
          content: Text(
              'Video terlalu besar (max ${FileService.maxVideoSizeMb} MB)')));
      return;
    }
    await tp.setHomeVideoPath(result);
    await tp.setHomeVideoEnabled(true);
    messenger.showSnackBar(SnackBar(
        content: const Text('Video background aktif!'),
        backgroundColor: AppColors.primary));
  }

  Future<void> _pickPrimaryColor(BuildContext context, ThemeProvider tp) async {
    final picked = await _showColorPickerDialog(
      context,
      title: 'Pilih Warna Utama',
      initial: tp.effectivePalette.primary,
    );
    if (picked != null) await tp.setCustomAccent(picked);
  }

  Future<void> _pickSecondaryColor(BuildContext context, ThemeProvider tp) async {
    final picked = await _showColorPickerDialog(
      context,
      title: 'Pilih Warna Latar',
      initial: tp.effectivePalette.background,
    );
    if (picked != null) await tp.setCustomBackground(picked);
  }

  Future<Color?> _showColorPickerDialog(
    BuildContext context, {
    required String title,
    required Color initial,
  }) async {
    Color pickedColor = initial;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Text(title,
            style: TextStyle(color: AppColors.onBackground, fontSize: 16)),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: pickedColor,
            onColorChanged: (c) => pickedColor = c,
            enableAlpha: false,
            displayThumbColor: true,
            labelTypes: const [],
            pickerAreaHeightPercent: 0.7,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Batal',
                style: TextStyle(color: AppColors.onSurface)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Terapkan',
                style: TextStyle(
                    color: AppColors.primary, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    return ok == true ? pickedColor : null;
  }
}

// ── Card preview tema saat ini ────────────────────────────────────────────────
class _ThemePreviewCard extends StatelessWidget {
  final LyrionPalette palette;
  const _ThemePreviewCard({required this.palette});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(
                  color: palette.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.music_note, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Preview Lagu',
                        style: TextStyle(
                            color: palette.onBackground,
                            fontWeight: FontWeight.bold,
                            fontSize: 14)),
                    Text('Pratinjau warna',
                        style: TextStyle(
                            color: palette.onSurface, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.favorite, color: palette.primary, size: 20),
            ],
          ),
          const SizedBox(height: 12),
          // Mini progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: 0.4,
              backgroundColor: palette.surfaceVariant,
              valueColor: AlwaysStoppedAnimation(palette.primary),
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.skip_previous, color: palette.onBackground, size: 24),
              const SizedBox(width: 8),
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: palette.primary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 8),
              Icon(Icons.skip_next, color: palette.onBackground, size: 24),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Tile untuk satu preset ──────────────────────────────────────────────────
class _PresetTile extends StatelessWidget {
  final LyrionPalette palette;
  final bool selected;
  final VoidCallback onTap;
  const _PresetTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            // Sample warna
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: palette.primary,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    palette.name,
                    style: TextStyle(
                        color: palette.onBackground,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (selected)
                    Text('Aktif',
                        style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            if (selected) const Icon(Icons.check_circle, color: Colors.green, size: 18),
          ],
        ),
      ),
    );
  }
}
