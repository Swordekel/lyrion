import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/db_helper.dart';
import '../models/song.dart';
import '../models/playlist.dart';
import '../models/album.dart';
import '../services/file_service.dart';

class LibraryProvider extends ChangeNotifier {
  final _db = DbHelper();

  static const _kLikedCoverKey = 'liked_songs_cover';
  static const _kRecentlyAddedCoverKey = 'smart_recently_added_cover';
  static const _kMostPlayedCoverKey = 'smart_most_played_cover';
  static const _kRecentlyPlayedCoverKey = 'smart_recently_played_cover';

  List<Song> _songs = [];
  List<Playlist> _playlists = [];
  List<Album> _albums = [];
  List<Song> _searchResults = [];
  bool _isLoading = false;
  String? _likedCoverPath; // cover custom untuk Lagu Favorit
  String? _recentlyAddedCoverPath;
  String? _mostPlayedCoverPath;
  String? _recentlyPlayedCoverPath;

  List<Song> get songs => _songs;
  List<Playlist> get playlists => _playlists;
  List<Album> get albums => _albums;
  List<Song> get searchResults => _searchResults;
  bool get isLoading => _isLoading;
  String? get likedCoverPath => _likedCoverPath;
  String? get recentlyAddedCoverPath => _recentlyAddedCoverPath;
  String? get mostPlayedCoverPath => _mostPlayedCoverPath;
  String? get recentlyPlayedCoverPath => _recentlyPlayedCoverPath;

  List<Playlist> get allPlaylistsWithSmart {
    final smart = [
      Playlist(
        id: -1,
        name: 'Recently Added',
        description: 'Lagu yang baru saja ditambahkan ke perpustakaan',
        coverPath: _recentlyAddedCoverPath,
        createdAt: DateTime.now(),
      ),
      Playlist(
        id: -2,
        name: 'Most Played',
        description: 'Lagu yang paling sering kamu putar',
        coverPath: _mostPlayedCoverPath,
        createdAt: DateTime.now(),
      ),
      Playlist(
        id: -3,
        name: 'Recently Played',
        description: 'Lagu yang baru saja kamu putar',
        coverPath: _recentlyPlayedCoverPath,
        createdAt: DateTime.now(),
      ),
    ];
    return [...smart, ..._playlists];
  }

  Future<void> loadAll() async {
    _isLoading = true;
    notifyListeners();
    try {
      _songs = await _db.getAllSongs();
      _playlists = await _db.getAllPlaylists();
      _albums = await _db.getAllAlbums();
      // Muat cover kustom
      final prefs = await SharedPreferences.getInstance();
      _likedCoverPath = prefs.getString(_kLikedCoverKey);
      _recentlyAddedCoverPath = prefs.getString(_kRecentlyAddedCoverKey);
      _mostPlayedCoverPath = prefs.getString(_kMostPlayedCoverKey);
      _recentlyPlayedCoverPath = prefs.getString(_kRecentlyPlayedCoverKey);
    } catch (e) {
      debugPrint('Error loading library: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Set / hapus cover custom untuk Lagu Favorit.
  /// Kirim null untuk menghapus (kembali ke cover otomatis).
  Future<void> setLikedCover(String? path) async {
    _likedCoverPath = path;
    final prefs = await SharedPreferences.getInstance();
    if (path == null) {
      await prefs.remove(_kLikedCoverKey);
    } else {
      await prefs.setString(_kLikedCoverKey, path);
    }
    notifyListeners();
  }

  /// Set / hapus cover kustom untuk Smart Playlists.
  /// Kirim null untuk menghapus (kembali ke gradien bawaan).
  Future<void> setSmartPlaylistCover(int smartId, String? path) async {
    final prefs = await SharedPreferences.getInstance();
    final String key;
    if (smartId == -1) {
      _recentlyAddedCoverPath = path;
      key = _kRecentlyAddedCoverKey;
    } else if (smartId == -2) {
      _mostPlayedCoverPath = path;
      key = _kMostPlayedCoverKey;
    } else if (smartId == -3) {
      _recentlyPlayedCoverPath = path;
      key = _kRecentlyPlayedCoverKey;
    } else {
      return;
    }

    if (path == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, path);
    }
    notifyListeners();
  }

  // ── Songs ──────────────────────────────────────────────────────────────────

  Future<Song> addSong(Song song) async {
    final id = await _db.insertSong(song);
    final saved = song.copyWith(id: id);
    _songs.insert(0, saved);
    notifyListeners();
    return saved;
  }

  Future<void> updateSong(Song song) async {
    await _db.updateSong(song);
    final idx = _songs.indexWhere((s) => s.id == song.id);
    if (idx != -1) {
      _songs[idx] = song;
      notifyListeners();
    }
  }

  /// Scan semua lagu local (bukan youtube:/http) yang file fisiknya hilang.
  Future<List<Song>> findMissingSongs() async {
    final fs = FileService();
    final missing = <Song>[];
    for (final s in _songs) {
      if (s.filePath.startsWith('youtube:') || s.filePath.startsWith('http')) {
        continue;
      }
      final resolved = await fs.resolvePath(s.filePath);
      if (resolved == null) missing.add(s);
    }
    return missing;
  }

  /// Hapus lagu-lagu yang file fisiknya hilang. Mengembalikan jumlah yang dihapus.
  Future<int> cleanMissingSongs(List<Song> missing) async {
    int count = 0;
    for (final s in missing) {
      if (s.id == null) continue;
      await _db.deleteSong(s.id!);
      _songs.removeWhere((x) => x.id == s.id);
      count++;
    }
    if (count > 0) notifyListeners();
    return count;
  }

  Future<void> deleteSong(int id) async {
    await _db.deleteSong(id);
    _songs.removeWhere((s) => s.id == id);
    notifyListeners();
  }

  Future<void> toggleFavorite(Song song) async {
    final updated = song.copyWith(isFavorite: !song.isFavorite);
    await _db.toggleFavorite(song.id!, updated.isFavorite);
    final idx = _songs.indexWhere((s) => s.id == song.id);
    if (idx != -1) {
      _songs[idx] = updated;
      notifyListeners();
    }
  }

  List<Song> get favoriteSongs => _songs.where((s) => s.isFavorite).toList();

  Future<void> search(String query) async {
    if (query.trim().isEmpty) {
      _searchResults = [];
      notifyListeners();
      return;
    }
    _searchResults = await _db.searchSongs(query);
    notifyListeners();
  }

  // ── Recently Played & Statistik ─────────────────────────────────────────────

  Future<List<Song>> getRecentlyPlayed({int limit = 20}) =>
      _db.getRecentlyPlayed(limit: limit);

  Future<List<Song>> getMostPlayed({int limit = 20}) =>
      _db.getMostPlayed(limit: limit);

  Future<int> getTotalPlays() => _db.getTotalPlays();

  // ── Playlists ──────────────────────────────────────────────────────────────

  Future<void> reorderPlaylistSongs(int playlistId, List<int> songIdsInOrder) =>
      _db.reorderPlaylistSongs(playlistId, songIdsInOrder);

  Future<Playlist> createPlaylist(String name, {String? description, String? coverPath}) async {
    final playlist = Playlist(
      name: name,
      description: description,
      coverPath: coverPath,
      createdAt: DateTime.now(),
    );
    final id = await _db.insertPlaylist(playlist);
    final saved = playlist.copyWith(id: id);
    _playlists.insert(0, saved);
    notifyListeners();
    return saved;
  }

  Future<void> updatePlaylist(Playlist playlist) async {
    await _db.updatePlaylist(playlist);
    final idx = _playlists.indexWhere((p) => p.id == playlist.id);
    if (idx != -1) {
      _playlists[idx] = playlist;
      notifyListeners();
    }
  }

  Future<void> deletePlaylist(int id) async {
    await _db.deletePlaylist(id);
    _playlists.removeWhere((p) => p.id == id);
    notifyListeners();
  }

  Future<List<Song>> getPlaylistSongs(int playlistId) => _db.getSongsForPlaylist(playlistId);

  Future<void> addSongToPlaylist(int playlistId, int songId) async {
    final existing = await _db.getSongsForPlaylist(playlistId);
    await _db.addSongToPlaylist(playlistId, songId, existing.length);
  }

  Future<void> removeSongFromPlaylist(int playlistId, int songId) async {
    await _db.removeSongFromPlaylist(playlistId, songId);
  }

  // ── Albums ─────────────────────────────────────────────────────────────────

  Future<Album> createAlbum(String title, String artist, {String? coverPath, int? year}) async {
    final album = Album(
      title: title,
      artist: artist,
      coverPath: coverPath,
      year: year,
      createdAt: DateTime.now(),
    );
    final id = await _db.insertAlbum(album);
    final saved = album.copyWith(id: id);
    _albums.add(saved);
    notifyListeners();
    return saved;
  }

  Future<void> updateAlbum(Album album) async {
    await _db.updateAlbum(album);
    final idx = _albums.indexWhere((a) => a.id == album.id);
    if (idx != -1) {
      _albums[idx] = album;
      notifyListeners();
    }
  }

  Future<void> deleteAlbum(int id) async {
    await _db.deleteAlbum(id);
    _albums.removeWhere((a) => a.id == id);
    notifyListeners();
  }

  Future<List<Song>> getAlbumSongs(int albumId) => _db.getSongsForAlbum(albumId);

  /// Mencari dan mengunduh lirik secara online, menyimpannya ke storage lokal,
  /// dan mengupdate lrcPath di database serta list lagu internal.
  Future<Song?> downloadAndSaveLyrics(Song song) async {
    final fileService = FileService();
    final syncedLyrics = await fileService.downloadLyricsOnline(
      song.artist,
      song.title,
      song.duration ~/ 1000,
    );
    if (syncedLyrics == null) return null;

    final lrcPath = await fileService.saveLrc(song.id!.toString(), syncedLyrics);
    final updated = song.copyWith(lrcPath: lrcPath);
    await updateSong(updated);
    return updated;
  }

  /// Mengimpor lagu yang diunduh secara online ke database lokal
  /// dan secara otomatis mencari lirik online untuk lagu tersebut.
  Future<Song> importDownloadedSong({
    required String title,
    required String artist,
    required String filePath,
    required String? coverPath,
    required Duration duration,
    String? videoPath,
    String? youtubeId,
  }) async {
    final song = Song(
      title: title,
      artist: artist,
      album: 'Downloaded',
      filePath: filePath,
      coverPath: coverPath,
      videoPath: videoPath,
      duration: duration.inMilliseconds,
      addedAt: DateTime.now(),
      videoSync: true,
      youtubeId: youtubeId,
    );

    // 1. Simpan ke database
    final songId = await _db.insertSong(song);
    final savedSong = song.copyWith(id: songId);

    // 2. Muat ulang daftar lagu lokal agar UI terupdate
    await loadAll();

    // 3. Coba unduh lirik secara otomatis di latar belakang
    downloadAndSaveLyrics(savedSong);

    return savedSong;
  }

  /// Mengimpor lagu streaming dari YouTube ke database lokal
  /// dan secara otomatis mencari lirik online untuk lagu tersebut.
  Future<Song> importStreamingSong({
    required String title,
    required String artist,
    required String videoId,
    required String? coverUrl,
    required Duration duration,
  }) async {
    final song = Song(
      title: title,
      artist: artist,
      album: 'YouTube Stream',
      filePath: 'youtube:$videoId',
      coverPath: coverUrl,
      videoPath: 'youtube:$videoId',
      duration: duration.inMilliseconds,
      addedAt: DateTime.now(),
      videoSync: true,
      youtubeId: videoId,
    );

    // 1. Simpan ke database
    final songId = await _db.insertSong(song);
    final savedSong = song.copyWith(id: songId);

    // 2. Muat ulang daftar lagu lokal agar UI terupdate
    await loadAll();

    // 3. Coba unduh lirik secara otomatis di latar belakang
    downloadAndSaveLyrics(savedSong);

    return savedSong;
  }

  /// Mengimpor daftar lagu dari data teks sharing (mis. dari ShareService).
  /// Dapat mengasosiasikan lagu-lagu tersebut ke playlistId atau albumId tertentu.
  Future<void> importSongsFromText(
    List<dynamic> songDataList, {
    int? playlistId,
    int? albumId,
  }) async {
    for (final item in songDataList) {
      final data = Map<String, dynamic>.from(item as Map);
      final title = data['title'] as String? ?? 'Unknown Title';
      final artist = data['artist'] as String? ?? 'Unknown Artist';
      final albumName = data['album'] as String? ?? 'YouTube Stream';
      final filePath = data['filePath'] as String? ?? '';
      final coverPath = data['coverPath'] as String?;
      final videoPath = data['videoPath'] as String?;
      final duration = data['duration'] as int? ?? 0;
      final youtubeId = data['youtubeId'] as String?;
      final lrc = data['lrc'] as String?; // isi lirik yang ikut dibagikan (opsional)

      // Cek apakah lagu dengan filePath atau youtubeId yang sama sudah ada di library
      Song? existing;
      if (youtubeId != null && youtubeId.isNotEmpty) {
        existing = _songs.cast<Song?>().firstWhere(
              (s) => s?.youtubeId == youtubeId || s?.filePath == 'youtube:$youtubeId',
              orElse: () => null,
            );
      } else if (filePath.isNotEmpty) {
        existing = _songs.cast<Song?>().firstWhere(
              (s) => s?.filePath == filePath,
              orElse: () => null,
            );
      }

      int finalSongId;
      Song baseSong;
      if (existing != null) {
        finalSongId = existing.id!;
        baseSong = existing;
      } else {
        // Buat lagu baru
        final song = Song(
          title: title,
          artist: artist,
          album: albumName,
          filePath: filePath.isNotEmpty ? filePath : (youtubeId != null ? 'youtube:$youtubeId' : ''),
          coverPath: coverPath,
          videoPath: videoPath ?? (youtubeId != null ? 'youtube:$youtubeId' : null),
          duration: duration,
          albumId: albumId,
          addedAt: DateTime.now(),
          videoSync: true,
          youtubeId: youtubeId,
        );
        finalSongId = await _db.insertSong(song);
        baseSong = song.copyWith(id: finalSongId);
      }

      // Pulihkan lirik bila lagu belum punya — berlaku untuk lagu BARU maupun
      // lagu yang SUDAH ADA tapi belum berlirik. Tidak pernah menimpa lirik
      // yang sudah ada (mis. hasil edit manual user).
      if (baseSong.lrcPath == null) {
        try {
          final fileService = FileService();
          String? lrcContent = lrc?.trim(); // lirik bawaan dari kontribusi
          // Fallback unduh LRCLIB hanya untuk lagu BARU, agar impor playlist
          // besar tidak terlalu lama (lirik bawaan dipakai untuk keduanya).
          if ((lrcContent == null || lrcContent.isEmpty) && existing == null) {
            lrcContent = await fileService.downloadLyricsOnline(
                artist, title, duration ~/ 1000);
          }
          if (lrcContent != null && lrcContent.trim().isNotEmpty) {
            final lrcPath =
                await fileService.saveLrc(finalSongId.toString(), lrcContent);
            await _db.updateSong(baseSong.copyWith(lrcPath: lrcPath));
          }
        } catch (e) {
          debugPrint('Import lirik gagal untuk "$title": $e');
        }
      }

      // Hubungkan ke playlist jika ada playlistId
      if (playlistId != null) {
        final existingInPlaylist = await _db.getSongsForPlaylist(playlistId);
        if (!existingInPlaylist.any((s) => s.id == finalSongId)) {
          await _db.addSongToPlaylist(playlistId, finalSongId, existingInPlaylist.length);
        }
      }
    }
    // Muat ulang library agar UI terupdate
    await loadAll();
  }
}
