import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../services/file_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';

class AddAlbumScreen extends StatefulWidget {
  const AddAlbumScreen({super.key});

  @override
  State<AddAlbumScreen> createState() => _AddAlbumScreenState();
}

class _AddAlbumScreenState extends State<AddAlbumScreen> {
  final _titleCtrl = TextEditingController();
  final _artistCtrl = TextEditingController();
  final _yearCtrl = TextEditingController();
  final _fileService = FileService();
  String? _coverPath;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _artistCtrl.dispose();
    _yearCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Title is required')));
      return;
    }
    setState(() => _saving = true);
    await context.read<LibraryProvider>().createAlbum(
      _titleCtrl.text.trim(),
      _artistCtrl.text.trim().isEmpty ? 'Unknown Artist' : _artistCtrl.text.trim(),
      coverPath: _coverPath,
      year: int.tryParse(_yearCtrl.text),
    );
    setState(() => _saving = false);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('New Album'),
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
              _field(_titleCtrl, 'Album title *'),
              const SizedBox(height: 12),
              _field(_artistCtrl, 'Artist name'),
              const SizedBox(height: 12),
              _field(_yearCtrl, 'Year (optional)', keyboard: TextInputType.number),
            ],
          ),
        ),
      );

  Widget _field(TextEditingController ctrl, String hint, {TextInputType? keyboard}) => Padding(
        padding: const EdgeInsets.only(bottom: 0),
        child: TextField(
          controller: ctrl,
          keyboardType: keyboard,
          style: TextStyle(color: AppColors.onBackground),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: AppColors.onSurface),
            filled: true,
            fillColor: AppColors.surfaceVariant,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
      );
}
