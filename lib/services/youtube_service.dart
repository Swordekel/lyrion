import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class YTSong {
  final String id;
  final String title;
  final String originalTitle;
  final String artist;
  final Duration duration;
  final String thumbnailUrl;

  YTSong({
    required this.id,
    required this.title,
    required this.originalTitle,
    required this.artist,
    required this.duration,
    required this.thumbnailUrl,
  });
}

class YoutubeService {
  static final YoutubeService _instance = YoutubeService._();
  factory YoutubeService() => _instance;
  YoutubeService._();

  final _uuid = const Uuid();

  Future<Directory> get _storageDir async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'lyrion_music'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> _subDir(String name) async {
    final base = await _storageDir;
    final dir = Directory(p.join(base.path, name));
    if (!await dir.exists()) await dir.create();
    return dir;
  }

  // ---------------------------------------------------------------------------
  // SEARCH — menggunakan youtube_explode_dart (handal untuk search)
  // ---------------------------------------------------------------------------

  /// Mencari lagu di YouTube berdasarkan query.
  Future<List<YTSong>> searchSongs(String query) async {
    final yt = YoutubeExplode();
    try {
      final searchList = await yt.search.search(query);
      final songs = <YTSong>[];
      for (final video in searchList) {
        if (video.duration == null || video.duration == Duration.zero) continue;
        songs.add(YTSong(
          id: video.id.value,
          title: cleanYouTubeTitle(video.title),
          originalTitle: video.title,
          artist: video.author,
          duration: video.duration ?? Duration.zero,
          thumbnailUrl: video.thumbnails.mediumResUrl,
        ));
      }
      return songs;
    } catch (e) {
      debugPrint('Error searching YouTube: $e');
      return [];
    } finally {
      yt.close();
    }
  }

  // ---------------------------------------------------------------------------
  // DOWNLOAD AUDIO — via youtube_explode_dart dengan AndroidVR client
  // ---------------------------------------------------------------------------

  /// Mengunduh audio terbaik (m4a) menggunakan client androidVr untuk bypass throttling.
  Future<String?> downloadAudio(
    String videoId,
    Function(double progress) onProgress,
  ) async {
    final yt = YoutubeExplode();
    File? file;
    IOSink? output;
    try {
      debugPrint('[YT] downloadAudio: $videoId (androidVr client)');
      onProgress(0.0);

      // Gunakan androidVr client untuk bypass n-signature throttling
      final manifest = await yt.videos.streamsClient
          .getManifest(
            videoId,
            ytClients: [YoutubeApiClient.androidVr],
          )
          .timeout(const Duration(seconds: 30));

      final audioStreamInfo = manifest.audioOnly.withHighestBitrate();
      final totalBytes = audioStreamInfo.size.totalBytes;
      debugPrint(
        '[YT] Audio: ${(totalBytes / 1024 / 1024).toStringAsFixed(1)} MB',
      );

      final audioDir = await _subDir('audio');
      final destPath = p.join(audioDir.path, '${_uuid.v4()}.m4a');
      file = File(destPath);
      output = file.openWrite();

      int bytesDownloaded = 0;
      final stream = yt.videos.streamsClient.get(audioStreamInfo);
      await for (final data in stream.timeout(const Duration(seconds: 30))) {
        output.add(data);
        bytesDownloaded += data.length;
        if (totalBytes > 0) onProgress(bytesDownloaded / totalBytes);
      }

      await output.flush();
      await output.close();
      output = null;
      debugPrint('[YT] Audio selesai: $destPath');
      return destPath;
    } catch (e, stack) {
      debugPrint('[YT] Error audio: $e\n$stack');
      try {
        await output?.close();
        if (file != null && await file.exists()) await file.delete();
      } catch (_) {}
      return null;
    } finally {
      yt.close();
    }
  }

  // ---------------------------------------------------------------------------
  // DOWNLOAD VIDEO — via youtube_explode_dart dengan AndroidVR client
  // ---------------------------------------------------------------------------

  /// Mengunduh video MP4 dengan resolusi setinggi mungkin di bawah 150MB.
  /// Untuk background video → prefer videoOnly (resolusi lebih tinggi tersedia)
  /// karena background tidak butuh audio.
  Future<String?> downloadVideo(
    String videoId,
    Function(double progress) onProgress,
  ) async {
    final yt = YoutubeExplode();
    File? file;
    IOSink? output;
    try {
      debugPrint('[YT] downloadVideo: $videoId — cari kualitas tertinggi ≤150MB');
      onProgress(0.0);

      // Pakai multiple clients agar dapat manifest lengkap dengan banyak resolusi.
      // androidVr → bypass throttling, android & web → kualitas video tinggi.
      StreamManifest? manifest;
      final clients = [
        [YoutubeApiClient.androidVr, YoutubeApiClient.android],
        [YoutubeApiClient.androidVr],
        [YoutubeApiClient.android],
        [YoutubeApiClient.tv],
      ];
      for (final clientList in clients) {
        try {
          manifest = await yt.videos.streamsClient
              .getManifest(videoId, ytClients: clientList)
              .timeout(const Duration(seconds: 30));
          debugPrint(
              '[YT] Manifest didapat dari client: ${clientList.map((c) => c.payload['clientName']).join(', ')}');
          break;
        } catch (e) {
          debugPrint('[YT] Client gagal: $e — coba berikutnya');
        }
      }
      if (manifest == null) {
        throw Exception('Tidak bisa dapat manifest video');
      }

      const maxBytes = 150 * 1024 * 1024;

      // Kumpulkan SEMUA stream video kandidat (mp4 + webm, videoOnly + muxed)
      // dengan ukuran ≤ 150MB. videoOnly lebih dipilih karena resolusi lebih
      // tinggi tersedia (1080p, bahkan 1440p/4K), sedangkan muxed YouTube
      // sekarang sering cuma 360p.
      final candidates = <_VideoCandidate>[];
      void addIfFits(StreamInfo s, bool isVideoOnly) {
        final sz = s.size.totalBytes;
        if (sz > 0 && sz <= maxBytes) {
          int height = 0;
          if (s is VideoStreamInfo) height = s.videoResolution.height;
          candidates.add(_VideoCandidate(
            stream: s,
            sizeBytes: sz,
            height: height,
            isVideoOnly: isVideoOnly,
            isMp4: s.container == StreamContainer.mp4,
          ));
        }
      }

      for (final s in manifest.videoOnly) {
        addIfFits(s, true);
      }
      for (final s in manifest.muxed) {
        addIfFits(s, false);
      }

      if (candidates.isEmpty) {
        // Tidak ada yang muat 150MB → fallback ke yang terkecil
        StreamInfo? smallest;
        int smallestSize = -1;
        for (final s in [...manifest.videoOnly, ...manifest.muxed]) {
          final sz = s.size.totalBytes;
          if (sz > 0 && (smallestSize == -1 || sz < smallestSize)) {
            smallest = s;
            smallestSize = sz;
          }
        }
        if (smallest == null) {
          throw Exception('Tidak ditemukan stream video');
        }
        candidates.add(_VideoCandidate(
          stream: smallest,
          sizeBytes: smallestSize,
          height: smallest is VideoStreamInfo
              ? smallest.videoResolution.height
              : 0,
          isVideoOnly: smallest is VideoOnlyStreamInfo,
          isMp4: smallest.container == StreamContainer.mp4,
        ));
        debugPrint('[YT] Tidak ada stream ≤150MB, fallback ke terkecil');
      }

      // Sorting: prioritas tertinggi adalah RESOLUSI (height),
      // lalu prefer videoOnly daripada muxed (videoOnly biasanya kualitas lebih baik),
      // lalu prefer MP4 daripada webm (kompatibilitas player).
      candidates.sort((a, b) {
        // Resolusi tertinggi dulu
        if (a.height != b.height) return b.height.compareTo(a.height);
        // videoOnly dulu
        if (a.isVideoOnly != b.isVideoOnly) {
          return a.isVideoOnly ? -1 : 1;
        }
        // MP4 dulu
        if (a.isMp4 != b.isMp4) return a.isMp4 ? -1 : 1;
        // Bitrate lebih tinggi dulu (size besar)
        return b.sizeBytes.compareTo(a.sizeBytes);
      });

      final chosen = candidates.first;
      final selectedStream = chosen.stream;

      debugPrint(
          '[YT] Dipilih: ${chosen.height}p, ${(chosen.sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB, '
          'videoOnly=${chosen.isVideoOnly}, mp4=${chosen.isMp4}');

      final totalBytes = selectedStream.size.totalBytes;

      final videoDir = await _subDir('videos');
      final ext =
          selectedStream.container == StreamContainer.mp4 ? '.mp4' : '.webm';
      final destPath = p.join(videoDir.path, '${_uuid.v4()}$ext');
      file = File(destPath);
      output = file.openWrite();

      int bytesDownloaded = 0;
      final stream = yt.videos.streamsClient.get(selectedStream);
      await for (final data in stream.timeout(const Duration(seconds: 30))) {
        output.add(data);
        bytesDownloaded += data.length;
        if (totalBytes > 0) onProgress(bytesDownloaded / totalBytes);
      }

      await output.flush();
      await output.close();
      output = null;
      debugPrint('[YT] Video selesai: $destPath');
      return destPath;
    } catch (e, stack) {
      debugPrint('[YT] Error video: $e\n$stack');
      try {
        await output?.close();
        if (file != null && await file.exists()) await file.delete();
      } catch (_) {}
      return null;
    } finally {
      yt.close();
    }
  }

  // ---------------------------------------------------------------------------
  // HELPER — download HTTP stream dengan progress (untuk thumbnail dll)
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // THUMBNAIL — download cover art
  // ---------------------------------------------------------------------------

  /// Mengunduh thumbnail untuk dijadikan cover art lokal.
  Future<String?> downloadThumbnail(String url) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response =
          await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final bytes = await response.fold<List<int>>(
          [],
          (list, element) => list..addAll(element),
        );
        final imgDir = await _subDir('images');
        final dest = p.join(imgDir.path, '${_uuid.v4()}.jpg');
        await File(dest).writeAsBytes(bytes);
        return dest;
      }
    } catch (e) {
      debugPrint('Error downloading thumbnail: $e');
    } finally {
      client.close();
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // UTILS
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // STREAMING URLS
  // ---------------------------------------------------------------------------

  // ── Stream URL Cache ─────────────────────────────────────────────────────
  // YouTube URLs umumnya valid 4-6 jam. Cache di memori agar tidak fetch ulang
  // setiap kali ganti lagu / re-open lyrics screen.
  static const _kStreamCacheTtl = Duration(hours: 4);
  final Map<String, _CachedStream> _streamCache = {};

  String? _cachedUrl(String key) {
    final c = _streamCache[key];
    if (c == null) return null;
    if (DateTime.now().difference(c.cachedAt) > _kStreamCacheTtl) {
      _streamCache.remove(key);
      return null;
    }
    return c.url;
  }

  void _putCache(String key, String url) {
    _streamCache[key] = _CachedStream(url: url, cachedAt: DateTime.now());
    // Limit cache size
    if (_streamCache.length > 50) {
      final oldest = _streamCache.entries
          .reduce((a, b) => a.value.cachedAt.isBefore(b.value.cachedAt) ? a : b);
      _streamCache.remove(oldest.key);
    }
  }

  /// Hapus semua cache untuk videoId tertentu (audio + semua resolusi video).
  /// Dipanggil saat URL stale terdeteksi (Source error / init failed).
  void invalidateCache(String videoId) {
    _streamCache.removeWhere((key, _) => key.endsWith(':$videoId'));
    debugPrint('[YT] Cache invalidated: $videoId');
  }

  /// Client yang berhasil terakhir — coba duluan kali berikutnya
  YoutubeApiClient? _lastSuccessfulClient;

  /// Coba dapatkan manifest dengan urutan client (fallback bila bot-detected).
  /// Client yang sukses terakhir akan dicoba duluan untuk speed.
  Future<StreamManifest> _getManifestWithFallback(
      YoutubeExplode yt, String videoId) async {
    final allClients = [
      YoutubeApiClient.androidVr,
      YoutubeApiClient.android,
      YoutubeApiClient.tv,
      YoutubeApiClient.ios,
      YoutubeApiClient.mediaConnect,
    ];
    // Urutkan agar client yang last-success dicoba duluan
    final ordered = <YoutubeApiClient>[];
    if (_lastSuccessfulClient != null) ordered.add(_lastSuccessfulClient!);
    for (final c in allClients) {
      if (c != _lastSuccessfulClient) ordered.add(c);
    }

    Object? lastError;
    for (final client in ordered) {
      try {
        final manifest = await yt.videos.streamsClient
            .getManifest(videoId, ytClients: [client])
            .timeout(const Duration(seconds: 12));
        _lastSuccessfulClient = client;
        debugPrint('[YT] Manifest OK via: ${client.payload['clientName']}');
        return manifest;
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('Semua client gagal: $lastError');
  }

  /// Mengambil URL streaming audio langsung dari YouTube (dengan cache).
  Future<String> getAudioStreamUrl(String videoId) async {
    final cacheKey = 'audio:$videoId';
    final cached = _cachedUrl(cacheKey);
    if (cached != null) {
      debugPrint('[YT] Cache HIT audio: $videoId');
      return cached;
    }
    final yt = YoutubeExplode();
    try {
      final manifest = await _getManifestWithFallback(yt, videoId);
      final audioStreamInfo = manifest.audioOnly.withHighestBitrate();
      final url = audioStreamInfo.url.toString();
      _putCache(cacheKey, url);
      return url;
    } finally {
      yt.close();
    }
  }

  /// Ambil daftar URL audio dari MULTIPLE client sekaligus — dipakai bila
  /// URL dari satu client gagal di-load player (Source error / 403 / dll).
  /// Caller bisa coba URL satu per satu.
  Future<List<String>> getAudioStreamUrlsAllClients(String videoId) async {
    final clients = [
      YoutubeApiClient.androidVr,
      YoutubeApiClient.ios,
      YoutubeApiClient.android,
      YoutubeApiClient.tv,
      YoutubeApiClient.mediaConnect,
    ];
    final urls = <String>[];
    for (final client in clients) {
      final yt = YoutubeExplode();
      try {
        final manifest = await yt.videos.streamsClient
            .getManifest(videoId, ytClients: [client])
            .timeout(const Duration(seconds: 10));
        try {
          final audio = manifest.audioOnly.withHighestBitrate();
          urls.add(audio.url.toString());
          debugPrint('[YT] Audio URL via ${client.payload['clientName']} OK');
        } catch (_) {
          // Tidak ada audio stream dari client ini
        }
      } catch (e) {
        debugPrint(
            '[YT] Manifest fail via ${client.payload['clientName']}: $e');
      } finally {
        yt.close();
      }
    }
    return urls;
  }

  /// Tentukan max resolusi berdasarkan tipe koneksi.
  /// - WiFi/Ethernet → 720p (default optimal)
  /// - Mobile data → 480p (hemat data + tetap halus)
  /// - None / lambat → 360p (fallback minimum)
  Future<int> recommendedMaxHeight() async {
    try {
      final list = await Connectivity().checkConnectivity();
      if (list.contains(ConnectivityResult.wifi) ||
          list.contains(ConnectivityResult.ethernet)) {
        return 720;
      }
      if (list.contains(ConnectivityResult.mobile)) {
        return 480;
      }
      return 360;
    } catch (_) {
      return 480; // safe default
    }
  }

  /// Mengambil URL streaming video YouTube dengan resolusi adaptif.
  /// Default: deteksi otomatis via jaringan.
  /// Bila [maxHeight] dispesifikkan, paksa pakai itu.
  /// Bila stream gagal init di player, panggil ulang dengan [maxHeight] lebih kecil.
  Future<String> getVideoStreamUrl(String videoId, {int? maxHeight}) async {
    final effectiveMax = maxHeight ?? await recommendedMaxHeight();
    final cacheKey = 'video$effectiveMax:$videoId';
    final cached = _cachedUrl(cacheKey);
    if (cached != null) {
      debugPrint('[YT] Cache HIT video ${effectiveMax}p: $videoId');
      return cached;
    }
    final yt = YoutubeExplode();
    try {
      final manifest = await _getManifestWithFallback(yt, videoId);
      final candidates = <VideoStreamInfo>[];
      for (final s in manifest.videoOnly) {
        if (s.videoResolution.height <= effectiveMax) candidates.add(s);
      }
      if (candidates.isEmpty) {
        for (final s in manifest.muxed) {
          if (s.videoResolution.height <= effectiveMax) candidates.add(s);
        }
      }
      String url;
      int chosenHeight = 0;
      if (candidates.isNotEmpty) {
        // Utamakan MP4 (H.264) — paling kompatibel di banyak perangkat & emulator
        // (yang sering tidak punya decoder VP9/AV1, menyebabkan "Source error").
        // Setelah itu baru pilih resolusi tertinggi.
        candidates.sort((a, b) {
          final aMp4 = a.container == StreamContainer.mp4;
          final bMp4 = b.container == StreamContainer.mp4;
          if (aMp4 != bMp4) return aMp4 ? -1 : 1;
          return b.videoResolution.height.compareTo(a.videoResolution.height);
        });
        url = candidates.first.url.toString();
        chosenHeight = candidates.first.videoResolution.height;
      } else {
        final all = [...manifest.videoOnly, ...manifest.muxed]
          ..sort((a, b) =>
              a.videoResolution.height.compareTo(b.videoResolution.height));
        if (all.isEmpty) throw Exception('Tidak ada stream video tersedia');
        url = all.first.url.toString();
        chosenHeight = all.first.videoResolution.height;
      }
      debugPrint('[YT] Video ${chosenHeight}p (target $effectiveMax) untuk $videoId');
      _putCache(cacheKey, url);
      return url;
    } finally {
      yt.close();
    }
  }

  /// Daftar tingkatan fallback bila resolusi yang dipilih gagal/lambat.
  static const List<int> videoFallbackLadder = [720, 480, 360, 240];

  /// Tingkat resolusi LEBIH RENDAH dari [current], atau null bila sudah paling rendah.
  int? nextLowerHeight(int current) {
    for (final h in videoFallbackLadder) {
      if (h < current) return h;
    }
    return null;
  }

  /// Prefetch URL stream audio di background — dipanggil setelah lagu sekarang
  /// loaded agar lagu berikutnya instant saat user tap skip.
  Future<void> prefetchAudioUrl(String videoId) async {
    if (_cachedUrl('audio:$videoId') != null) return;
    try {
      await getAudioStreamUrl(videoId);
      debugPrint('[YT] Prefetched audio: $videoId');
    } catch (e) {
      debugPrint('[YT] Prefetch failed: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // TITLE CLEANER
  // ---------------------------------------------------------------------------

  /// Membersihkan judul lagu YouTube dari tag video/audio.
  String cleanYouTubeTitle(String title) {
    var cleaned = title;
    final regexes = [
      RegExp(
        r'\s*[\(\[][^\]\)]*(?:official|video|audio|lyrics|hd|4k|mv|music video|remastered|version|lirik|clip|visualizer|karaoke)[^\]\)]*[\)\]]',
        caseSensitive: false,
      ),
      RegExp(r'\s*feat\..*$', caseSensitive: false),
      RegExp(r'\s*ft\..*$', caseSensitive: false),
      RegExp(r'\s*\|\s*.*$', caseSensitive: false),
    ];
    for (final re in regexes) {
      cleaned = cleaned.replaceAll(re, '');
    }
    return cleaned.trim();
  }
}

// Helper: entry cache URL stream
class _CachedStream {
  final String url;
  final DateTime cachedAt;
  _CachedStream({required this.url, required this.cachedAt});
}

// Helper: kandidat stream video untuk dipilih
class _VideoCandidate {
  final StreamInfo stream;
  final int sizeBytes;
  final int height;
  final bool isVideoOnly;
  final bool isMp4;
  _VideoCandidate({
    required this.stream,
    required this.sizeBytes,
    required this.height,
    required this.isVideoOnly,
    required this.isMp4,
  });
}
