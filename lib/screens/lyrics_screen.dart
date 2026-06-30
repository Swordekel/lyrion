import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import 'lrc_editor_screen.dart';
import '../services/youtube_service.dart';
import '../services/file_service.dart';

class LyricsScreen extends StatefulWidget {
  const LyricsScreen({super.key});

  @override
  State<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  final _scrollCtrl = ScrollController();
  VideoPlayerController? _videoCtrl;
  String? _loadedVideoPath;
  int _lastActive = -1;

  // GlobalKey per baris — untuk scroll ke posisi widget yang tepat
  final List<GlobalKey> _lineKeys = [];

  // Deteksi seek via lompatan posisi
  StreamSubscription<Duration>? _posSub;
  Duration _prevPos = Duration.zero;
  bool _downloading = false;

  Future<void> _downloadLyrics(dynamic song) async {
    if (song == null || _downloading) return;
    setState(() => _downloading = true);
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sedang mencari lirik online...'),
        duration: Duration(seconds: 2),
      ),
    );

    try {
      final libraryProvider = context.read<LibraryProvider>();
      final updatedSong = await libraryProvider.downloadAndSaveLyrics(song);
      
      if (!mounted) return;
      
      if (updatedSong != null) {
        await context.read<PlayerProvider>().updateSongInQueue(updatedSong);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Lirik berhasil diunduh dan disimpan!'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Lirik tidak ditemukan di LRCLIB.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengunduh lirik: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  bool _initialScrollDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _subscribePosition();
      _doInitialScroll();
    });
  }

  // Saat layar dibuka pertama kali, paksa scroll ke baris aktif walau
  // GlobalKey-nya belum siap (lirik di luar viewport belum di-render).
  // Caranya: pakai estimasi posisi dulu, lalu retry ensureVisible setelahnya.
  Future<void> _doInitialScroll() async {
    if (_initialScrollDone) return;
    if (!mounted) return;
    final idx = context.read<PlayerProvider>().activeLyricIndex;
    if (idx < 0) return;

    // Step 1: scroll cepat ke estimasi posisi (88px per baris)
    if (_scrollCtrl.hasClients) {
      const itemHeight = 88.0;
      final viewport = _scrollCtrl.position.viewportDimension;
      final target = (idx * itemHeight) - (viewport * 0.3);
      _scrollCtrl.jumpTo(target.clamp(
          0.0, _scrollCtrl.position.maxScrollExtent));
    }

    // Step 2: tunggu sebentar agar widget di sekitar viewport dibangun,
    // lalu ensureVisible ke posisi widget yang tepat.
    for (int attempt = 0; attempt < 4; attempt++) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;
      if (idx < _lineKeys.length) {
        final ctx = _lineKeys[idx].currentContext;
        if (ctx != null) {
          await Scrollable.ensureVisible(
            ctx,
            alignment: 0.3,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
          );
          _lastActive = idx;
          _initialScrollDone = true;
          return;
        }
      }
    }
  }

  void _subscribePosition() {
    if (!mounted) return;
    final player = context.read<PlayerProvider>();
    _posSub = player.player.positionStream.listen(_onPositionTick);
  }

  void _onPositionTick(Duration pos) {
    final jump = (pos - _prevPos).abs();
    // Jika lompat > 1.5 detik → user melakukan seek
    if (jump.inMilliseconds > 1500 && _prevPos != Duration.zero) {
      _lastActive = -1; // reset guard
      // Scroll ke lirik yang sesuai setelah PlayerProvider sempat update activeIdx
      Future.delayed(const Duration(milliseconds: 120), () {
        if (!mounted) return;
        final idx = context.read<PlayerProvider>().activeLyricIndex;
        if (idx >= 0) {
          setState(() {}); // rebuild agar _autoScroll terpanggil via build
        }
      });
    }
    _prevPos = pos;
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _scrollCtrl.dispose();
    _videoCtrl?.removeListener(_onVideoListener);
    _videoCtrl?.dispose();
    super.dispose();
  }

  // Pastikan jumlah key sesuai jumlah baris
  void _syncKeys(int count) {
    if (_lineKeys.length == count) return;
    _lineKeys.clear();
    for (int i = 0; i < count; i++) {
      _lineKeys.add(GlobalKey());
    }
  }

  // Auto-scroll menggunakan posisi widget nyata
  void _autoScroll(int activeIdx) {
    if (activeIdx == _lastActive) return;
    if (activeIdx < 0 || activeIdx >= _lineKeys.length) return;
    _lastActive = activeIdx;

    final key = _lineKeys[activeIdx];
    final ctx = key.currentContext;
    if (ctx == null) return;

    Scrollable.ensureVisible(
      ctx,
      alignment: 0.3, // tampilkan baris aktif di 30% dari atas viewport
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _initVideo(String? path,
      {bool syncWithAudio = false, Duration audioPosition = Duration.zero}) async {
    if (path == null || path == _loadedVideoPath) return;
    try {
      _videoCtrl?.removeListener(_onVideoListener);
      await _videoCtrl?.dispose();
      _videoCtrl = null;

      if (path.startsWith('youtube:')) {
        final videoId = path.split(':')[1];
        final yt = YoutubeService();
        // Coba resolusi rekomendasi → kalau gagal, satu fallback ke lebih rendah.
        final primary = await yt.recommendedMaxHeight();
        final attempts = <int>[primary];
        final lower = yt.nextLowerHeight(primary);
        if (lower != null) attempts.add(lower);

        bool initialized = false;
        for (final h in attempts) {
          if (initialized) break;
          try {
            final streamUrl =
                await yt.getVideoStreamUrl(videoId, maxHeight: h);
            if (!mounted ||
                path != context.read<PlayerProvider>().currentSong?.videoPath) {
              return;
            }
            final newCtrl = VideoPlayerController.networkUrl(
              Uri.parse(streamUrl),
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            );
            await newCtrl.initialize().timeout(const Duration(seconds: 8));
            // Sukses → swap ke controller baru
            await _videoCtrl?.dispose();
            _videoCtrl = newCtrl;
            initialized = true;
            debugPrint('[Video] OK pada ${h}p');
          } catch (e) {
            debugPrint('[Video] Gagal init ${h}p: $e');
            yt.invalidateCache(videoId);
          }
        }
        if (!initialized) {
          debugPrint('[Video] Semua attempt gagal, lewati video bg');
          // Tandai sudah dicoba agar tidak terjadi loop _initVideo tiap frame.
          _loadedVideoPath = path;
          if (mounted) setState(() {});
          return;
        }
        // Pastikan controller siap dipakai (initialize sudah dipanggil di loop)
      } else {
        // Resolve path (handle stale absolute path dari package rename)
        final resolved = await FileService().resolvePath(path);
        if (resolved == null) {
          debugPrint('Video file missing: $path');
          // Tandai sudah dicoba agar tidak terjadi loop _initVideo tiap frame.
          _loadedVideoPath = path;
          if (mounted) setState(() {});
          return;
        }
        _videoCtrl = VideoPlayerController.file(
          File(resolved),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
        await _videoCtrl!.initialize();
      }
      // (controller untuk youtube sudah di-initialize di loop di atas)
      _videoCtrl!.setLooping(true);
      _videoCtrl!.setVolume(0);
      _videoCtrl!.addListener(_onVideoListener);

      if (syncWithAudio && audioPosition > Duration.zero) {
        final videoDur = _videoCtrl!.value.duration;
        if (videoDur > Duration.zero) {
          final syncMs =
              audioPosition.inMilliseconds % videoDur.inMilliseconds;
          await _videoCtrl!.seekTo(Duration(milliseconds: syncMs));
        }
      }

      await _videoCtrl!.play();
      _loadedVideoPath = path;
    } catch (e) {
      debugPrint('Error init video lyrics: $e');
      _videoCtrl = null;
      // Tandai sudah dicoba (jangan reset null) agar tidak terjadi rebuild-loop.
      _loadedVideoPath = path;
    }
    if (mounted) setState(() {});
  }

  void _onVideoListener() {
    final ctrl = _videoCtrl;
    if (ctrl == null) return;
    final v = ctrl.value;
    if (v.isInitialized &&
        !v.isPlaying &&
        !v.isBuffering &&
        v.position >= v.duration &&
        v.duration > Duration.zero) {
      ctrl.seekTo(Duration.zero);
      ctrl.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final song = player.currentSong;
    final lyrics = player.lyrics;
    final activeIdx = player.activeLyricIndex;

    // Sync jumlah key dengan jumlah baris lirik
    _syncKeys(lyrics.length);

    // Load video jika ada — SELALU sync ke posisi audio agar tidak reset
    // ke detik 0 setiap kali user buka layar lirik.
    final videoPath = song?.videoPath;
    if (videoPath != null && videoPath != _loadedVideoPath) {
      final currentPos = player.position;
      WidgetsBinding.instance.addPostFrameCallback((_) => _initVideo(
            videoPath,
            syncWithAudio: true, // selalu sync agar continue dari posisi audio
            audioPosition: currentPos,
          ));
    }

    // Auto-scroll ke baris aktif menggunakan posisi widget nyata
    if (activeIdx >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoScroll(activeIdx));
    }

    final _vc = _videoCtrl;
    final hasVideo = _vc != null &&
        _vc.value.isInitialized &&
        !_vc.value.hasError &&
        _vc.value.size.width > 0 &&
        _vc.value.size.height > 0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Background: video atau cover art blur ─────────────────────────
          Positioned.fill(
            child: hasVideo
                ? FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _videoCtrl!.value.size.width,
                      height: _videoCtrl!.value.size.height,
                      child: VideoPlayer(_videoCtrl!),
                    ),
                  )
                : _buildCoverBg(song?.coverPath),
          ),

          // ── Gradient gelap — lebih gelap dari now playing agar lirik terbaca
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.2, 0.7, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: 0.6),
                    Colors.black.withValues(alpha: 0.5),
                    Colors.black.withValues(alpha: 0.7),
                    Colors.black.withValues(alpha: 0.95),
                  ],
                ),
              ),
            ),
          ),

          // ── Konten utama ──────────────────────────────────────────────────
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down,
                            color: Colors.white, size: 30),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              song?.title ?? '',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                            Text(
                              song?.artist ?? '',
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 12),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                      if (song != null)
                        _downloading
                            ? const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : IconButton(
                                icon: const Icon(Icons.download_rounded, color: Colors.white),
                                onPressed: () => _downloadLyrics(song),
                                tooltip: 'Unduh Lirik Otomatis',
                              ),
                      IconButton(
                        icon: const Icon(Icons.edit_note, color: Colors.white),
                        onPressed: song == null
                            ? null
                            : () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          LrcEditorScreen(song: song)),
                                );
                                if (mounted) {
                                  context
                                      .read<PlayerProvider>()
                                      .reloadLyrics();
                                }
                              },
                      ),
                    ],
                  ),
                ),

                // ── Daftar lirik ─────────────────────────────────────────
                Expanded(
                  child: lyrics.isEmpty
                      ? _emptyState(context, song)
                      : ListView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
                          itemCount: lyrics.length,
                          itemBuilder: (_, i) {
                            final isActive = i == activeIdx;
                            final isPast = i < activeIdx;
                            return Padding(
                              key: _lineKeys[i],
                              padding:
                                  const EdgeInsets.symmetric(vertical: 10),
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 250),
                                style: TextStyle(
                                  fontSize: isActive ? 30 : 24,
                                  fontWeight: isActive
                                      ? FontWeight.bold
                                      : FontWeight.w600,
                                  color: isActive
                                      ? Colors.white
                                      : isPast
                                          ? Colors.white.withValues(alpha: 0.3)
                                          : Colors.white.withValues(alpha: 0.45),
                                  height: 1.5,
                                ),
                                child: Text(
                                  lyrics[i].text,
                                  textAlign: TextAlign.left,
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // ── Mini player di bawah ─────────────────────────────────
                _buildMiniPlayer(player),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoverBg(String? coverPath) {
    if (coverPath == null) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1a1a2e), Color(0xFF16213e), Color(0xFF0f3460)],
          ),
        ),
      );
    }
    return Image.file(
      File(coverPath),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, __, ___) => Container(color: Colors.black),
    );
  }

  Widget _emptyState(BuildContext context, dynamic song) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lyrics_outlined,
                size: 64, color: Colors.white.withValues(alpha: 0.3)),
            const SizedBox(height: 16),
            const Text('Belum ada lirik',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Tambahkan lirik lewat LRC Editor',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5), fontSize: 13)),
            const SizedBox(height: 24),
            if (song != null) ...[
              if (_downloading)
                const CircularProgressIndicator(color: Colors.white)
              else
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => _downloadLyrics(song),
                      icon: const Icon(Icons.download),
                      label: const Text('Unduh Otomatis'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white24,
                        foregroundColor: Colors.white,
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => LrcEditorScreen(song: song)),
                        );
                        if (mounted) context.read<PlayerProvider>().reloadLyrics();
                      },
                      icon: const Icon(Icons.edit),
                      label: const Text('Buka LRC Editor'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.black,
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ),
      );

  Widget _buildMiniPlayer(PlayerProvider player) {
    final song = player.currentSong;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: StreamBuilder<Duration>(
        stream: player.player.positionStream,
        builder: (_, snap) {
          final pos = snap.data ?? Duration.zero;
          final dur = player.duration;
          final remaining = dur - pos;

          return Column(
            children: [
              // Info lagu kecil + cover
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: CoverArt(
                        path: song?.coverPath, size: 40, borderRadius: 4),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song?.title ?? '',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          song?.artist ?? '',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Progress bar
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 14),
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: Colors.white.withValues(alpha: 0.25),
                  thumbColor: Colors.white,
                  overlayColor: Colors.white24,
                ),
                child: Slider(
                  value: dur.inMilliseconds > 0
                      ? (pos.inMilliseconds / dur.inMilliseconds)
                          .clamp(0.0, 1.0)
                      : 0.0,
                  onChanged: (v) => player.seekTo(Duration(
                      milliseconds: (v * dur.inMilliseconds).toInt())),
                ),
              ),

              // Waktu
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_fmt(pos),
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 11)),
                    Text('-${_fmt(remaining)}',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 11)),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // Kontrol
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.skip_previous,
                        color: Colors.white, size: 30),
                    onPressed: player.skipPrevious,
                  ),
                  const SizedBox(width: 16),
                  GestureDetector(
                    onTap: player.togglePlay,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(
                          shape: BoxShape.circle, color: Colors.white),
                      child: Icon(
                          player.isPlaying ? Icons.pause : Icons.play_arrow,
                          color: Colors.black,
                          size: 30),
                    ),
                  ),
                  const SizedBox(width: 16),
                  IconButton(
                    icon: const Icon(Icons.skip_next,
                        color: Colors.white, size: 30),
                    onPressed: player.skipNext,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
