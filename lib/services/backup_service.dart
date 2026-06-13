import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import '../database/db_helper.dart';

/// Full backup & restore: membungkus metadata + SEMUA file (audio, cover,
/// video, lirik) ke dalam satu file .zip yang bisa dipindah antar device.
class BackupService {
  final _db = DbHelper();

  static const _kLikedCoverKey = 'liked_songs_cover';

  // Folder penyimpanan app (sama dengan FileService)
  Future<Directory> _storageDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'lyrion_music'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> _subDir(String name) async {
    final base = await _storageDir();
    final dir = Directory(p.join(base.path, name));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  // Tentukan folder ZIP berdasarkan kategori
  String _zipFolder(String category) => category;

  // ── Export → ZIP berisi semua file → bagikan ───────────────────────────────
  /// Backup dengan filter sesuai [scope].
  /// - BackupScope.all → semua data
  /// - BackupScope.favorites → hanya lagu favorit
  /// - BackupScope.playlists → semua playlist + lagu di dalamnya
  /// - BackupScope.albums → semua album + lagu di dalamnya
  Future<String> exportAndShare({BackupScope scope = BackupScope.all, bool metadataOnly = false}) async {
    final db = await _db.db;
    final allSongs = await db.query('songs');
    final allAlbums = await db.query('albums');
    final allPlaylists = await db.query('playlists');
    final allPlaylistSongs = await db.query('playlist_songs');

    // Tentukan apa yang masuk backup berdasarkan scope
    List<Map<String, Object?>> songs;
    List<Map<String, Object?>> albums;
    List<Map<String, Object?>> playlists;
    List<Map<String, Object?>> playlistSongs;

    switch (scope) {
      case BackupScope.all:
        songs = allSongs;
        albums = allAlbums;
        playlists = allPlaylists;
        playlistSongs = allPlaylistSongs;
      case BackupScope.favorites:
        // Hanya lagu yang isFavorite = 1
        songs = allSongs
            .where((s) => (s['isFavorite'] as int? ?? 0) == 1)
            .toList();
        // Album & playlist tidak ikut
        albums = [];
        playlists = [];
        playlistSongs = [];
      case BackupScope.playlists:
        // Ambil semua playlist + lagu yang ada di dalamnya
        playlists = allPlaylists;
        playlistSongs = allPlaylistSongs;
        final songIds = playlistSongs
            .map((ps) => ps['songId'] as int)
            .toSet();
        songs = allSongs.where((s) => songIds.contains(s['id'])).toList();
        // Album hanya yang dipakai oleh lagu yang ikut
        final albumIds = songs
            .map((s) => s['albumId'] as int?)
            .where((id) => id != null)
            .toSet();
        albums = allAlbums.where((a) => albumIds.contains(a['id'])).toList();
      case BackupScope.albums:
        // Ambil semua album + lagu di album tersebut
        albums = allAlbums;
        final albumIds = albums.map((a) => a['id'] as int).toSet();
        songs = allSongs
            .where((s) => albumIds.contains(s['albumId']))
            .toList();
        playlists = [];
        playlistSongs = [];
    }

    return _buildZip(
      songs: songs,
      albums: albums,
      playlists: playlists,
      playlistSongs: playlistSongs,
      includeLikedCover:
          scope == BackupScope.all || scope == BackupScope.favorites,
      scopeName: scope.name,
      isFullBackup: scope == BackupScope.all,
      metadataOnly: metadataOnly,
    );
  }

  /// Export 1 album spesifik (dengan semua lagu di dalamnya) untuk dishare.
  Future<String> exportAlbumById(int albumId, String albumTitle, {bool metadataOnly = false}) async {
    final db = await _db.db;
    final albumRows = await db.query('albums',
        where: 'id = ?', whereArgs: [albumId], limit: 1);
    if (albumRows.isEmpty) throw 'Album tidak ditemukan';

    final songs =
        await db.query('songs', where: 'albumId = ?', whereArgs: [albumId]);

    final safeName = _safeFileName(albumTitle);
    return _buildZip(
      songs: songs,
      albums: albumRows,
      playlists: const [],
      playlistSongs: const [],
      includeLikedCover: false,
      scopeName: 'album_$safeName',
      isFullBackup: false,
      metadataOnly: metadataOnly,
    );
  }

  /// Export 1 playlist spesifik (dengan semua lagu di dalamnya) untuk dishare.
  Future<String> exportPlaylistById(int playlistId, String playlistName, {bool metadataOnly = false}) async {
    final db = await _db.db;
    final playlistRows = await db.query('playlists',
        where: 'id = ?', whereArgs: [playlistId], limit: 1);
    if (playlistRows.isEmpty) throw 'Playlist tidak ditemukan';

    final playlistSongs = await db.query('playlist_songs',
        where: 'playlistId = ?', whereArgs: [playlistId]);
    final songIds = playlistSongs.map((ps) => ps['songId'] as int).toSet();

    final allSongs = await db.query('songs');
    final songs = allSongs.where((s) => songIds.contains(s['id'])).toList();

    // Ikut sertakan album terkait (kalau lagu punya albumId)
    final albumIds = songs
        .map((s) => s['albumId'] as int?)
        .where((id) => id != null)
        .toSet();
    final allAlbums = await db.query('albums');
    final albums =
        allAlbums.where((a) => albumIds.contains(a['id'])).toList();

    final safeName = _safeFileName(playlistName);
    return _buildZip(
      songs: songs,
      albums: albums,
      playlists: playlistRows,
      playlistSongs: playlistSongs,
      includeLikedCover: false,
      scopeName: 'playlist_$safeName',
      isFullBackup: false,
      metadataOnly: metadataOnly,
    );
  }

  // ── Internal: bangun file ZIP dari kumpulan data ────────────────────────────
  Future<String> _buildZip({
    required List<Map<String, Object?>> songs,
    required List<Map<String, Object?>> albums,
    required List<Map<String, Object?>> playlists,
    required List<Map<String, Object?>> playlistSongs,
    required bool includeLikedCover,
    required String scopeName,
    required bool isFullBackup,
    bool metadataOnly = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final likedCover = prefs.getString(_kLikedCoverKey);

    final data = {
      'version': 4,
      'fullBackup': isFullBackup,
      'scope': scopeName,
      'exportedAt': DateTime.now().toIso8601String(),
      'songs': songs,
      'albums': albums,
      'playlists': playlists,
      'playlist_songs': playlistSongs,
      'liked_cover': (includeLikedCover && likedCover != null)
          ? p.basename(likedCover)
          : null,
    };

    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final fileName = 'lyrion_${scopeName}_$stamp.zip';
    final saveDir = await _backupDir();
    final zipPath = p.join(saveDir.path, fileName);

    final tmpDir = await getTemporaryDirectory();
    final encoder = ZipFileEncoder();
    encoder.create(zipPath);

    final jsonFile = File(p.join(tmpDir.path, 'data.json'));
    await jsonFile.writeAsString(jsonEncode(data));
    await encoder.addFile(jsonFile, 'data.json');

    final added = <String>{};
    Future<void> addMedia(String? path, String category) async {
      if (path == null) return;
      final f = File(path);
      if (!await f.exists()) return;
      final name = p.basename(path);
      final zipEntry = '${_zipFolder(category)}/$name';
      if (added.contains(zipEntry)) return;
      added.add(zipEntry);
      await encoder.addFile(f, zipEntry);
    }

    for (final s in songs) {
      if (!metadataOnly) {
        await addMedia(s['filePath'] as String?, 'audio');
        await addMedia(s['videoPath'] as String?, 'videos');
      }
      await addMedia(s['coverPath'] as String?, 'images');
      await addMedia(s['lrcPath'] as String?, 'lyrics');
    }
    for (final a in albums) {
      await addMedia(a['coverPath'] as String?, 'images');
    }
    for (final pl in playlists) {
      await addMedia(pl['coverPath'] as String?, 'images');
    }
    if (includeLikedCover && likedCover != null) {
      await addMedia(likedCover, 'images');
    }

    await encoder.close();
    await jsonFile.delete();
    return zipPath;
  }

  /// Bersihkan nama untuk dipakai di filename (hapus karakter ilegal).
  String _safeFileName(String name) {
    return name
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .replaceAll(' ', '_')
        .toLowerCase();
  }

  /// Bagikan file backup yang sudah disimpan (panggil setelah exportAndShare)
  Future<void> shareBackupFile(String zipPath) async {
    await Share.shareXFiles(
      [XFile(zipPath)],
      subject: 'Lyrion Backup',
      text: 'Backup Lyrion',
    );
  }

  /// Tentukan folder simpan backup yang user-friendly.
  /// Prioritas: 
  /// 1. /storage/emulated/0/Download/Lyrion (Organized subfolder)
  /// 2. /storage/emulated/0/Download (Root of downloads - bypasses orphaned subdirectory ownership issues on Android 11+)
  /// 3. App-specific sandbox external storage (Fallback)
  Future<Directory> _backupDir() async {
    if (Platform.isAndroid) {
      // 1. Coba folder publik Download/Lyrion
      final pubLyrion = Directory('/storage/emulated/0/Download/Lyrion');
      try {
        if (!await pubLyrion.exists()) await pubLyrion.create(recursive: true);
        final test = File(p.join(pubLyrion.path, '.test'));
        await test.writeAsString('ok');
        await test.delete();
        return pubLyrion;
      } catch (_) {
        // Gagal, lanjut ke fallback berikutnya
      }

      // 2. Coba folder root Download (lebih kompatibel di Android 11+ tanpa isu ownership subfolder)
      final pubDownload = Directory('/storage/emulated/0/Download');
      try {
        if (!await pubDownload.exists()) await pubDownload.create(recursive: true);
        final test = File(p.join(pubDownload.path, '.test'));
        await test.writeAsString('ok');
        await test.delete();
        return pubDownload;
      } catch (_) {
        // Gagal, lanjut ke fallback internal
      }

      // 3. Fallback terakhir ke folder sandboxed aplikasi
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        final backup = Directory(p.join(ext.path, 'Backups'));
        if (!await backup.exists()) await backup.create(recursive: true);
        return backup;
      }
    }
    // iOS / fallback: gunakan documents directory
    final docs = await getApplicationDocumentsDirectory();
    final backup = Directory(p.join(docs.path, 'Backups'));
    if (!await backup.exists()) await backup.create(recursive: true);
    return backup;
  }

  // ── Hasil restore (untuk feedback ke UI) ──────────────────────────────────
  static const _kAudioCat = 'audio';
  static const _kImageCat = 'images';
  static const _kVideoCat = 'videos';
  static const _kLyricsCat = 'lyrics';

  /// Menyalin file yang dipilih dari file picker ke folder temporary aplikasi.
  /// Membantu mengatasi masalah izin baca file pada sistem operasi Android (Scoped Storage).
  Future<String> _copyPickedFileToTemp(PlatformFile file, String tempName) async {
    final tempDir = await getTemporaryDirectory();
    final tempFile = File(p.join(tempDir.path, tempName));
    if (await tempFile.exists()) await tempFile.delete();

    if (file.readStream != null) {
      final sink = tempFile.openWrite();
      await sink.addStream(file.readStream!);
      await sink.close();
    } else if (file.bytes != null) {
      await tempFile.writeAsBytes(file.bytes!);
    } else if (file.path != null) {
      final srcFile = File(file.path!);
      if (await srcFile.exists()) {
        await srcFile.copy(tempFile.path);
      } else {
        throw 'File tidak dapat diakses atau tidak ditemukan. Pastikan aplikasi memiliki izin penyimpanan.';
      }
    } else {
      throw 'File tidak dapat dibaca.';
    }
    return tempFile.path;
  }

  /// Restore dari file ZIP. Otomatis extract & copy semua media.
  /// Return [RestoreResult] berisi jumlah file yang ter-restore per kategori.
  Future<RestoreResult> importFromZipFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withReadStream: true,
    );
    if (result == null || (result.files.single.path == null && result.files.single.readStream == null)) {
      return RestoreResult.cancelled();
    }
    
    final file = result.files.single;
    final originalName = file.name;
    if (!originalName.toLowerCase().endsWith('.zip')) {
      throw 'Pilih file dengan format .zip';
    }

    final String tempZipPath;
    try {
      tempZipPath = await _copyPickedFileToTemp(file, 'restore_temp.zip');
    } catch (e) {
      throw 'Gagal menyalin file backup: $e';
    }

    try {
      final restoreResult = await _restoreFromZipPath(tempZipPath);
      final tempFile = File(tempZipPath);
      if (await tempFile.exists()) await tempFile.delete();
      return restoreResult;
    } catch (e) {
      final tempFile = File(tempZipPath);
      if (await tempFile.exists()) await tempFile.delete();
      rethrow;
    }
  }

  /// Restore dari folder hasil extract ZIP.
  /// User pilih file `data.json` — sibling folder (audio/images/videos/lyrics)
  /// akan dibaca otomatis dari folder yang sama.
  /// (Pakai file picker daripada folder picker karena Android SAF tidak
  /// memberikan path filesystem yang bisa dibaca langsung.)
  Future<RestoreResult> importFromFolder() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
    );
    if (result == null || result.files.single.path == null) {
      return RestoreResult.cancelled();
    }
    final jsonPath = result.files.single.path!;
    final jsonFile = File(jsonPath);
    if (!await jsonFile.exists()) {
      throw 'File data.json tidak bisa dibaca';
    }
    // Validasi nama file
    if (p.basename(jsonPath).toLowerCase() != 'data.json') {
      throw 'Pilih file bernama "data.json" dari folder hasil extract backup';
    }
    return _restoreFromFolder(jsonFile.parent);
  }

  // ── Internal: extract ZIP lalu restore ───────────────────────────────────────
  Future<RestoreResult> _restoreFromZipPath(String zipPath) async {
    final bytes = await File(zipPath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    // Cari data.json (mungkin di root atau dalam subfolder)
    String? jsonContent;
    String basePrefix = '';
    for (final entry in archive) {
      if (entry.isFile && p.basename(entry.name) == 'data.json') {
        jsonContent = utf8.decode(entry.content as List<int>);
        // Catat prefix folder (jika ZIP berasal dari folder yang dibungkus)
        final dirPart = p.dirname(entry.name);
        basePrefix = (dirPart == '.' || dirPart.isEmpty) ? '' : '$dirPart/';
        break;
      }
    }
    if (jsonContent == null) {
      throw 'File data.json tidak ditemukan dalam ZIP';
    }

    final data = jsonDecode(jsonContent) as Map<String, dynamic>;
    final pathMap = <String, String>{};
    final counts = <String, int>{
      _kAudioCat: 0,
      _kImageCat: 0,
      _kVideoCat: 0,
      _kLyricsCat: 0,
    };

    final audioDir = await _subDir(_kAudioCat);
    final imageDir = await _subDir(_kImageCat);
    final videoDir = await _subDir(_kVideoCat);
    final lyricsDir = await _subDir(_kLyricsCat);

    // Tulis setiap entry media ke folder app yang sesuai
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final relName = entry.name.startsWith(basePrefix)
          ? entry.name.substring(basePrefix.length)
          : entry.name;
      if (relName == 'data.json' || p.basename(relName) == 'data.json') {
        continue;
      }

      Directory? dest;
      String? cat;
      if (relName.startsWith('$_kAudioCat/')) {
        dest = audioDir;
        cat = _kAudioCat;
      } else if (relName.startsWith('$_kImageCat/')) {
        dest = imageDir;
        cat = _kImageCat;
      } else if (relName.startsWith('$_kVideoCat/')) {
        dest = videoDir;
        cat = _kVideoCat;
      } else if (relName.startsWith('$_kLyricsCat/')) {
        dest = lyricsDir;
        cat = _kLyricsCat;
      }
      if (dest == null || cat == null) continue;

      final name = p.basename(relName);
      final newPath = p.join(dest.path, name);
      final file = File(newPath);
      await file.writeAsBytes(entry.content as List<int>);
      pathMap[name] = newPath;
      counts[cat] = counts[cat]! + 1;
    }

    await _applyRestoredData(data, pathMap);

    return RestoreResult(
      audioCount: counts[_kAudioCat]!,
      imageCount: counts[_kImageCat]!,
      videoCount: counts[_kVideoCat]!,
      lyricsCount: counts[_kLyricsCat]!,
    );
  }

  // ── Internal: restore dari folder yang sudah ter-extract ─────────────────────
  Future<RestoreResult> _restoreFromFolder(Directory baseDir) async {
    // data.json sudah pasti ada di baseDir (sudah divalidasi caller)
    final jsonFile = File(p.join(baseDir.path, 'data.json'));
    if (!await jsonFile.exists()) {
      throw 'File data.json tidak ditemukan di ${baseDir.path}';
    }

    final data =
        jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;

    final pathMap = <String, String>{};
    final counts = <String, int>{
      _kAudioCat: 0,
      _kImageCat: 0,
      _kVideoCat: 0,
      _kLyricsCat: 0,
    };

    Future<void> copyFromSubfolder(String cat) async {
      final src = Directory(p.join(baseDir.path, cat));
      if (!await src.exists()) return;
      final dest = await _subDir(cat);
      await for (final entity in src.list()) {
        if (entity is File) {
          final name = p.basename(entity.path);
          final newPath = p.join(dest.path, name);
          await entity.copy(newPath);
          pathMap[name] = newPath;
          counts[cat] = counts[cat]! + 1;
        }
      }
    }

    await copyFromSubfolder(_kAudioCat);
    await copyFromSubfolder(_kImageCat);
    await copyFromSubfolder(_kVideoCat);
    await copyFromSubfolder(_kLyricsCat);

    await _applyRestoredData(data, pathMap);

    return RestoreResult(
      audioCount: counts[_kAudioCat]!,
      imageCount: counts[_kImageCat]!,
      videoCount: counts[_kVideoCat]!,
      lyricsCount: counts[_kLyricsCat]!,
    );
  }

  // ── Inti: tulis ulang database & SharedPreferences dengan path baru ────────
  Future<void> _applyRestoredData(
      Map<String, dynamic> data, Map<String, String> pathMap) async {
    // Remap path lama → path baru (cocokkan by basename)
    String? remap(dynamic oldPath) {
      if (oldPath == null) return null;
      final name = p.basename(oldPath as String);
      return pathMap[name] ?? oldPath;
    }

    // Cek apakah ini full backup atau partial
    // Partial backup → merge (tambah, jangan hapus). Full → replace.
    final isFullBackup = data['fullBackup'] == true;

    final db = await _db.db;
    await db.transaction((txn) async {
      if (isFullBackup) {
        await txn.delete('playlist_songs');
        await txn.delete('songs');
        await txn.delete('albums');
        await txn.delete('playlists');
      }

      // Helper: insert dengan ConflictAlgorithm.replace agar duplikat ID tidak error
      for (final row in (data['albums'] as List? ?? [])) {
        final m = Map<String, dynamic>.from(row);
        m['coverPath'] = remap(m['coverPath']);
        await txn.insert('albums', m,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final row in (data['songs'] as List? ?? [])) {
        final m = Map<String, dynamic>.from(row);
        final oldFilePath = m['filePath'] as String?;
        final remappedFilePath = remap(oldFilePath);
        final youtubeId = m['youtubeId'] as String?;

        if (oldFilePath != null && !oldFilePath.startsWith('http') && !oldFilePath.startsWith('youtube:')) {
          final filename = p.basename(oldFilePath);
          if (!pathMap.containsKey(filename)) {
            // File audio fisik tidak ditemukan (restore ringan).
            // Konversi ke mode streaming jika youtubeId tersedia.
            if (youtubeId != null && youtubeId.isNotEmpty) {
              m['filePath'] = 'youtube:$youtubeId';
              m['videoPath'] = 'youtube:$youtubeId';
            } else {
              m['filePath'] = remappedFilePath;
              m['videoPath'] = remap(m['videoPath']);
            }
          } else {
            m['filePath'] = remappedFilePath;
            m['videoPath'] = remap(m['videoPath']);
          }
        } else {
          m['filePath'] = remappedFilePath;
          m['videoPath'] = remap(m['videoPath']);
        }

        m['coverPath'] = remap(m['coverPath']);
        m['lrcPath'] = remap(m['lrcPath']);
        await txn.insert('songs', m,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final row in (data['playlists'] as List? ?? [])) {
        final m = Map<String, dynamic>.from(row);
        m['coverPath'] = remap(m['coverPath']);
        await txn.insert('playlists', m,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final row in (data['playlist_songs'] as List? ?? [])) {
        await txn.insert('playlist_songs', Map<String, dynamic>.from(row),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });

    // Liked cover hanya di-update kalau backup ini berisi info itu
    final prefs = await SharedPreferences.getInstance();
    final likedCoverName = data['liked_cover'] as String?;
    if (likedCoverName != null && pathMap.containsKey(likedCoverName)) {
      await prefs.setString(_kLikedCoverKey, pathMap[likedCoverName]!);
    } else if (isFullBackup) {
      // Hanya hapus liked cover jika full backup (tidak ingin hapus saat partial)
      await prefs.remove(_kLikedCoverKey);
    }
  }
}

/// Cakupan backup yang akan diekspor.
enum BackupScope {
  all('Backup Semua', 'Semua lagu, playlist, album & favorit'),
  favorites('Lagu Favorit', 'Hanya lagu yang ditandai favorit'),
  playlists('Playlist', 'Semua playlist & lagu di dalamnya'),
  albums('Album', 'Semua album & lagu di dalamnya');

  final String label;
  final String description;
  const BackupScope(this.label, this.description);
}

/// Hasil restore — untuk feedback ke user
class RestoreResult {
  final bool cancelled;
  final int audioCount;
  final int imageCount;
  final int videoCount;
  final int lyricsCount;

  const RestoreResult({
    this.cancelled = false,
    this.audioCount = 0,
    this.imageCount = 0,
    this.videoCount = 0,
    this.lyricsCount = 0,
  });

  factory RestoreResult.cancelled() => const RestoreResult(cancelled: true);

  int get totalMediaFiles =>
      audioCount + imageCount + videoCount + lyricsCount;

  String get summary =>
      '$audioCount lagu, $imageCount cover, $videoCount video, $lyricsCount lirik';
}
