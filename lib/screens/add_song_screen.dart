import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../services/file_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';

class AddSongScreen extends StatefulWidget {
  final Song? editSong;
  const AddSongScreen({super.key, this.editSong});

  @override
  State<AddSongScreen> createState() => _AddSongScreenState();
}

class _AddSongScreenState extends State<AddSongScreen> {
  final _fileService = FileService();
  final _titleCtrl = TextEditingController();
  final _artistCtrl = TextEditingController();
  final _albumCtrl = TextEditingController();

  String? _audioPath;
  String? _coverPath;
  String? _videoPath;
  int _durationMs = 0; // durasi dari metadata
  bool _videoSync = false; // false = loop normal, true = sinkron dengan lagu
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.editSong != null) {
      final s = widget.editSong!;
      _titleCtrl.text = s.title;
      _artistCtrl.text = s.artist;
      _albumCtrl.text = s.album;
      _audioPath = s.filePath;
      _coverPath = s.coverPath;
      _videoPath = s.videoPath;
      _videoSync = s.videoSync;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _artistCtrl.dispose();
    _albumCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAudio() async {
    final hasPermission = await _fileService.requestAudioPermission();
    if (!hasPermission) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Storage permission is required to select audio files.')),
      );
      return;
    }
    final result = await _fileService.pickAndCopyAudio();
    if (result == null) return;
    final files = result['files'] as List;
    if (files.isEmpty) return;

    if (widget.editSong == null && files.length > 1) {
      // Bulk import — ekstrak metadata tiap file
      if (!mounted) return;
      final library = context.read<LibraryProvider>();
      setState(() => _loading = true);
      for (final f in files) {
        final path = f['path'] as String;
        final meta = await _fileService.extractMetadata(path);
        
        final fileName = f['name'] as String;
        String finalTitle = fileName;
        String? finalArtist = (meta.artist?.trim().isNotEmpty ?? false) ? meta.artist!.trim() : null;

        // Coba split jika nama file berpola "Artis - Judul"
        if (fileName.contains(' - ')) {
          final parts = fileName.split(' - ');
          finalArtist ??= parts[0].trim();
          finalTitle = parts.sublist(1).join(' - ').trim();
        }

        await library.addSong(Song(
          title: finalTitle,
          artist: finalArtist ?? 'Unknown Artist',
          album: (meta.album?.trim().isNotEmpty ?? false)
              ? meta.album!.trim()
              : 'Unknown Album',
          filePath: path,
          coverPath: meta.coverPath,
          duration: meta.durationMs,
          addedAt: DateTime.now(),
        ));
      }
      setState(() => _loading = false);
      if (mounted) Navigator.pop(context);
      return;
    }

    // Single file — auto isi field dari metadata atau nama file
    final path = files.first['path'] as String;
    setState(() => _loading = true);
    final meta = await _fileService.extractMetadata(path);
    if (!mounted) return;

    final fileName = files.first['name'] as String;
    String finalTitle = fileName;
    String? finalArtist = (meta.artist?.trim().isNotEmpty ?? false) ? meta.artist!.trim() : null;

    // Coba split jika nama file berpola "Artis - Judul"
    if (fileName.contains(' - ')) {
      final parts = fileName.split(' - ');
      finalArtist ??= parts[0].trim();
      finalTitle = parts.sublist(1).join(' - ').trim();
    }

    setState(() {
      _audioPath = path;
      _durationMs = meta.durationMs;
      _titleCtrl.text = finalTitle;
      _artistCtrl.text = finalArtist ?? '';
      if (_albumCtrl.text.isEmpty && (meta.album?.trim().isNotEmpty ?? false)) {
        _albumCtrl.text = meta.album!.trim();
      }
      if (_coverPath == null && meta.coverPath != null) {
        _coverPath = meta.coverPath;
      }
      _loading = false;
    });
  }

  Future<void> _pickCover() async {
    final hasPermission = await _fileService.requestImagePermission();
    if (!hasPermission) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Storage permission is required to select cover images.')),
      );
      return;
    }
    final path = await _fileService.pickAndCopyImage();
    if (path != null) setState(() => _coverPath = path);
  }

  Future<void> _pickVideo() async {
    final hasPermission = await _fileService.requestVideoPermission();
    if (!hasPermission) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Izin storage diperlukan untuk memilih video.')),
      );
      return;
    }
    final path = await _fileService.pickAndCopyVideo();
    if (!mounted) return;
    if (path == null) return;

    if (path.startsWith('SIZE_EXCEEDED:')) {
      final size = path.split(':').last;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppColors.surfaceVariant,
          title: Text('Video Terlalu Besar',
              style: TextStyle(color: AppColors.onBackground)),
          content: Text(
            'File video $size melebihi batas maksimum ${FileService.maxVideoSizeMb} MB.\n\n'
            'Tips: Kompres video menggunakan aplikasi seperti HandBrake atau Video Compressor '
            'hingga di bawah ${FileService.maxVideoSizeMb} MB agar tidak memberatkan memori.',
            style: TextStyle(color: AppColors.onSurface),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('OK', style: TextStyle(color: AppColors.primary)),
            ),
          ],
        ),
      );
      return;
    }

    setState(() => _videoPath = path);
  }

  Future<void> _save() async {
    if (_audioPath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select an audio file')));
      return;
    }
    if (_titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Title is required')));
      return;
    }

    setState(() => _loading = true);
    final library = context.read<LibraryProvider>();

    final song = Song(
      id: widget.editSong?.id,
      title: _titleCtrl.text.trim(),
      artist: _artistCtrl.text.trim().isEmpty
          ? 'Unknown Artist'
          : _artistCtrl.text.trim(),
      album: _albumCtrl.text.trim().isEmpty
          ? 'Unknown Album'
          : _albumCtrl.text.trim(),
      filePath: _audioPath!,
      coverPath: _coverPath,
      videoPath: _videoPath,
      lrcPath: widget.editSong?.lrcPath,
      duration:
          _durationMs > 0 ? _durationMs : (widget.editSong?.duration ?? 0),
      addedAt: widget.editSong?.addedAt ?? DateTime.now(),
      videoSync: _videoSync,
    );

    if (widget.editSong != null) {
      await library.updateSong(song);
    } else {
      await library.addSong(song);
    }

    setState(() => _loading = false);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.editSong != null ? 'Edit Song' : 'Add Song'),
        actions: [
          if (_loading)
            const Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)))
          else
            TextButton(
                onPressed: _save,
                child: Text('Save',
                    style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold))),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cover art
            Center(
              child: GestureDetector(
                onTap: _pickCover,
                child: Stack(
                  children: [
                    CoverArt(path: _coverPath, size: 150, borderRadius: 12),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.edit,
                            color: Colors.black, size: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            _label('Title *'),
            _field(_titleCtrl, 'Enter song title'),
            const SizedBox(height: 16),

            _label('Artist'),
            _field(_artistCtrl, 'Enter artist name'),
            const SizedBox(height: 16),

            _label('Album'),
            _field(_albumCtrl, 'Enter album name'),
            const SizedBox(height: 24),

            _label('Audio File'),
            _fileTile(
              icon: Icons.audio_file,
              label: _audioPath != null
                  ? '✓ Audio selected'
                  : 'Pick audio file (MP3, FLAC, WAV…)',
              onTap: _pickAudio,
              selected: _audioPath != null,
            ),
            const SizedBox(height: 12),

            _label('Video Background (optional)'),
            _fileTile(
              icon: Icons.video_file,
              label: _videoPath != null
                  ? '✓ Video dipilih'
                  : 'Pilih video background',
              onTap: _pickVideo,
              selected: _videoPath != null,
            ),

            // Opsi mode video — hanya tampil jika video sudah dipilih
            if (_videoPath != null) ...[
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    // Mode Normal/Loop
                    RadioListTile<bool>(
                      value: false,
                      groupValue: _videoSync,
                      onChanged: (v) => setState(() => _videoSync = v!),
                      activeColor: AppColors.primary,
                      title: Text('Normal / Loop',
                          style: TextStyle(
                              color: AppColors.onBackground,
                              fontSize: 13,
                              fontWeight: FontWeight.w500)),
                      subtitle: Text(
                          'Video diputar dari awal dan diulang terus',
                          style: TextStyle(
                              color: AppColors.onSurface, fontSize: 11)),
                    ),
                    Divider(height: 1, color: AppColors.divider),
                    // Mode Sinkron
                    RadioListTile<bool>(
                      value: true,
                      groupValue: _videoSync,
                      onChanged: (v) => setState(() => _videoSync = v!),
                      activeColor: AppColors.primary,
                      title: Text('Sinkron dengan Lagu',
                          style: TextStyle(
                              color: AppColors.onBackground,
                              fontSize: 13,
                              fontWeight: FontWeight.w500)),
                      subtitle: Text(
                          'Posisi video mengikuti posisi lagu saat ini',
                          style: TextStyle(
                              color: AppColors.onSurface, fontSize: 11)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: TextStyle(
                color: AppColors.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w600)),
      );

  Widget _field(TextEditingController ctrl, String hint) => TextField(
        controller: ctrl,
        style: TextStyle(color: AppColors.onBackground),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.onSurface),
          filled: true,
          fillColor: AppColors.surfaceVariant,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide.none),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );

  Widget _fileTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool selected,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AppColors.primary : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(icon,
                  color: selected ? AppColors.primary : AppColors.onSurface,
                  size: 20),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(label,
                      style: TextStyle(
                          color: selected
                              ? AppColors.primary
                              : AppColors.onSurface,
                          fontSize: 13))),
              Icon(Icons.chevron_right, color: AppColors.onSurface, size: 18),
            ],
          ),
        ),
      );
}
