import 'package:flutter/material.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';

/// Dialog informasi update + tombol Download & Install.
/// Saat user tap Update, APK didownload + dibuka di system installer.
class UpdateDialog extends StatefulWidget {
  final UpdateInfo info;
  const UpdateDialog({super.key, required this.info});

  /// Tampilkan dialog. Jika [info.forceUpdate] true, user tidak bisa close.
  static Future<void> show(BuildContext context, UpdateInfo info) {
    return showDialog(
      context: context,
      barrierDismissible: !info.forceUpdate,
      builder: (_) => UpdateDialog(info: info),
    );
  }

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  double _progress = 0;
  bool _downloading = false;
  bool _failed = false;

  Future<void> _startUpdate() async {
    if (widget.info.downloadUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Link download tidak tersedia.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    setState(() {
      _downloading = true;
      _failed = false;
      _progress = 0;
    });
    final ok = await UpdateService().downloadAndInstall(
      widget.info.downloadUrl,
      expectedSha256: widget.info.sha256,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _downloading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return PopScope(
      canPop: !info.forceUpdate && !_downloading,
      child: AlertDialog(
        backgroundColor: AppColors.surfaceVariant,
        title: Row(
          children: [
            Icon(Icons.system_update_alt, color: AppColors.primary, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                info.forceUpdate ? 'Update Wajib' : 'Update Tersedia',
                style: TextStyle(
                    color: AppColors.onBackground, fontSize: 17),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Versi ${info.latestVersion} sudah tersedia.',
                style: TextStyle(
                    color: AppColors.onBackground,
                    fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (info.releaseNotes.isNotEmpty) ...[
                Text('Apa yang baru:',
                    style: TextStyle(
                        color: AppColors.onSurface, fontSize: 12)),
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 180),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      info.releaseNotes,
                      style: TextStyle(
                          color: AppColors.onBackground, fontSize: 13),
                    ),
                  ),
                ),
              ],
              if (_downloading) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  backgroundColor: AppColors.divider,
                  valueColor: AlwaysStoppedAnimation(AppColors.primary),
                ),
                const SizedBox(height: 6),
                Text(
                  _progress >= 1.0
                      ? 'Membuka installer…'
                      : 'Mengunduh ${(_progress * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                      color: AppColors.onSurface, fontSize: 12),
                ),
              ],
              if (_failed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Gagal mengunduh. Periksa koneksi & coba lagi.',
                    style: TextStyle(
                        color: AppColors.error, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (!info.forceUpdate && !_downloading)
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Nanti Saja',
                  style: TextStyle(color: AppColors.onSurface)),
            ),
          ElevatedButton.icon(
            onPressed: _downloading ? null : _startUpdate,
            icon: const Icon(Icons.download, size: 18),
            label: Text(_failed ? 'Coba Lagi' : 'Update Sekarang'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
