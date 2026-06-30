import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/db_helper.dart';
import '../models/song.dart';
import '../models/lyrics_line.dart';
import '../services/file_service.dart';
import '../services/youtube_service.dart';

// Notifier sederhana: bertambah setiap kali user melakukan seek
// LyricsScreen mendengarkan ini untuk force re-scroll
final seekTicker = ValueNotifier<int>(0);

enum RepeatMode { off, all, one }

class PlayerProvider extends ChangeNotifier {
  // Equalizer (Android) via AudioPipeline
  final AndroidEqualizer _equalizer = AndroidEqualizer();
  late final AudioPlayer _player = AudioPlayer(
    audioPipeline: AudioPipeline(androidAudioEffects: [_equalizer]),
  );
  final _fileService = FileService();
  final _db = DbHelper();

  List<Song> _queue = [];
  int _currentIndex = 0;
  List<LyricsLine> _lyrics = [];
  bool _lyricsSynced = false; // true bila lirik punya timestamp (bisa auto-scroll)
  int _activeLyricIndex = -1;
  bool _shuffle = false;
  RepeatMode _repeat = RepeatMode.off;
  String? _error;
  bool _loadingSource = false;
  bool get isLoadingSource => _loadingSource;

  // Sleep timer
  Timer? _sleepTimer;
  DateTime? _sleepEndTime;

  // Playback speed
  double _speed = 1.0;

  // Crossfade
  static const _kCrossfadeKey = 'crossfade_seconds';
  int _crossfadeSeconds = 0; // 0 = mati
  bool _crossfading = false;

  String? get error => _error;

  void clearError() {
    _error = null;
    notifyListeners();
  }

  Song? get currentSong => _queue.isEmpty ? null : _queue[_currentIndex];
  List<Song> get queue => _queue;
  int get currentIndex => _currentIndex;
  List<LyricsLine> get lyrics => _lyrics;
  int get activeLyricIndex => _activeLyricIndex;
  bool get shuffle => _shuffle;
  RepeatMode get repeat => _repeat;
  AudioPlayer get player => _player;
  AndroidEqualizer get equalizer => _equalizer;
  bool get isPlaying => _player.playing;
  Duration get position => _player.position;
  Duration get duration => _player.duration ?? Duration.zero;
  double get speed => _speed;
  int get crossfadeSeconds => _crossfadeSeconds;

  // Sleep timer getters
  bool get sleepTimerActive => _sleepTimer != null;
  Duration? get sleepTimeRemaining =>
      _sleepEndTime?.difference(DateTime.now());

  PlayerProvider() {
    _player.positionStream.listen(_onPosition);
    _player.playerStateStream.listen(_onState);
    _loadCrossfadePref();
  }

  // ── Crossfade ──────────────────────────────────────────────────────────────
  Future<void> _loadCrossfadePref() async {
    final prefs = await SharedPreferences.getInstance();
    _crossfadeSeconds = prefs.getInt(_kCrossfadeKey) ?? 0;
    notifyListeners();
  }

  Future<void> setCrossfadeSeconds(int seconds) async {
    _crossfadeSeconds = seconds.clamp(0, 12);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCrossfadeKey, _crossfadeSeconds);
    notifyListeners();
  }

  // Lakukan fade out + skip next. Karena single-player, kita tidak bisa overlap
  // dua audio, jadi fade out, skip, lalu fade in.
  Future<void> _crossfadeToNext() async {
    if (_crossfading) return;
    _crossfading = true;
    try {
      final fadeMs = _crossfadeSeconds * 1000;
      const steps = 12;
      final stepMs = (fadeMs / steps).round();
      // Fade out
      for (int i = steps; i >= 0; i--) {
        await _player.setVolume(i / steps);
        await Future.delayed(Duration(milliseconds: stepMs));
      }
      await skipNext();
      // Fade in
      for (int i = 0; i <= steps; i++) {
        await _player.setVolume(i / steps);
        await Future.delayed(Duration(milliseconds: stepMs));
      }
      await _player.setVolume(1.0);
    } catch (e) {
      await _player.setVolume(1.0);
    }
    _crossfading = false;
  }

  // ── Sleep Timer ────────────────────────────────────────────────────────────
  void startSleepTimer(Duration duration) {
    cancelSleepTimer();
    _sleepEndTime = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () {
      _player.pause();
      _sleepTimer = null;
      _sleepEndTime = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndTime = null;
    notifyListeners();
  }

  // ── Playback Speed ───────────────────────────────────────────────────────────
  Future<void> setSpeed(double value) async {
    _speed = value;
    await _player.setSpeed(value);
    notifyListeners();
  }

  void _onPosition(Duration pos) {
    // Crossfade: kalau aktif & sisa waktu < crossfade duration → trigger
    if (_crossfadeSeconds > 0 &&
        !_crossfading &&
        _queue.isNotEmpty &&
        _player.playing) {
      final dur = _player.duration;
      if (dur != null && dur > Duration.zero) {
        final remaining = dur - pos;
        if (remaining.inMilliseconds > 0 &&
            remaining.inMilliseconds < _crossfadeSeconds * 1000) {
          // Pastikan ada lagu berikutnya
          final hasNext = _repeat == RepeatMode.all ||
              _currentIndex < _queue.length - 1;
          if (hasNext) {
            _crossfadeToNext();
          }
        }
      }
    }

    // Lirik polos (tanpa timestamp) tidak di-highlight/auto-scroll.
    if (_lyrics.isEmpty || !_lyricsSynced) return;
    int idx = -1;
    for (int i = 0; i < _lyrics.length; i++) {
      if (pos >= _lyrics[i].timestamp) idx = i;
    }
    if (idx != _activeLyricIndex) {
      _activeLyricIndex = idx;
      notifyListeners();
    }
  }

  void _onState(PlayerState state) {
    if (state.processingState == ProcessingState.completed) {
      _handleSongEnd();
    }
    notifyListeners();
  }

  void _handleSongEnd() {
    switch (_repeat) {
      case RepeatMode.one:
        _player.seek(Duration.zero);
        _player.play();
        break;
      case RepeatMode.all:
        skipNext();
        break;
      case RepeatMode.off:
        if (_currentIndex < _queue.length - 1) skipNext();
        break;
    }
  }

  Future<void> loadSongOnly(Song song) async {
    _queue = [song];
    _currentIndex = 0;
    await _loadCurrent();
  }

  // Load lagu dan reset ke posisi awal (untuk LRC editor)
  Future<void> loadSongFromStart(Song song) async {
    _queue = [song];
    _currentIndex = 0;
    await _loadCurrent(); // setFilePath sudah reset posisi ke 0
  }

  Future<void> playQueue(List<Song> songs, {int startIndex = 0}) async {
    _queue = List.from(songs);
    _currentIndex = startIndex;
    await _loadCurrent(track: true);
    if (_error == null) {
      try {
        await _player.play();
      } catch (e) {
        _error = "Failed to play: ${e.toString()}";
        notifyListeners();
      }
    }
  }

  Future<void> _loadCurrent({bool track = false}) async {
    final song = currentSong;
    if (song == null) return;
    _error = null;
    _loadingSource = true;
    notifyListeners();
    try {
      // Resolve cover path (handle stale absolute path dari package rename)
      Uri? artUri;
      final resolvedCover = await _fileService.resolvePath(song.coverPath);
      if (resolvedCover != null) {
        artUri = resolvedCover.startsWith('http')
            ? Uri.parse(resolvedCover)
            : Uri.file(resolvedCover);
      }

      final AudioSource source;
      if (song.filePath.startsWith('youtube:')) {
        final videoId = song.filePath.split(':')[1];
        final yt = YoutubeService();

        MediaItem buildTag() => MediaItem(
              id: song.id?.toString() ?? song.filePath,
              title: song.title,
              artist: song.artist,
              album: song.album,
              artUri: artUri,
            );

        // Kumpulkan kandidat URL — cache dulu (instant), lalu fresh dari
        // multiple client kalau cache gagal.
        final candidates = <String>[];
        try {
          candidates.add(await yt.getAudioStreamUrl(videoId));
        } catch (_) {}

        bool loaded = false;
        Object? lastErr;
        for (final url in candidates) {
          try {
            await _player.setAudioSource(
                AudioSource.uri(Uri.parse(url), tag: buildTag()));
            loaded = true;
            debugPrint('[Audio] Load OK pakai URL cache');
            break;
          } catch (e) {
            lastErr = e;
            debugPrint('[Audio] URL cache gagal: $e');
          }
        }

        // Cache URL gagal → invalidate dan coba ALL clients fresh
        if (!loaded) {
          yt.invalidateCache(videoId);
          final freshUrls = await yt.getAudioStreamUrlsAllClients(videoId);
          for (final url in freshUrls) {
            try {
              await _player.setAudioSource(
                  AudioSource.uri(Uri.parse(url), tag: buildTag()));
              loaded = true;
              debugPrint('[Audio] Load OK pakai URL fresh multi-client');
              break;
            } catch (e) {
              lastErr = e;
              debugPrint('[Audio] Fresh URL gagal: $e');
            }
          }
        }

        if (!loaded) {
          _error = 'Lagu ini tidak bisa diputar saat ini. Coba lagi nanti.\n'
              'Detail: $lastErr';
          _loadingSource = false;
          notifyListeners();
          return;
        }

        await _player.setSpeed(_speed);
        await _loadLyrics(song);
        if (track && song.id != null) {
          await _db.recordPlay(song.id!);
        }
        _activeLyricIndex = -1;
        _loadingSource = false;
        notifyListeners();
        _prefetchNext();
        return;
      } else {
        final resolvedAudio = await _fileService.resolvePath(song.filePath);
        if (resolvedAudio == null) {
          _error = "File audio tidak ditemukan: ${song.title}";
          debugPrint('Audio file missing: ${song.filePath}');
          _loadingSource = false; // jangan biarkan mini-player nyangkut di spinner
          notifyListeners();
          return;
        }
        source = AudioSource.uri(
          Uri.file(resolvedAudio),
          tag: MediaItem(
            id: song.id?.toString() ?? song.filePath,
            title: song.title,
            artist: song.artist,
            album: song.album,
            artUri: artUri,
          ),
        );
      }

      await _player.setAudioSource(source);
      await _player.setSpeed(_speed); // pertahankan speed antar lagu
      await _loadLyrics(song);
      // Catat lagu diputar (recently played + statistik)
      if (track && song.id != null) {
        await _db.recordPlay(song.id!);
      }
    } catch (e) {
      _error = "Failed to load audio: ${e.toString()}";
      debugPrint("Error loading audio: $e");
    }
    _activeLyricIndex = -1;
    _loadingSource = false;
    notifyListeners();

    // Prefetch URL stream lagu berikutnya di background — agar skip terasa instant.
    _prefetchNext();
  }

  /// Prefetch URL stream lagu berikutnya kalau YouTube streaming.
  /// Berjalan fire-and-forget di background.
  void _prefetchNext() {
    if (_queue.isEmpty || _queue.length < 2) return;
    final nextIdx = _shuffle
        ? -1 // shuffle tidak bisa diprediksi, skip prefetch
        : (_currentIndex + 1) % _queue.length;
    if (nextIdx < 0 || nextIdx == _currentIndex) return;
    final next = _queue[nextIdx];
    if (!next.filePath.startsWith('youtube:')) return;
    final id = next.filePath.split(':')[1];
    // Fire and forget
    YoutubeService().prefetchAudioUrl(id);
  }

  Future<void> _loadLyrics(Song song) async {
    _lyrics = [];
    _lyricsSynced = false;
    if (song.lrcPath == null) return;
    final resolved = await _fileService.resolvePath(song.lrcPath);
    if (resolved == null) return;
    final content = await _fileService.readLrc(resolved);
    if (content != null) {
      _lyrics = LyricsLine.parseLrc(content);
      _lyricsSynced = _lyrics.any((l) => l.timestamp > Duration.zero);
    }
  }

  Future<void> togglePlay() async {
    _error = null;
    try {
      if (_player.playing) {
        await _player.pause();
      } else {
        await _player.play();
      }
    } catch (e) {
      _error = "Playback error: ${e.toString()}";
    }
    notifyListeners();
  }

  Future<void> skipNext() async {
    if (_queue.isEmpty) return;
    if (_shuffle && _queue.length > 1) {
      int next;
      do {
        next = Random().nextInt(_queue.length);
      } while (next == _currentIndex);
      _currentIndex = next;
    } else {
      _currentIndex = (_currentIndex + 1) % _queue.length;
    }
    await _loadCurrent(track: true);
    if (_error == null) {
      try {
        await _player.play();
      } catch (e) {
        _error = "Failed to play next: ${e.toString()}";
        notifyListeners();
      }
    }
  }

  Future<void> skipPrevious() async {
    if (_queue.isEmpty) return;
    if (_player.position.inSeconds > 3) {
      try {
        await _player.seek(Duration.zero);
      } catch (e) {
        _error = "Failed to seek: ${e.toString()}";
        notifyListeners();
      }
      return;
    }
    _currentIndex = (_currentIndex - 1 + _queue.length) % _queue.length;
    await _loadCurrent(track: true);
    if (_error == null) {
      try {
        await _player.play();
      } catch (e) {
        _error = "Failed to play previous: ${e.toString()}";
        notifyListeners();
      }
    }
  }

  Future<void> seekTo(Duration position) async {
    try {
      await _player.seek(position);
      seekTicker.value++; // Beritahu LyricsScreen agar re-scroll
    } catch (e) {
      _error = "Failed to seek: ${e.toString()}";
      notifyListeners();
    }
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    notifyListeners();
  }

  void cycleRepeat() {
    _repeat = RepeatMode.values[(_repeat.index + 1) % RepeatMode.values.length];
    _applyLoopMode();
    notifyListeners();
  }

  /// Mode "Satu lagu" memakai loop bawaan player (mulus & andal, termasuk untuk
  /// stream YouTube) sehingga tidak mentok di akhir lagu. Mode lain pakai
  /// LoopMode.off karena antrean dikelola manual (lihat [_handleSongEnd]).
  void _applyLoopMode() {
    _player.setLoopMode(
        _repeat == RepeatMode.one ? LoopMode.one : LoopMode.off);
  }

  Future<void> addToQueue(Song song) async {
    _queue.add(song);
    notifyListeners();
  }

  Future<void> playNext(Song song) async {
    _queue.insert(_currentIndex + 1, song);
    notifyListeners();
  }

  Future<void> reloadLyrics() async {
    if (currentSong != null) await _loadLyrics(currentSong!);
    notifyListeners();
  }

  /// Sinkronkan objek lagu di queue dengan versi terbaru (mis. setelah edit/save LRC)
  Future<void> updateSongInQueue(Song updated) async {
    bool changed = false;
    for (int i = 0; i < _queue.length; i++) {
      if (_queue[i].id == updated.id) {
        _queue[i] = updated;
        changed = true;
      }
    }
    if (changed) {
      // Reload lirik dari lagu yang sedang diputar bila itu yang berubah
      if (currentSong?.id == updated.id) {
        await _loadLyrics(updated);
      }
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _player.dispose();
    super.dispose();
  }
}
