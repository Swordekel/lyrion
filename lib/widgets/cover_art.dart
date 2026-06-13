import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class CoverArt extends StatelessWidget {
  final String? path;
  final double size;
  final double borderRadius;
  final int? smartId; // Parameter opsional untuk smart playlist

  const CoverArt({
    super.key,
    this.path,
    this.size = 56,
    this.borderRadius = 8,
    this.smartId,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: path != null
            ? (path!.startsWith('http')
                ? Image.network(
                    path!,
                    fit: BoxFit.cover,
                    errorBuilder: (ctx, err, stack) => _placeholder(),
                  )
                : File(path!).existsSync()
                    ? Image.file(File(path!), fit: BoxFit.cover)
                    : smartId != null && smartId! < 0
                        ? _smartCover(smartId!)
                        : _placeholder())
            : smartId != null && smartId! < 0
                ? _smartCover(smartId!)
                : _placeholder(),
      ),
    );
  }

  Widget _smartCover(int id) {
    final String assetPath;
    if (id == -1) {
      assetPath = 'assets/images/sampul/totoro.jpeg';
    } else if (id == -2) {
      assetPath = 'assets/images/sampul/totoroo.jpeg';
    } else {
      assetPath = 'assets/images/sampul/totorooo.jpeg';
    }
    return Image.asset(
      assetPath,
      fit: BoxFit.cover,
      errorBuilder: (ctx, err, stack) => _fallbackSmartCover(id),
    );
  }

  Widget _fallbackSmartCover(int id) {
    final Gradient grad;
    final IconData icon;
    if (id == -1) {
      grad = const LinearGradient(
        colors: [Color(0xFF6A11CB), Color(0xFF2575FC)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
      icon = Icons.new_releases;
    } else if (id == -2) {
      grad = const LinearGradient(
        colors: [Color(0xFFFF416C), Color(0xFFFF4B2B)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
      icon = Icons.local_fire_department;
    } else {
      grad = const LinearGradient(
        colors: [Color(0xFF11998E), Color(0xFF38EF7D)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
      icon = Icons.history;
    }
    return Container(
      decoration: BoxDecoration(gradient: grad),
      child: Icon(icon, color: Colors.white, size: size * 0.45),
    );
  }

  Widget _placeholder() => Container(
        color: AppColors.surfaceVariant,
        child: Icon(Icons.music_note, color: AppColors.onSurface, size: size * 0.45),
      );
}
