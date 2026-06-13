import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/song.dart';
import '../models/playlist.dart';
import '../models/album.dart';

class DbHelper {
  static final DbHelper _instance = DbHelper._();
  factory DbHelper() => _instance;
  DbHelper._();

  Database? _db;

  Future<Database> get db async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final path = join(await getDatabasesPath(), 'lyrion_music.db');
    return openDatabase(
      path,
      version: 5,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      try {
        await db.execute('ALTER TABLE songs ADD COLUMN isFavorite INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
    }
    if (oldVersion < 3) {
      try {
        await db.execute('ALTER TABLE songs ADD COLUMN videoSync INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
    }
    if (oldVersion < 4) {
      try {
        await db.execute('ALTER TABLE songs ADD COLUMN playCount INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE songs ADD COLUMN lastPlayedAt TEXT');
      } catch (_) {}
    }
    if (oldVersion < 5) {
      try {
        await db.execute('ALTER TABLE songs ADD COLUMN youtubeId TEXT');
      } catch (_) {}
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE albums (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        coverPath TEXT,
        year INTEGER,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE songs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        album TEXT NOT NULL,
        filePath TEXT NOT NULL,
        coverPath TEXT,
        videoPath TEXT,
        lrcPath TEXT,
        duration INTEGER NOT NULL,
        albumId INTEGER,
        addedAt TEXT NOT NULL,
        isFavorite INTEGER NOT NULL DEFAULT 0,
        videoSync INTEGER NOT NULL DEFAULT 0,
        playCount INTEGER NOT NULL DEFAULT 0,
        lastPlayedAt TEXT,
        youtubeId TEXT,
        FOREIGN KEY (albumId) REFERENCES albums(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playlists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT,
        coverPath TEXT,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playlist_songs (
        playlistId INTEGER NOT NULL,
        songId INTEGER NOT NULL,
        position INTEGER NOT NULL,
        PRIMARY KEY (playlistId, songId),
        FOREIGN KEY (playlistId) REFERENCES playlists(id) ON DELETE CASCADE,
        FOREIGN KEY (songId) REFERENCES songs(id) ON DELETE CASCADE
      )
    ''');
  }

  // ── Songs ──────────────────────────────────────────────────────────────────

  Future<int> insertSong(Song song) async {
    final d = await db;
    return d.insert('songs', song.toMap()..remove('id'));
  }

  Future<List<Song>> getAllSongs() async {
    final d = await db;
    final rows = await d.query('songs', orderBy: 'addedAt DESC');
    return rows.map(Song.fromMap).toList();
  }

  Future<Song?> getSong(int id) async {
    final d = await db;
    final rows = await d.query('songs', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Song.fromMap(rows.first);
  }

  Future<int> updateSong(Song song) async {
    final d = await db;
    return d.update('songs', song.toMap(), where: 'id = ?', whereArgs: [song.id]);
  }

  Future<int> deleteSong(int id) async {
    final d = await db;
    return d.delete('songs', where: 'id = ?', whereArgs: [id]);
  }

  // Catat lagu diputar: +1 playCount, update lastPlayedAt
  Future<void> recordPlay(int id) async {
    final d = await db;
    await d.rawUpdate(
      'UPDATE songs SET playCount = playCount + 1, lastPlayedAt = ? WHERE id = ?',
      [DateTime.now().toIso8601String(), id],
    );
  }

  // Lagu yang baru diputar (punya lastPlayedAt)
  Future<List<Song>> getRecentlyPlayed({int limit = 20}) async {
    final d = await db;
    final rows = await d.query('songs',
        where: 'lastPlayedAt IS NOT NULL',
        orderBy: 'lastPlayedAt DESC',
        limit: limit);
    return rows.map(Song.fromMap).toList();
  }

  // Lagu paling sering diputar
  Future<List<Song>> getMostPlayed({int limit = 20}) async {
    final d = await db;
    final rows = await d.query('songs',
        where: 'playCount > 0', orderBy: 'playCount DESC', limit: limit);
    return rows.map(Song.fromMap).toList();
  }

  // Total semua play count
  Future<int> getTotalPlays() async {
    final d = await db;
    final result =
        await d.rawQuery('SELECT SUM(playCount) as total FROM songs');
    return (result.first['total'] as int?) ?? 0;
  }

  Future<int> toggleFavorite(int id, bool value) async {
    final d = await db;
    return d.update('songs', {'isFavorite': value ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Song>> getFavoriteSongs() async {
    final d = await db;
    final rows = await d.query('songs',
        where: 'isFavorite = 1', orderBy: 'addedAt DESC');
    return rows.map(Song.fromMap).toList();
  }

  Future<List<Song>> searchSongs(String query) async {
    final d = await db;
    final q = '%$query%';
    final rows = await d.query(
      'songs',
      where: 'title LIKE ? OR artist LIKE ? OR album LIKE ?',
      whereArgs: [q, q, q],
    );
    return rows.map(Song.fromMap).toList();
  }

  // ── Albums ─────────────────────────────────────────────────────────────────

  Future<int> insertAlbum(Album album) async {
    final d = await db;
    return d.insert('albums', album.toMap()..remove('id'));
  }

  Future<List<Album>> getAllAlbums() async {
    final d = await db;
    final rows = await d.query('albums', orderBy: 'title ASC');
    return rows.map(Album.fromMap).toList();
  }

  Future<int> updateAlbum(Album album) async {
    final d = await db;
    return d.update('albums', album.toMap(), where: 'id = ?', whereArgs: [album.id]);
  }

  Future<int> deleteAlbum(int id) async {
    final d = await db;
    return d.delete('albums', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Song>> getSongsForAlbum(int albumId) async {
    final d = await db;
    final rows = await d.query('songs', where: 'albumId = ?', whereArgs: [albumId]);
    return rows.map(Song.fromMap).toList();
  }

  // ── Playlists ──────────────────────────────────────────────────────────────

  Future<int> insertPlaylist(Playlist playlist) async {
    final d = await db;
    return d.insert('playlists', playlist.toMap()..remove('id'));
  }

  Future<List<Playlist>> getAllPlaylists() async {
    final d = await db;
    final rows = await d.query('playlists', orderBy: 'createdAt DESC');
    return rows.map(Playlist.fromMap).toList();
  }

  Future<int> updatePlaylist(Playlist playlist) async {
    final d = await db;
    return d.update('playlists', playlist.toMap(), where: 'id = ?', whereArgs: [playlist.id]);
  }

  Future<int> deletePlaylist(int id) async {
    final d = await db;
    await d.delete('playlist_songs', where: 'playlistId = ?', whereArgs: [id]);
    return d.delete('playlists', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> addSongToPlaylist(int playlistId, int songId, int position) async {
    final d = await db;
    await d.insert(
      'playlist_songs',
      {'playlistId': playlistId, 'songId': songId, 'position': position},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Simpan urutan baru lagu di playlist setelah drag-reorder
  Future<void> reorderPlaylistSongs(int playlistId, List<int> songIdsInOrder) async {
    final d = await db;
    final batch = d.batch();
    for (int i = 0; i < songIdsInOrder.length; i++) {
      batch.update(
        'playlist_songs',
        {'position': i},
        where: 'playlistId = ? AND songId = ?',
        whereArgs: [playlistId, songIdsInOrder[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> removeSongFromPlaylist(int playlistId, int songId) async {
    final d = await db;
    await d.delete(
      'playlist_songs',
      where: 'playlistId = ? AND songId = ?',
      whereArgs: [playlistId, songId],
    );
  }

  Future<List<Song>> getSongsForPlaylist(int playlistId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT s.* FROM songs s
      INNER JOIN playlist_songs ps ON s.id = ps.songId
      WHERE ps.playlistId = ?
      ORDER BY ps.position ASC
    ''', [playlistId]);
    return rows.map(Song.fromMap).toList();
  }
}
