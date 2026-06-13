class Playlist {
  final int? id;
  final String name;
  final String? description;
  final String? coverPath;
  final DateTime createdAt;

  const Playlist({
    this.id,
    required this.name,
    this.description,
    this.coverPath,
    required this.createdAt,
  });

  Playlist copyWith({
    int? id,
    String? name,
    String? description,
    String? coverPath,
    DateTime? createdAt,
  }) =>
      Playlist(
        id: id ?? this.id,
        name: name ?? this.name,
        description: description ?? this.description,
        coverPath: coverPath ?? this.coverPath,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'description': description,
        'coverPath': coverPath,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Playlist.fromMap(Map<String, dynamic> map) => Playlist(
        id: map['id'] as int?,
        name: map['name'] as String,
        description: map['description'] as String?,
        coverPath: map['coverPath'] as String?,
        createdAt: DateTime.parse(map['createdAt'] as String),
      );
}
