class Song {
  final int? id;
  final String title;
  final String artist;
  final String album;
  final String filePath;
  final String? coverPath;
  final String? videoPath;
  final String? lrcPath;
  final int duration;
  final int? albumId;
  final DateTime addedAt;
  final bool isFavorite;
  final bool videoSync; // true = video ikuti posisi lagu, false = loop normal
  final int playCount;
  final DateTime? lastPlayedAt;
  final String? youtubeId;

  const Song({
    this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.filePath,
    this.coverPath,
    this.videoPath,
    this.lrcPath,
    required this.duration,
    this.albumId,
    required this.addedAt,
    this.isFavorite = false,
    this.videoSync = false,
    this.playCount = 0,
    this.lastPlayedAt,
    this.youtubeId,
  });

  Song copyWith({
    int? id,
    String? title,
    String? artist,
    String? album,
    String? filePath,
    Object? coverPath = _sentinel,
    Object? videoPath = _sentinel,
    Object? lrcPath = _sentinel,
    int? duration,
    Object? albumId = _sentinel,
    DateTime? addedAt,
    bool? isFavorite,
    bool? videoSync,
    int? playCount,
    Object? lastPlayedAt = _sentinel,
    Object? youtubeId = _sentinel,
  }) =>
      Song(
        id: id ?? this.id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        filePath: filePath ?? this.filePath,
        coverPath: coverPath == _sentinel ? this.coverPath : coverPath as String?,
        videoPath: videoPath == _sentinel ? this.videoPath : videoPath as String?,
        lrcPath: lrcPath == _sentinel ? this.lrcPath : lrcPath as String?,
        duration: duration ?? this.duration,
        albumId: albumId == _sentinel ? this.albumId : albumId as int?,
        addedAt: addedAt ?? this.addedAt,
        isFavorite: isFavorite ?? this.isFavorite,
        videoSync: videoSync ?? this.videoSync,
        playCount: playCount ?? this.playCount,
        lastPlayedAt: lastPlayedAt == _sentinel
            ? this.lastPlayedAt
            : lastPlayedAt as DateTime?,
        youtubeId: youtubeId == _sentinel ? this.youtubeId : youtubeId as String?,
      );

  static const Object _sentinel = Object();

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'filePath': filePath,
        'coverPath': coverPath,
        'videoPath': videoPath,
        'lrcPath': lrcPath,
        'duration': duration,
        'albumId': albumId,
        'addedAt': addedAt.toIso8601String(),
        'isFavorite': isFavorite ? 1 : 0,
        'videoSync': videoSync ? 1 : 0,
        'playCount': playCount,
        'lastPlayedAt': lastPlayedAt?.toIso8601String(),
        'youtubeId': youtubeId,
      };

  factory Song.fromMap(Map<String, dynamic> map) => Song(
        id: map['id'] as int?,
        title: map['title'] as String,
        artist: map['artist'] as String,
        album: map['album'] as String,
        filePath: map['filePath'] as String,
        coverPath: map['coverPath'] as String?,
        videoPath: map['videoPath'] as String?,
        lrcPath: map['lrcPath'] as String?,
        duration: map['duration'] as int,
        albumId: map['albumId'] as int?,
        addedAt: DateTime.parse(map['addedAt'] as String),
        isFavorite: (map['isFavorite'] as int? ?? 0) == 1,
        videoSync: (map['videoSync'] as int? ?? 0) == 1,
        playCount: map['playCount'] as int? ?? 0,
        lastPlayedAt: map['lastPlayedAt'] != null
            ? DateTime.parse(map['lastPlayedAt'] as String)
            : null,
        youtubeId: map['youtubeId'] as String?,
      );

  String get durationFormatted {
    final m = Duration(milliseconds: duration);
    final mins = m.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = m.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }
}
