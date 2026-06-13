import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../services/file_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';

class AddPlaylistScreen extends StatefulWidget {
  const AddPlaylistScreen({super.key});

  @override
  State<AddPlaylistScreen> createState() => _AddPlaylistScreenState();
}

class _AddPlaylistScreenState extends State<AddPlaylistScreen> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _fileService = FileService();
  String? _coverPath;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Name is required')));
      return;
    }
    setState(() => _saving = true);
    await context.read<LibraryProvider>().createPlaylist(
      _nameCtrl.text.trim(),
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      coverPath: _coverPath,
    );
    setState(() => _saving = false);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('New Playlist'),
          actions: [
            _saving
                ? const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                : TextButton(onPressed: _save, child: Text('Create', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold))),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              GestureDetector(
                onTap: () async {
                  final hasPermission = await _fileService.requestImagePermission();
                  if (!hasPermission) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Storage permission is required to select cover images.')),
                    );
                    return;
                  }
                  final path = await _fileService.pickAndCopyImage();
                  if (path != null) setState(() => _coverPath = path);
                },
                child: Stack(
                  children: [
                    CoverArt(path: _coverPath, size: 140, borderRadius: 10),
                    Positioned(
                      bottom: 0, right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                        child: const Icon(Icons.edit, color: Colors.black, size: 14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _field(_nameCtrl, 'Playlist name *'),
              const SizedBox(height: 12),
              _field(_descCtrl, 'Description (optional)'),
            ],
          ),
        ),
      );

  Widget _field(TextEditingController ctrl, String hint) => TextField(
        controller: ctrl,
        style: TextStyle(color: AppColors.onBackground),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.onSurface),
          filled: true,
          fillColor: AppColors.surfaceVariant,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );
}
