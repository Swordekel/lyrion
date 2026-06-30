import 'dart:io';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/cover_art.dart';
import 'lyrics_screen.dart';
import 'queue_screen.dart';
import '../services/youtube_service.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  VideoPlayerController? _videoCtrl;
  String? _loadedVideoPath;
  String? _shownError;

  @override
  void dispose() {
    _videoCtrl?.removeListener(_onVideoListener);
    _videoCtrl?.dispose();
    super.dispose();
  }

  Future<void> _initVideo(String? path,
      {bool syncWithAudio = false, Duration audioPosition = Duration.zero}) async {
    if (path == null || path == _loadedVideoPath) return;
    try {
      final old = _videoCtrl;
      if (old != null) {
        old.removeListener(_onVideoListener);
        await old.dispose();
      }
      _videoCtrl = null;

      if (path.startsWith('youtube:')) {
        final videoId = path.split(':')[1];
        final yt = YoutubeService();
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
            await _videoCtrl?.dispose();
            _videoCtrl = newCtrl;
            initialized = true;
            debugPrint('[Video NowPlaying] OK pada ${h}p');
          } catch (e) {
            debugPrint('[Video NowPlaying] Gagal ${h}p: $e');
            yt.invalidateCache(videoId);
          }
        }
        if (!initialized) {
          // Tandai path ini sudah dicoba agar build() tidak memanggil _initVideo
          // berulang tiap frame (penyebab freeze/rebuild-loop). Video gagal →
          // fallback ke cover art.
          _loadedVideoPath = path;
          if (mounted) setState(() {});
          return;
        }
      } else {
        _videoCtrl = VideoPlayerController.file(
          File(path),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
        await _videoCtrl!.initialize();
      }
      _videoCtrl!.setLooping(true);
      _videoCtrl!.setVolume(0);
      _videoCtrl!.addListener(_onVideoListener);

      // Jika mode sinkron, seek video ke posisi lagu (modulo durasi video)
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
      debugPrint("Error initializing video: $e");
      _videoCtrl = null;
      // Tandai sudah dicoba (lihat catatan di atas) — jangan reset ke null,
      // agar tidak terjadi loop _initVideo → gagal → setState → build → ulang.
      _loadedVideoPath = path;
    }
    if (mounted) setState(() {});
  }

  void _onVideoListener() {
    final ctrl = _videoCtrl;
    if (ctrl == null) return;
    final v = ctrl.value;
    // Restart hanya jika video benar-benar berhenti (bukan buffering/loading)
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
    if (song == null) return const SizedBox.shrink();

    // Tampilkan error sekali saja
    if (player.error != null && player.error != _shownError) {
      final errMsg = player.error!;
      _shownError = errMsg;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errMsg), backgroundColor: Colors.redAccent),
        );
        player.clearError();
        _shownError = null;
      });
    }

    // Load video hanya saat videoPath berubah
    final videoPath = song.videoPath;
    if (videoPath != _loadedVideoPath) {
      final syncMode = song.videoSync;
      final currentPos = player.position;
      WidgetsBinding.instance.addPostFrameCallback((_) => _initVideo(
            videoPath,
            syncWithAudio: syncMode,
            audioPosition: currentPos,
          ));
    }

    final isPlaying = player.isPlaying;
    final ctrl = _videoCtrl;
    final hasVideo = ctrl != null &&
        ctrl.value.isInitialized &&
        !ctrl.value.hasError &&
        ctrl.value.size.width > 0 &&
        ctrl.value.size.height > 0;
    final isTablet = Responsive.isTablet(context);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Background penuh (video atau cover art) ──────────────────────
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
                : _CoverBackground(path: song.coverPath),
          ),

          // ── Gradient gelap dari bawah agar teks terbaca ─────────────────
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.35, 0.65, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: 0.45),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.5),
                    Colors.black.withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),
          ),

          // ── Konten ───────────────────────────────────────────────────────
          SafeArea(
            child: isTablet
                ? _buildTabletContent(context, player, song, isPlaying)
                : Column(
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
                        child: Text(
                          song.album,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.more_horiz,
                            color: Colors.white, size: 26),
                        onPressed: () => _showOptions(context, player),
                      ),
                    ],
                  ),
                ),

                const Spacer(),

                // ── Bottom section (info + controls) ────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [

                      // Row: cover art kecil + judul/artis + like
                      Row(
                        children: [
                          // Cover art kotak kecil
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: CoverArt(
                                path: song.coverPath,
                                size: 52,
                                borderRadius: 4),
                          ),
                          const SizedBox(width: 12),
                          // Judul & artis
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  song.title,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  song.artist,
                                  style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.7),
                                      fontSize: 13),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Tombol lirik
                          IconButton(
                            icon: const Icon(Icons.lyrics_outlined,
                                color: Colors.white, size: 22),
                            onPressed: () => Navigator.push(context,
                                MaterialPageRoute(
                                    builder: (_) => const LyricsScreen())),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Progress bar + waktu
                      StreamBuilder<Duration>(
                        stream: player.player.positionStream,
                        builder: (_, snap) {
                          final pos = snap.data ?? Duration.zero;
                          final dur = player.duration;
                          final remaining = dur - pos;
                          return Column(
                            children: [
                              SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 6),
                                  overlayShape: const RoundSliderOverlayShape(
                                      overlayRadius: 14),
                                  activeTrackColor: Colors.white,
                                  inactiveTrackColor:
                                      Colors.white.withValues(alpha: 0.3),
                                  thumbColor: Colors.white,
                                  overlayColor: Colors.white24,
                                ),
                                child: Slider(
                                  value: dur.inMilliseconds > 0
                                      ? (pos.inMilliseconds /
                                              dur.inMilliseconds)
                                          .clamp(0.0, 1.0)
                                      : 0.0,
                                  onChanged: (v) => player.seekTo(Duration(
                                      milliseconds:
                                          (v * dur.inMilliseconds).toInt())),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(_fmt(pos),
                                        style: TextStyle(
                                            color:
                                                Colors.white.withValues(alpha: 0.7),
                                            fontSize: 11)),
                                    Text('-${_fmt(remaining)}',
                                        style: TextStyle(
                                            color:
                                                Colors.white.withValues(alpha: 0.7),
                                            fontSize: 11)),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 8),

                      // Kontrol utama
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _ctrlBtn(
                            player.shuffle
                                ? Icons.shuffle_on_outlined
                                : Icons.shuffle,
                            player.shuffle
                                ? AppColors.primary
                                : Colors.white.withValues(alpha: 0.7),
                            player.toggleShuffle,
                          ),
                          _ctrlBtn(Icons.skip_previous, Colors.white,
                              player.skipPrevious,
                              size: 34),
                          // Tombol play/pause besar
                          GestureDetector(
                            onTap: player.togglePlay,
                            child: Container(
                              width: 60,
                              height: 60,
                              decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white),
                              child: Icon(
                                  isPlaying
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                  color: Colors.black,
                                  size: 32),
                            ),
                          ),
                          _ctrlBtn(Icons.skip_next, Colors.white,
                              player.skipNext,
                              size: 34),
                          _repeatBtn(player),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Baris ikon bawah
                      StreamBuilder(
                        stream: Stream.value(null),
                        builder: (ctx, _) {
                          final library = context.watch<LibraryProvider>();
                          final song = player.currentSong;
                          final isFav = song != null &&
                              library.songs
                                  .any((s) => s.id == song.id && s.isFavorite);
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              // Like button
                              IconButton(
                                icon: Icon(
                                  isFav ? Icons.favorite : Icons.favorite_border,
                                  color: isFav
                                      ? Colors.redAccent
                                      : Colors.white.withValues(alpha: 0.7),
                                  size: 22,
                                ),
                                onPressed: () {
                                  if (song != null) {
                                    final s = library.songs
                                        .firstWhere((s) => s.id == song.id);
                                    library.toggleFavorite(s);
                                  }
                                },
                              ),
                              // Share
                              IconButton(
                                icon: Icon(Icons.share_outlined,
                                    color: Colors.white.withValues(alpha: 0.7),
                                    size: 20),
                                onPressed: () {},
                              ),
                              // Queue
                              IconButton(
                                icon: Icon(Icons.queue_music,
                                    color: Colors.white.withValues(alpha: 0.7),
                                    size: 22),
                                onPressed: () => showModalBottomSheet(
                                  context: context,
                                  backgroundColor: Colors.transparent,
                                  isScrollControlled: true,
                                  builder: (_) => SizedBox(
                                    height:
                                        MediaQuery.of(context).size.height * 0.6,
                                    child: const QueueScreen(),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Tablet: layout 2 kolom — cover di kiri, info+kontrol di kanan ────────
  Widget _buildTabletContent(BuildContext context, PlayerProvider player,
      dynamic song, bool isPlaying) {
    // Cover lebih kecil agar tidak dominan
    final screen = MediaQuery.of(context).size;
    final coverSize = (screen.height * 0.42).clamp(180.0, 280.0);

    return Column(
      children: [
        // Top bar: tombol close + judul album + more
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_down,
                    color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Text(
                  song.album,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.more_horiz, color: Colors.white),
                onPressed: () => _showOptions(context, player),
              ),
            ],
          ),
        ),

        // Konten 2 kolom
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Kolom kiri: cover art (responsive size)
              Expanded(
                flex: 1,
                child: Center(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.6),
                          blurRadius: 50,
                          spreadRadius: 8,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: CoverArt(
                        path: song.coverPath,
                        size: coverSize,
                        borderRadius: 16,
                      ),
                    ),
                  ),
                ),
              ),

              // Kolom kanan: info + kontrol (max width agar tidak terlalu lebar)
              Expanded(
                flex: 1,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 48, 16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Judul
                        Text(
                          song.title,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              height: 1.2),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 10),
                        // Artis
                        Text(
                          song.artist,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 17,
                              fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 28),

                        // Progress bar
                        StreamBuilder<Duration>(
                          stream: player.player.positionStream,
                          builder: (_, snap) {
                            final pos = snap.data ?? Duration.zero;
                            final dur = player.duration;
                            final remaining = dur - pos;
                            return Column(
                              children: [
                                SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 3,
                                    thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 6),
                                    overlayShape:
                                        const RoundSliderOverlayShape(
                                            overlayRadius: 14),
                                    activeTrackColor: Colors.white,
                                    inactiveTrackColor:
                                        Colors.white.withValues(alpha: 0.25),
                                    thumbColor: Colors.white,
                                    overlayColor: Colors.white24,
                                  ),
                                  child: Slider(
                                    value: dur.inMilliseconds > 0
                                        ? (pos.inMilliseconds /
                                                dur.inMilliseconds)
                                            .clamp(0.0, 1.0)
                                        : 0.0,
                                    onChanged: (v) => player.seekTo(Duration(
                                        milliseconds:
                                            (v * dur.inMilliseconds).toInt())),
                                  ),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(_fmt(pos),
                                          style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.65),
                                              fontSize: 12)),
                                      Text('-${_fmt(remaining)}',
                                          style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.65),
                                              fontSize: 12)),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),

                        const SizedBox(height: 20),

                        // Kontrol playback
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _ctrlBtn(
                              player.shuffle
                                  ? Icons.shuffle_on_outlined
                                  : Icons.shuffle,
                              player.shuffle
                                  ? AppColors.primary
                                  : Colors.white.withValues(alpha: 0.75),
                              player.toggleShuffle,
                              size: 24,
                            ),
                            _ctrlBtn(Icons.skip_previous, Colors.white,
                                player.skipPrevious,
                                size: 34),
                            GestureDetector(
                              onTap: player.togglePlay,
                              child: Container(
                                width: 64,
                                height: 64,
                                decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white),
                                child: Icon(
                                    isPlaying
                                        ? Icons.pause
                                        : Icons.play_arrow,
                                    color: Colors.black,
                                    size: 34),
                              ),
                            ),
                            _ctrlBtn(Icons.skip_next, Colors.white,
                                player.skipNext,
                                size: 34),
                            _repeatBtn(player),
                          ],
                        ),

                        const SizedBox(height: 24),

                        // Bottom row: like / lirik / queue
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Like
                            Builder(builder: (ctx) {
                              final library =
                                  ctx.watch<LibraryProvider>();
                              final s = song;
                              final isFav = s != null &&
                                  library.songs.any((x) =>
                                      x.id == s.id && x.isFavorite);
                              return IconButton(
                                icon: Icon(
                                  isFav
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  color: isFav
                                      ? Colors.redAccent
                                      : Colors.white.withValues(alpha: 0.7),
                                  size: 22,
                                ),
                                onPressed: () {
                                  if (s != null) {
                                    final cur = library.songs
                                        .firstWhere((x) => x.id == s.id);
                                    library.toggleFavorite(cur);
                                  }
                                },
                              );
                            }),
                            // Lirik
                            OutlinedButton.icon(
                              onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => const LyricsScreen())),
                              icon: const Icon(Icons.lyrics_outlined,
                                  color: Colors.white, size: 18),
                              label: const Text('Lirik',
                                  style: TextStyle(color: Colors.white)),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                    color:
                                        Colors.white.withValues(alpha: 0.4)),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 8),
                              ),
                            ),
                            // Queue
                            IconButton(
                              icon: Icon(Icons.queue_music,
                                  color: Colors.white.withValues(alpha: 0.7),
                                  size: 22),
                              onPressed: () => showModalBottomSheet(
                                context: context,
                                backgroundColor: Colors.transparent,
                                isScrollControlled: true,
                                builder: (_) => SizedBox(
                                  height: MediaQuery.of(context).size.height *
                                      0.7,
                                  child: const QueueScreen(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showOptions(BuildContext context, PlayerProvider player) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                  color: AppColors.onSurface,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          ListTile(
            leading: Icon(Icons.lyrics_outlined,
                color: AppColors.onBackground),
            title: Text('Lihat Lirik',
                style: TextStyle(color: AppColors.onBackground)),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const LyricsScreen()));
            },
          ),
          ListTile(
            leading: Icon(Icons.repeat, color: AppColors.onBackground),
            title: Text(
                'Ulangi: ${_repeatLabel(player.repeat)}',
                style: TextStyle(color: AppColors.onBackground)),
            onTap: () {
              player.cycleRepeat();
              Navigator.pop(context);
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  String _repeatLabel(RepeatMode mode) {
    if (mode == RepeatMode.off) return 'Mati';
    if (mode == RepeatMode.all) return 'Semua';
    return 'Satu lagu';
  }

  Widget _ctrlBtn(IconData icon, Color color, VoidCallback onTap,
          {double size = 24}) =>
      IconButton(onPressed: onTap, icon: Icon(icon, color: color, size: size));

  Widget _repeatBtn(PlayerProvider player) {
    final icons = [Icons.repeat, Icons.repeat, Icons.repeat_one];
    final colors = [
      Colors.white.withValues(alpha: 0.7),
      AppColors.primary,
      AppColors.primary
    ];
    return _ctrlBtn(
        icons[player.repeat.index], colors[player.repeat.index], player.cycleRepeat);
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

// Widget background: blur cover art jika tidak ada video
class _CoverBackground extends StatelessWidget {
  final String? path;
  const _CoverBackground({this.path});

  @override
  Widget build(BuildContext context) {
    if (path == null) {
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
      File(path!),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, __, ___) => Container(color: AppColors.surface),
    );
  }
}
