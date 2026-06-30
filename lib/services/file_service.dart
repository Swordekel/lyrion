import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:permission_handler/permission_handler.dart';

/// Hasil ekstraksi metadata dari file audio
class AudioMeta {
  final String? title;
  final String? artist;
  final String? album;
  final int durationMs;
  final String? coverPath;
  const AudioMeta({
    this.title,
    this.artist,
    this.album,
    this.durationMs = 0,
    this.coverPath,
  });
}

class FileService {
  static final FileService _instance = FileService._();
  factory FileService() => _instance;
  FileService._();

  final _uuid = const Uuid();

  /// Ekstrak metadata (judul, artis, album, durasi, cover) dari file audio.
  /// Cover disimpan ke folder images dan path-nya dikembalikan.
  Future<AudioMeta> extractMetadata(String filePath) async {
    try {
      final track = readMetadata(File(filePath), getImage: true);
      String? coverPath;
      if (track.pictures.isNotEmpty) {
        final pic = track.pictures.first;
        final imgDir = await _subDir('images');
        final ext = pic.mimetype.contains('png') ? '.png' : '.jpg';
        final dest = p.join(imgDir.path, '${_uuid.v4()}$ext');
        await File(dest).writeAsBytes(pic.bytes);
        coverPath = dest;
      }
      return AudioMeta(
        title: track.title,
        artist: track.artist,
        album: track.album,
        durationMs: track.duration?.inMilliseconds ?? 0,
        coverPath: coverPath,
      );
    } catch (e) {
      stderr.writeln('Error extract metadata: $e');
      return const AudioMeta();
    }
  }

  // ── Runtime Permissions ───────────────────────────────────────────────────

  Future<bool> requestAudioPermission() async {
    if (!Platform.isAndroid) return true;
    final storage = await Permission.storage.status;
    if (storage.isGranted) return true;
    
    final audio = await Permission.audio.status;
    if (audio.isGranted) return true;

    final requestStorage = await Permission.storage.request();
    if (requestStorage.isGranted) return true;

    final requestAudio = await Permission.audio.request();
    return requestAudio.isGranted;
  }

  Future<bool> requestImagePermission() async {
    if (!Platform.isAndroid) return true;
    final storage = await Permission.storage.status;
    if (storage.isGranted) return true;
    
    final photos = await Permission.photos.status;
    if (photos.isGranted) return true;

    final requestStorage = await Permission.storage.request();
    if (requestStorage.isGranted) return true;

    final requestPhotos = await Permission.photos.request();
    return requestPhotos.isGranted;
  }

  Future<bool> requestVideoPermission() async {
    if (!Platform.isAndroid) return true;
    final storage = await Permission.storage.status;
    if (storage.isGranted) return true;
    
    final videos = await Permission.videos.status;
    if (videos.isGranted) return true;

    final requestStorage = await Permission.storage.request();
    if (requestStorage.isGranted) return true;

    final requestVideos = await Permission.videos.request();
    return requestVideos.isGranted;
  }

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

  /// Resolve path absolut yang mungkin stale (mis. karena package rename).
  /// - Bila file ada di path tersimpan → kembalikan apa adanya.
  /// - Bila tidak, coba relokasi ke folder app saat ini (mencari nama subfolder
  ///   `audio/images/videos/lyrics` + nama file dari path lama).
  /// - Bila tetap tidak ada → null.
  Future<String?> resolvePath(String? stored) async {
    if (stored == null || stored.isEmpty) return null;
    if (stored.startsWith('http') || stored.startsWith('youtube:')) return stored;
    if (await File(stored).exists()) return stored;

    final segments = p.split(stored);
    // Cari segmen subdir yang dikenal
    const knownSubdirs = {'audio', 'images', 'videos', 'lyrics'};
    int subIdx = -1;
    for (int i = segments.length - 2; i >= 0; i--) {
      if (knownSubdirs.contains(segments[i])) {
        subIdx = i;
        break;
      }
    }
    if (subIdx < 0) return null;

    final rel = p.joinAll(segments.sublist(subIdx));
    final base = await _storageDir;
    final candidate = p.join(base.path, rel);
    if (await File(candidate).exists()) return candidate;

    // Coba juga folder lama "vibe_music" / nama lain
    final docsBase = await getApplicationDocumentsDirectory();
    for (final folder in ['lyrion_music', 'vibe_music']) {
      final alt = p.join(docsBase.path, folder, rel);
      if (await File(alt).exists()) return alt;
    }
    return null;
  }

  // ── Pick & copy audio file ─────────────────────────────────────────────────

  Future<Map<String, dynamic>?> pickAndCopyAudio() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'flac', 'wav', 'aac', 'm4a', 'ogg'],
        allowMultiple: true,
      );
      if (result == null || result.files.isEmpty) return null;

      final audioDir = await _subDir('audio');
      final saved = <Map<String, dynamic>>[];

      for (final file in result.files) {
        if (file.path == null) continue;
        try {
          final ext = p.extension(file.path!);
          final dest = p.join(audioDir.path, '${_uuid.v4()}$ext');
          await File(file.path!).copy(dest);
          saved.add({'path': dest, 'name': p.basenameWithoutExtension(file.name)});
        } catch (e) {
          stderr.writeln("Error copying file ${file.name}: $e");
        }
      }

      return saved.isEmpty ? null : {'files': saved};
    } catch (e) {
      stderr.writeln("Error picking/copying audio: $e");
      return null;
    }
  }

  // ── Pick & copy image ──────────────────────────────────────────────────────

  Future<String?> pickAndCopyImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
      );
      if (result == null || result.files.isEmpty || result.files.single.path == null) return null;

      final imgDir = await _subDir('images');
      final src = result.files.single.path!;
      final ext = p.extension(src);
      final dest = p.join(imgDir.path, '${_uuid.v4()}$ext');
      await File(src).copy(dest);
      return dest;
    } catch (e) {
      stderr.writeln("Error picking/copying image: $e");
      return null;
    }
  }

  // ── Pick & copy video ──────────────────────────────────────────────────────

  static const int maxVideoSizeMb = 150; // batas maksimum 150 MB

  /// Returns path jika berhasil, null jika batal/gagal.
  /// Returns 'SIZE_EXCEEDED' jika file terlalu besar.
  Future<String?> pickAndCopyVideo() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
      );
      if (result == null || result.files.isEmpty || result.files.single.path == null) return null;

      final src = result.files.single.path!;

      // Cek ukuran file
      final fileSize = await File(src).length();
      final fileSizeMb = fileSize / (1024 * 1024);
      if (fileSizeMb > maxVideoSizeMb) {
        stderr.writeln('Video terlalu besar: ${fileSizeMb.toStringAsFixed(1)} MB');
        return 'SIZE_EXCEEDED:${fileSizeMb.toStringAsFixed(0)}MB';
      }

      final vidDir = await _subDir('videos');
      final ext = p.extension(src);
      final dest = p.join(vidDir.path, '${_uuid.v4()}$ext');
      await File(src).copy(dest);
      return dest;
    } catch (e) {
      stderr.writeln("Error picking/copying video: $e");
      return null;
    }
  }

  // ── Save LRC file ──────────────────────────────────────────────────────────

  Future<String> saveLrc(String songId, String content) async {
    final lrcDir = await _subDir('lyrics');
    final dest = p.join(lrcDir.path, '$songId.lrc');
    await File(dest).writeAsString(content);
    return dest;
  }

  Future<String?> readLrc(String lrcPath) async {
    final file = File(lrcPath);
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  Future<void> deleteFile(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  /// Mengunduh lirik dari LRCLIB berdasarkan artis, judul, dan durasi (detik).
  /// Strategi: get presisi (dengan durasi) → get tanpa durasi → search terstruktur
  /// → search bebas. Memilih kandidat *synced* dengan durasi terdekat; bila tidak
  /// ada lirik tersinkron sama sekali, mengembalikan lirik polos (plain) sebagai
  /// cadangan agar tetap bisa ditampilkan.
  Future<String?> downloadLyricsOnline(
      String artist, String title, int durationSec) async {
    final cleanArtist = _cleanLyricsSearchString(artist);
    final cleanTitle = _cleanLyricsSearchString(title, artistToStrip: cleanArtist);

    // Banyak lagu YouTube menaruh artis DI DALAM judul ("Artis - Judul")
    // sementara field artist berisi nama channel (mis. "...VEVO" / "- Topic").
    // Pecah "Artis - Judul" agar dapat artis & judul inti yang andal.
    String coreArtist = cleanArtist;
    String coreTitle = cleanTitle;
    final dash = cleanTitle.indexOf(' - ');
    if (dash > 0) {
      coreArtist = cleanTitle.substring(0, dash).trim();
      coreTitle = cleanTitle.substring(dash + 3).trim();
    }

    String enc(String s) => Uri.encodeComponent(s);
    debugPrint('[LRC] cari: artist=$cleanArtist | title=$cleanTitle | '
        'core=$coreArtist/$coreTitle | dur=$durationSec');

    // Pakai paket http (jalur jaringan yang terbukti jalan di app ini) dengan
    // timeout longgar — emulator/jaringan lambat butuh waktu lebih untuk TLS.
    // Tangani error PER-REQUEST (return null) agar satu request gagal tidak
    // membatalkan SELURUH rangkaian fallback.
    Future<dynamic> fetch(String url) async {
      try {
        final res = await http.get(
          Uri.parse(url),
          headers: const {
            'User-Agent':
                'LyrionMusic/1.0.0 (contact: github.com/Swordekel/lyrion)'
          },
        ).timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) {
          debugPrint('[LRC] ${res.statusCode} $url');
          return null;
        }
        return jsonDecode(res.body);
      } catch (e) {
        debugPrint('[LRC] error: $e');
        return null;
      }
    }

    String? syncedOf(dynamic o) {
      if (o is Map) {
        final s = o['syncedLyrics'] as String?;
        if (s != null && s.trim().isNotEmpty) return s;
      }
      return null;
    }

    String? plainFallback;
    void keepPlain(dynamic o) {
      if (plainFallback != null || o is! Map) return;
      final p = o['plainLyrics'] as String?;
      if (p != null && p.trim().isNotEmpty) plainFallback = p;
    }

    const base = 'https://lrclib.net/api';
    try {
      // Pasangan (artis, judul) yang dicoba: hasil pecahan dulu, lalu versi clean.
      final pairs = <List<String>>[
        [coreArtist, coreTitle],
        if (coreArtist != cleanArtist || coreTitle != cleanTitle)
          [cleanArtist, cleanTitle],
      ];
      for (final p in pairs) {
        final a = p[0], t = p[1];
        if (t.isEmpty) continue;
        // get presisi (dengan durasi) → tanpa durasi → search terstruktur
        var data = await fetch(
            '$base/get?artist_name=${enc(a)}&track_name=${enc(t)}&duration=$durationSec');
        var s = syncedOf(data);
        if (s != null) return s;
        keepPlain(data);

        data = await fetch('$base/get?artist_name=${enc(a)}&track_name=${enc(t)}');
        s = syncedOf(data);
        if (s != null) return s;
        keepPlain(data);

        var list =
            await fetch('$base/search?artist_name=${enc(a)}&track_name=${enc(t)}');
        s = _bestSyncedByDuration(list, durationSec,
            onPlain: (pl) => plainFallback ??= pl);
        if (s != null) return s;
      }

      // Fallback tahan banting: cari berdasarkan JUDUL saja, saring kemiripan
      // artis + durasi terdekat (atasi judul/artis YouTube yang berantakan).
      var list = await fetch('$base/search?track_name=${enc(coreTitle)}');
      var s = _bestSyncedByDuration(list, durationSec,
          artistHint: coreArtist, onPlain: (pl) => plainFallback ??= pl);
      if (s != null) return s;

      // Search bebas terakhir.
      list = await fetch('$base/search?q=${enc("$coreArtist $coreTitle")}');
      s = _bestSyncedByDuration(list, durationSec,
          artistHint: coreArtist, onPlain: (pl) => plainFallback ??= pl);
      if (s != null) return s;

      // Tidak ada synced → kembalikan plain bila ada.
      debugPrint(plainFallback != null
          ? '[LRC] tidak ada synced, pakai lirik polos'
          : '[LRC] tidak ditemukan sama sekali');
      return plainFallback;
    } catch (e) {
      debugPrint('[LRC] gagal: $e');
      return plainFallback;
    }
  }

  /// Dari daftar hasil LRCLIB, kembalikan syncedLyrics berdurasi paling dekat
  /// dengan [durationSec]. Memanggil [onPlain] dengan plainLyrics terdekat
  /// sebagai cadangan bila tidak ada satupun synced.
  String? _bestSyncedByDuration(dynamic list, int durationSec,
      {String? artistHint, void Function(String plain)? onPlain}) {
    if (list is! List) return null;
    final hint = artistHint?.toLowerCase().trim();
    bool artistOk(Map item) {
      if (hint == null || hint.isEmpty) return true;
      final a = (item['artistName'] as String? ?? '').toLowerCase();
      if (a.isEmpty) return true;
      return a.contains(hint) || hint.contains(a);
    }

    Map? bestSynced;
    num bestSyncedDiff = double.infinity;
    Map? bestPlain;
    num bestPlainDiff = double.infinity;
    for (final item in list) {
      if (item is! Map) continue;
      if (!artistOk(item)) continue;
      final dur = (item['duration'] as num?)?.toDouble() ?? 0;
      final diff = (dur - durationSec).abs();
      final synced = item['syncedLyrics'] as String?;
      final plain = item['plainLyrics'] as String?;
      if (synced != null && synced.trim().isNotEmpty && diff < bestSyncedDiff) {
        bestSynced = item;
        bestSyncedDiff = diff;
      }
      if (plain != null && plain.trim().isNotEmpty && diff < bestPlainDiff) {
        bestPlain = item;
        bestPlainDiff = diff;
      }
    }
    if (bestPlain != null && onPlain != null) {
      onPlain(bestPlain['plainLyrics'] as String);
    }
    return bestSynced != null ? bestSynced['syncedLyrics'] as String : null;
  }

  String _cleanLyricsSearchString(String s, {String? artistToStrip}) {
    var cleaned = s;

    // Buang penanda channel YouTube umum dari artis ("- Topic", "VEVO").
    cleaned = cleaned.replaceAll(
        RegExp(r'\s*-\s*topic\s*$', caseSensitive: false), '');
    cleaned =
        cleaned.replaceAll(RegExp(r'\s*VEVO\s*$', caseSensitive: false), '');

    // Jika ada info artist yang mendahului judul ("Artist - Title"), hapus artisnya
    if (artistToStrip != null && artistToStrip.trim().isNotEmpty) {
      final artistPattern = RegExp(
          '^${RegExp.escape(artistToStrip.trim())}' r'\s*[-–—:]\s*',
          caseSensitive: false);
      cleaned = cleaned.replaceFirst(artistPattern, '');
    }

    final regexes = [
      RegExp(
          r'\s*[\(\[][^\]\)]*(?:official|video|audio|lyrics|lyric|hd|4k|mv|music video|remastered|version|visualizer|lirik)[^\]\)]*[\)\]]',
          caseSensitive: false),
      RegExp(r'\s*feat\..*$', caseSensitive: false),
      RegExp(r'\s*ft\..*$', caseSensitive: false),
    ];
    for (final re in regexes) {
      cleaned = cleaned.replaceAll(re, '');
    }
    return cleaned.trim();
  }
}
