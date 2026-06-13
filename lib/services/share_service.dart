import 'dart:convert';
import '../database/db_helper.dart';

class ShareService {
  static final ShareService _instance = ShareService._();
  factory ShareService() => _instance;
  ShareService._();

  final _db = DbHelper();

  /// Menghasilkan token teks sharing dari Playlist spesifik.
  Future<String?> generatePlaylistShareToken(int playlistId) async {
    try {
      final db = await _db.db;
      final plRows = await db.query('playlists', where: 'id = ?', whereArgs: [playlistId], limit: 1);
      if (plRows.isEmpty) return null;

      final playlist = plRows.first;
      final songs = await _db.getSongsForPlaylist(playlistId);

      final songDataList = songs.map((s) => {
        'title': s.title,
        'artist': s.artist,
        'album': s.album,
        'filePath': s.filePath.startsWith('youtube:') ? s.filePath : (s.youtubeId != null ? 'youtube:${s.youtubeId}' : ''),
        'coverPath': s.coverPath != null && s.coverPath!.startsWith('http') ? s.coverPath : null,
        'videoPath': s.videoPath != null && s.videoPath!.startsWith('youtube:') ? s.videoPath : (s.youtubeId != null ? 'youtube:${s.youtubeId}' : null),
        'duration': s.duration,
        'youtubeId': s.youtubeId,
      }).toList();

      final payload = {
        'type': 'playlist',
        'name': playlist['name'],
        'description': playlist['description'],
        'songs': songDataList,
      };

      final jsonStr = jsonEncode(payload);
      final bytes = utf8.encode(jsonStr);
      final base64Str = base64Encode(bytes);

      return 'VIBE_PLAYLIST_$base64Str';
    } catch (e) {
      return null;
    }
  }

  /// Menghasilkan token teks sharing dari Album spesifik.
  Future<String?> generateAlbumShareToken(int albumId) async {
    try {
      final db = await _db.db;
      final alRows = await db.query('albums', where: 'id = ?', whereArgs: [albumId], limit: 1);
      if (alRows.isEmpty) return null;

      final album = alRows.first;
      final songs = await _db.getSongsForAlbum(albumId);

      final songDataList = songs.map((s) => {
        'title': s.title,
        'artist': s.artist,
        'album': s.album,
        'filePath': s.filePath.startsWith('youtube:') ? s.filePath : (s.youtubeId != null ? 'youtube:${s.youtubeId}' : ''),
        'coverPath': s.coverPath != null && s.coverPath!.startsWith('http') ? s.coverPath : null,
        'videoPath': s.videoPath != null && s.videoPath!.startsWith('youtube:') ? s.videoPath : (s.youtubeId != null ? 'youtube:${s.youtubeId}' : null),
        'duration': s.duration,
        'youtubeId': s.youtubeId,
      }).toList();

      final payload = {
        'type': 'album',
        'title': album['title'],
        'artist': album['artist'],
        'year': album['year'],
        'songs': songDataList,
      };

      final jsonStr = jsonEncode(payload);
      final bytes = utf8.encode(jsonStr);
      final base64Str = base64Encode(bytes);

      return 'VIBE_ALBUM_$base64Str';
    } catch (e) {
      return null;
    }
  }

  /// Melakukan parse terhadap share token.
  /// Mengmengembalikan data Map berisi info impor jika valid.
  Map<String, dynamic>? parseShareToken(String token) {
    try {
      final String base64Str;
      final String type;
      if (token.startsWith('VIBE_PLAYLIST_')) {
        base64Str = token.substring('VIBE_PLAYLIST_'.length);
        type = 'playlist';
      } else if (token.startsWith('VIBE_ALBUM_')) {
        base64Str = token.substring('VIBE_ALBUM_'.length);
        type = 'album';
      } else {
        return null;
      }

      final bytes = base64Decode(base64Str.trim());
      final jsonStr = utf8.decode(bytes);
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      data['shareType'] = type;
      return data;
    } catch (e) {
      return null;
    }
  }
}
