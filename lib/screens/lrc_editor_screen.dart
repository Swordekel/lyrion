import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/lyrics_line.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../services/file_service.dart';
import '../theme/app_theme.dart';

class LrcEditorScreen extends StatefulWidget {
  final Song song;
  const LrcEditorScreen({super.key, required this.song});

  @override
  State<LrcEditorScreen> createState() => _LrcEditorScreenState();
}

class _LrcEditorScreenState extends State<LrcEditorScreen> {
  final _rawCtrl = TextEditingController();
  final _fileService = FileService();
  final _scrollCtrl = ScrollController();
  final _focusNode = FocusNode();

  List<String> _lines = [];
  List<Duration?> _timestamps = [];
  int _currentLine = 0;
  bool _editMode = false;
  bool _saving = false;
  bool _songLoading = false;

  final List<({List<Duration?> timestamps, int line})> _undoStack = [];

  @override
  void initState() {
    super.initState();
    _loadExisting();
    _ensureSongLoaded();
  }

  @override
  void dispose() {
    _rawCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  // Selalu load lagu dari awal (posisi 0) saat buka LRC editor
  Future<void> _ensureSongLoaded() async {
    final player = context.read<PlayerProvider>();
    setState(() => _songLoading = true);
    await player.loadSongFromStart(widget.song);
    if (mounted) setState(() => _songLoading = false);
  }

  // Tombol play — pastikan lagu sudah siap baru toggle
  Future<void> _togglePlay() async {
    final player = context.read<PlayerProvider>();
    if (player.currentSong?.id != widget.song.id) {
      setState(() => _songLoading = true);
      await player.loadSongFromStart(widget.song);
      if (mounted) setState(() => _songLoading = false);
    }
    await player.togglePlay();
  }

  Future<void> _loadExisting() async {
    final song = widget.song;
    if (song.lrcPath == null) return;
    final content = await _fileService.readLrc(song.lrcPath!);
    if (content == null) return;
    final parsed = LyricsLine.parseLrc(content);
    if (parsed.isEmpty) return;
    setState(() {
      _lines = parsed.map((l) => l.text).toList();
      _timestamps = parsed.map((l) => l.timestamp as Duration?).toList();
      _rawCtrl.text = _lines.join('\n');
      _editMode = true;
    });
  }

  void _parsePaste() {
    final raw = _rawCtrl.text.trim();
    if (raw.isEmpty) return;

    final lines = <String>[];
    final timestamps = <Duration?>[];
    final regex = RegExp(r'^\s*\[(\d{1,2}):(\d{2})(?:\.(\d{2,3}))?\](.*)');

    for (final rawLine in raw.split('\n')) {
      final lineTrimmed = rawLine.trim();
      if (lineTrimmed.isEmpty) continue;

      final match = regex.firstMatch(lineTrimmed);
      if (match != null) {
        final min = int.parse(match.group(1)!);
        final sec = int.parse(match.group(2)!);
        int milliseconds = 0;
        if (match.group(3) != null) {
          final msStr = match.group(3)!.padRight(3, '0');
          milliseconds = int.parse(msStr.substring(0, 3));
        }
        final text = match.group(4)!.trim();

        lines.add(text);
        timestamps.add(Duration(minutes: min, seconds: sec, milliseconds: milliseconds));
      } else {
        lines.add(lineTrimmed);
        timestamps.add(null);
      }
    }

    if (lines.isEmpty) return;

    setState(() {
      _lines = lines;
      _timestamps = timestamps;
      final firstEmpty = timestamps.indexWhere((t) => t == null);
      _currentLine = firstEmpty != -1 ? firstEmpty : 0;
      _undoStack.clear();
      _editMode = true;
    });
  }

  void _stampTimestamp() {
    final player = context.read<PlayerProvider>();
    final pos = player.player.position;
    _undoStack.add((
      timestamps: List<Duration?>.from(_timestamps),
      line: _currentLine,
    ));
    setState(() {
      _timestamps[_currentLine] = pos;
      if (_currentLine < _lines.length - 1) _currentLine++;
    });
    _scrollToLine(_currentLine);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final prev = _undoStack.removeLast();
    setState(() {
      _timestamps = prev.timestamps;
      _currentLine = prev.line;
    });
    _scrollToLine(_currentLine);
  }

  void _scrollToLine(int idx) {
    if (!_scrollCtrl.hasClients) return;
    const itemHeight = 56.0;
    final target = idx * itemHeight - 200;
    _scrollCtrl.animateTo(
      target.clamp(0.0, _scrollCtrl.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _save() async {
    final stamped = <LyricsLine>[];
    for (int i = 0; i < _lines.length; i++) {
      if (_timestamps[i] != null) {
        stamped.add(LyricsLine(timestamp: _timestamps[i]!, text: _lines[i]));
      }
    }
    if (stamped.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Belum ada timestamp yang diatur')));
      return;
    }
    setState(() => _saving = true);
    final lrcContent = LyricsLine.toLrc(stamped);
    final songId = widget.song.id;
    if (songId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lagu harus disimpan terlebih dahulu')));
      setState(() => _saving = false);
      return;
    }
    final lrcPath = await _fileService.saveLrc(songId.toString(), lrcContent);
    final updated = widget.song.copyWith(lrcPath: lrcPath);
    if (mounted) {
      await context.read<LibraryProvider>().updateSong(updated);
      // Sinkronkan juga lagu yang ada di queue player agar lirik langsung muncul
      await context.read<PlayerProvider>().updateSongInQueue(updated);
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Lirik berhasil disimpan!'),
          backgroundColor: AppColors.primary));
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('LRC Editor — ${widget.song.title}',
            style: const TextStyle(fontSize: 15), overflow: TextOverflow.ellipsis),
        actions: [
          if (_editMode)
            IconButton(
              icon: Icon(Icons.undo,
                  color: _undoStack.isNotEmpty
                      ? AppColors.onBackground
                      : AppColors.onSurface),
              tooltip: 'Undo',
              onPressed: _undoStack.isNotEmpty ? _undo : null,
            ),
          if (_saving)
            const Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)))
          else if (_editMode)
            TextButton(
              onPressed: _save,
              child: Text('Save',
                  style: TextStyle(
                      color: AppColors.primary, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: KeyboardListener(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: (event) {
          if (event is KeyDownEvent && _editMode) {
            if (event.logicalKey == LogicalKeyboardKey.space) {
              _stampTimestamp();
            } else if (event.logicalKey == LogicalKeyboardKey.keyZ &&
                HardwareKeyboard.instance.isControlPressed) {
              _undo();
            }
          }
        },
        child: Column(
          children: [
            if (!_editMode) _pasteView() else _stampView(player),
          ],
        ),
      ),
      floatingActionButton: _editMode
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_undoStack.isNotEmpty) ...[
                  FloatingActionButton(
                    heroTag: 'undo',
                    onPressed: _undo,
                    backgroundColor: AppColors.surfaceVariant,
                    foregroundColor: AppColors.onBackground,
                    mini: true,
                    tooltip: 'Undo',
                    child: const Icon(Icons.undo),
                  ),
                  const SizedBox(width: 12),
                ],
                FloatingActionButton.extended(
                  heroTag: 'stamp',
                  onPressed: _stampTimestamp,
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  icon: const Icon(Icons.timer),
                  label: const Text('Set Timestamp',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            )
          : null,
    );
  }

  Widget _pasteView() => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Paste lirik di bawah, lalu tap "Mulai Stamping" untuk mengatur timestamp.',
                style: TextStyle(color: AppColors.onSurface, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: TextField(
                  controller: _rawCtrl,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(
                      color: AppColors.onBackground, fontSize: 14, height: 1.6),
                  decoration: InputDecoration(
                    hintText: 'Baris 1\nBaris 2\nBaris 3\n...',
                    hintStyle: TextStyle(color: AppColors.onSurface),
                    filled: true,
                    fillColor: AppColors.surfaceVariant,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _parsePaste,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Mulai Stamping',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ],
          ),
        ),
      );

  Widget _stampView(PlayerProvider player) => Expanded(
        child: Column(
          children: [
            // Mini player
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: StreamBuilder<Duration>(
                stream: player.player.positionStream,
                builder: (_, snap) {
                  final pos = snap.data ?? Duration.zero;
                  final dur = player.duration;
                  return Column(
                    children: [
                      Row(
                        children: [
                          Text(_fmt(pos),
                              style: TextStyle(
                                  color: AppColors.onSurface, fontSize: 12)),
                          Expanded(
                            child: Slider(
                              value: dur.inMilliseconds > 0
                                  ? (pos.inMilliseconds / dur.inMilliseconds)
                                      .clamp(0.0, 1.0)
                                  : 0.0,
                              activeColor: AppColors.primary,
                              inactiveColor:
                                  AppColors.onSurface.withValues(alpha: 0.3),
                              onChanged: (v) => player.seekTo(Duration(
                                  milliseconds:
                                      (v * dur.inMilliseconds).toInt())),
                            ),
                          ),
                          Text(_fmt(dur),
                              style: TextStyle(
                                  color: AppColors.onSurface, fontSize: 12)),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            icon: Icon(Icons.replay_5,
                                color: AppColors.onBackground),
                            onPressed: () => player
                                .seekTo(pos - const Duration(seconds: 5)),
                          ),
                          // Tombol play dengan loading indicator
                          _songLoading
                              ? SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                          color: AppColors.primary,
                                          strokeWidth: 2),
                                    ),
                                  ),
                                )
                              : IconButton(
                                  icon: Icon(
                                      player.isPlaying
                                          ? Icons.pause_circle
                                          : Icons.play_circle,
                                      color: AppColors.primary,
                                      size: 48),
                                  onPressed: _togglePlay,
                                ),
                          IconButton(
                            icon: Icon(Icons.forward_5,
                                color: AppColors.onBackground),
                            onPressed: () => player
                                .seekTo(pos + const Duration(seconds: 5)),
                          ),
                          const SizedBox(width: 16),
                          Text(
                            'Baris ${_currentLine + 1}/${_lines.length}',
                            style: TextStyle(
                                color: AppColors.onSurface, fontSize: 12),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),

            // Info bar
            Container(
              color: AppColors.surfaceVariant,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 14, color: AppColors.onSurface),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tap FAB atau Space untuk stamp  •  Ctrl+Z atau ↩ untuk undo',
                      style:
                          TextStyle(color: AppColors.onSurface, fontSize: 11),
                    ),
                  ),
                  if (_undoStack.isNotEmpty)
                    Text('${_undoStack.length} undo',
                        style: TextStyle(
                            color: AppColors.primary, fontSize: 11)),
                ],
              ),
            ),

            // Daftar baris lirik
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                itemCount: _lines.length,
                itemBuilder: (_, i) {
                  final isCurrent = i == _currentLine;
                  final stamped = _timestamps[i] != null;
                  return GestureDetector(
                    onTap: () => setState(() => _currentLine = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 56,
                      color: isCurrent
                          ? AppColors.primary.withValues(alpha: 0.15)
                          : Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 64,
                            child: Text(
                              stamped ? _fmt(_timestamps[i]!) : '--:--.--',
                              style: TextStyle(
                                color: stamped
                                    ? AppColors.primary
                                    : AppColors.onSurface,
                                fontSize: 12,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _lines[i],
                              style: TextStyle(
                                color: isCurrent
                                    ? AppColors.onBackground
                                    : AppColors.onSurface,
                                fontWeight: isCurrent
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                fontSize: isCurrent ? 15 : 13,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (stamped)
                            Icon(Icons.check_circle,
                                color: AppColors.primary, size: 16),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final ms =
        (d.inMilliseconds.remainder(1000) ~/ 10).toString().padLeft(2, '0');
    return '$m:$s.$ms';
  }
}
