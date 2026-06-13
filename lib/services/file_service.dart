import 'dart:io';
import 'dart:convert';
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

  /// Mengunduh lirik dari LRCLIB API berdasarkan artis, judul, dan durasi (dalam detik).
  /// Menggunakan 3 tingkat fallback pencarian (presisi -> pencarian get -> pencarian search).
  Future<String?> downloadLyricsOnline(String artist, String title, int durationSec) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);

    // Bersihkan nama artis dan judul dari tag video/audio umum serta prefix nama artis
    final cleanArtist = _cleanLyricsSearchString(artist);
    final cleanTitle = _cleanLyricsSearchString(title, artistToStrip: cleanArtist);

    try {
      // Fallback 1: Pencarian presisi dengan nama artis, judul, dan durasi
      var uri = Uri.parse(
        'https://lrclib.net/api/get?artist_name=${Uri.encodeComponent(cleanArtist)}&track_name=${Uri.encodeComponent(cleanTitle)}&duration=$durationSec',
      );
      var request = await client.getUrl(uri);
      request.headers.add('User-Agent', 'LyrionMusic/1.0.0 (contact: github.com/Swordekel/lyrion)');
      var response = await request.close().timeout(const Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        final body = await response.transform(utf8.decoder).join();
        final data = jsonDecode(body);
        if (data['syncedLyrics'] != null && (data['syncedLyrics'] as String).trim().isNotEmpty) {
          return data['syncedLyrics'] as String;
        }
      }

      // Fallback 2: Pencarian dengan nama artis dan judul saja (jika durasi beda tipis)
      uri = Uri.parse(
        'https://lrclib.net/api/get?artist_name=${Uri.encodeComponent(cleanArtist)}&track_name=${Uri.encodeComponent(cleanTitle)}',
      );
      request = await client.getUrl(uri);
      request.headers.add('User-Agent', 'LyrionMusic/1.0.0 (contact: github.com/Swordekel/lyrion)');
      response = await request.close().timeout(const Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        final body = await response.transform(utf8.decoder).join();
        final data = jsonDecode(body);
        if (data['syncedLyrics'] != null && (data['syncedLyrics'] as String).trim().isNotEmpty) {
          return data['syncedLyrics'] as String;
        }
      }

      // Fallback 3: Pencarian bebas/search query jika get tidak menghasilkan apa-apa
      uri = Uri.parse(
        'https://lrclib.net/api/search?q=${Uri.encodeComponent("$cleanArtist $cleanTitle")}',
      );
      request = await client.getUrl(uri);
      request.headers.add('User-Agent', 'LyrionMusic/1.0.0 (contact: github.com/Swordekel/lyrion)');
      response = await request.close().timeout(const Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        final body = await response.transform(utf8.decoder).join();
        final List<dynamic> results = jsonDecode(body);
        for (final item in results) {
          if (item['syncedLyrics'] != null && (item['syncedLyrics'] as String).trim().isNotEmpty) {
            return item['syncedLyrics'] as String;
          }
        }
      }
    } catch (e) {
      stderr.writeln('Error downloading lyrics from LRCLIB: $e');
    } finally {
      client.close();
    }
    return null;
  }

  String _cleanLyricsSearchString(String s, {String? artistToStrip}) {
    var cleaned = s;
    
    // Jika ada info artist yang mendahului judul (misal "Artist - Title"), hapus artist-nya
    if (artistToStrip != null && artistToStrip.trim().isNotEmpty) {
      final artistPattern = RegExp('^${RegExp.escape(artistToStrip.trim())}' r'\s*[-–—:]\s*', caseSensitive: false);
      cleaned = cleaned.replaceFirst(artistPattern, '');
    }

    final regexes = [
      RegExp(r'\s*[\(\[][^\]\)]*(?:official|video|audio|lyrics|hd|4k|mv|music video|remastered|version)[^\]\)]*[\)\]]', caseSensitive: false),
      RegExp(r'\s*feat\..*$', caseSensitive: false),
      RegExp(r'\s*ft\..*$', caseSensitive: false),
    ];
    for (final re in regexes) {
      cleaned = cleaned.replaceAll(re, '');
    }
    return cleaned.trim();
  }
}
