# Vibe Music 🎵

Aplikasi musik lokal berbasis Flutter dengan desain Spotify-inspired.

## Fitur

- **Perpustakaan Lokal** — Import lagu (MP3, FLAC, WAV, AAC, M4A) dari storage
- **UI Spotify-Like** — Dark mode, minimalis, animasi halus
- **Now Playing** — Vinyl rotating animation, video background, glassmorphism overlay
- **Playlist & Album** — Buat dan kelola playlist & album dengan cover art kustom
- **Lyrics Auto-Scroll** — Lirik LRC dengan highlight & scroll otomatis
- **LRC Editor** — Real-time timestamp editor: paste lirik → play lagu → tap Set Timestamp
- **Search** — Cari lagu berdasarkan judul, artis, atau album
- **Queue** — Shuffle, repeat (off/all/one), add to queue, play next
- **Background Audio** — Musik tetap berjalan saat layar mati (Android)

## Cara Mulai

### Prasyarat
- Flutter SDK >= 3.3.0
- Android Studio / Xcode
- Dart >= 3.3.0

### Instalasi

```bash
cd vibe_music
flutter pub get
flutter run
```

### Build APK

```bash
flutter build apk --release
```

### Build iOS

```bash
flutter build ios --release
```

## Struktur Proyek

```
lib/
├── main.dart              # Entry point
├── app.dart               # Root widget + bottom nav
├── theme/
│   └── app_theme.dart     # Warna & tema dark
├── models/
│   ├── song.dart
│   ├── playlist.dart
│   ├── album.dart
│   └── lyrics_line.dart   # LRC parser & generator
├── database/
│   └── db_helper.dart     # SQLite CRUD
├── services/
│   └── file_service.dart  # File pick & copy
├── providers/
│   ├── player_provider.dart   # Audio player + lyrics sync
│   └── library_provider.dart # Library state
├── screens/
│   ├── home_screen.dart
│   ├── search_screen.dart
│   ├── library_screen.dart
│   ├── now_playing_screen.dart
│   ├── lyrics_screen.dart
│   ├── lrc_editor_screen.dart
│   ├── playlist_detail_screen.dart
│   ├── album_detail_screen.dart
│   ├── add_song_screen.dart
│   ├── add_playlist_screen.dart
│   └── add_album_screen.dart
└── widgets/
    ├── bottom_player_bar.dart
    ├── cover_art.dart
    └── song_tile.dart
```

## Cara Pakai LRC Editor

1. Buka lagu di library → tekan ikon lirik (atau dari Now Playing)
2. Tekan ikon **edit** (✏️) di halaman Lyrics
3. **Paste** teks lirik mentah (satu baris per lirik)
4. Tekan **Start Stamping**
5. Play lagu → Ketuk **Set Timestamp** (FAB) atau tekan **Space** saat lirik yang benar diputar
6. Setelah semua baris di-stamp → tekan **Save**

## Izin yang Dibutuhkan

### Android
- `READ_MEDIA_AUDIO` / `READ_EXTERNAL_STORAGE` — akses file musik
- `READ_MEDIA_VIDEO` — video background
- `FOREGROUND_SERVICE` — background audio playback

### iOS
- `NSPhotoLibraryUsageDescription` — pilih cover art dari Photos
- `UIBackgroundModes: audio` — background playback
