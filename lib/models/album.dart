class Album {
  final int? id;
  final String title;
  final String artist;
  final String? coverPath;
  final int? year;
  final DateTime createdAt;

  const Album({
    this.id,
    required this.title,
    required this.artist,
    this.coverPath,
    this.year,
    required this.createdAt,
  });

  Album copyWith({
    int? id,
    String? title,
    String? artist,
    String? coverPath,
    int? year,
    DateTime? createdAt,
  }) =>
      Album(
        id: id ?? this.id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        coverPath: coverPath ?? this.coverPath,
        year: year ?? this.year,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'artist': artist,
        'coverPath': coverPath,
        'year': year,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Album.fromMap(Map<String, dynamic> map) => Album(
        id: map['id'] as int?,
        title: map['title'] as String,
        artist: map['artist'] as String,
        coverPath: map['coverPath'] as String?,
        year: map['year'] as int?,
        createdAt: DateTime.parse(map['createdAt'] as String),
      );
}
