import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../services/youtube_service.dart';
import '../theme/app_theme.dart';

class OnlineSearchScreen extends StatefulWidget {
  const OnlineSearchScreen({super.key});

  @override
  State<OnlineSearchScreen> createState() => _OnlineSearchScreenState();
}

class _OnlineSearchScreenState extends State<OnlineSearchScreen> {
  final _searchCtrl = TextEditingController();
  final _ytService = YoutubeService();

  List<YTSong> _results = [];
  bool _searching = false;

  // Menyimpan persentase unduhan berdasarkan Video ID.
  // Nilai 0.0 - 1.0 berarti sedang mengunduh, null berarti tidak aktif.
  final Map<String, double?> _downloadProgress = {};

  // Menyimpan status pesan per video (untuk detail error)
  final Map<String, String> _downloadStatus = {};

  // Menyimpan ID video yang telah selesai diunduh.
  final Set<String> _downloadedIds = {};

  // Token cancel per video
  final Map<String, bool> _cancelRequested = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _performSearch() async {
    final query = _searchCtrl.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _searching = true;
      _results = [];
    });

    try {
      final songs = await _ytService.searchSongs(query);
      setState(() {
        _results = songs;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal melakukan pencarian: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _searching = false;
        });
      }
    }
  }

  Future<void> _downloadAndImport(YTSong song, {required bool downloadVideo}) async {
    final videoId = song.id;

    // Cegah klik ganda atau unduhan paralel untuk lagu yang sama
    if (_downloadProgress[videoId] != null || _downloadedIds.contains(videoId)) return;

    setState(() {
      _downloadProgress[videoId] = 0.0;
      _downloadStatus[videoId] = 'Mempersiapkan...';
      _cancelRequested[videoId] = false;
    });

    try {
      // 1. Unduh file audio (m4a)
      // Jika downloadVideo true, audio = 30% dari progres total. Jika false, audio = 100%.
      if (!mounted || (_cancelRequested[videoId] ?? false)) {
        throw Exception('Dibatalkan');
      }

      setState(() => _downloadStatus[videoId] = 'Mengunduh audio...');
      final audioPath = await _ytService.downloadAudio(videoId, (progress) {
        if (mounted && !(_cancelRequested[videoId] ?? false)) {
          setState(() {
            _downloadProgress[videoId] = downloadVideo ? progress * 0.3 : progress;
          });
        }
      });

      if (audioPath == null) {
        throw Exception('Gagal mengunduh audio. Periksa koneksi internet Anda dan coba lagi.');
      }

      if (_cancelRequested[videoId] ?? false) throw Exception('Dibatalkan');

      // 2. Unduh video jika dipilih (MP4)
      String? videoPath;
      if (downloadVideo) {
        setState(() => _downloadStatus[videoId] = 'Mengunduh video...');
        videoPath = await _ytService.downloadVideo(videoId, (progress) {
          if (mounted && !(_cancelRequested[videoId] ?? false)) {
            setState(() {
              _downloadProgress[videoId] = 0.3 + (progress * 0.7);
            });
          }
        });
        if (videoPath == null) {
          // Video gagal tapi audio berhasil - lanjutkan tanpa video
          debugPrint('Video download failed, continuing without video background');
        }
      }

      if (_cancelRequested[videoId] ?? false) throw Exception('Dibatalkan');

      // 3. Unduh cover art dari thumbnail YouTube
      setState(() => _downloadStatus[videoId] = 'Mengimpor ke library...');
      String? coverPath;
      try {
        coverPath = await _ytService.downloadThumbnail(song.thumbnailUrl);
      } catch (e) {
        debugPrint('Error downloading thumbnail: $e');
      }

      // 4. Impor lagu ke database lokal dan cari lirik online dari LRCLIB
      if (!mounted) return;
      final library = context.read<LibraryProvider>();
      await library.importDownloadedSong(
        title: song.title,
        artist: song.artist,
        filePath: audioPath,
        coverPath: coverPath,
        videoPath: videoPath,
        duration: song.duration,
        youtubeId: videoId,
      );

      setState(() {
        _downloadProgress.remove(videoId);
        _downloadStatus.remove(videoId);
        _cancelRequested.remove(videoId);
        _downloadedIds.add(videoId);
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"${song.title}" berhasil diunduh & diimpor!'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      final wasCancelled = e.toString().contains('Dibatalkan');
      setState(() {
        _downloadProgress.remove(videoId);
        _downloadStatus.remove(videoId);
        _cancelRequested.remove(videoId);
      });
      if (mounted && !wasCancelled) {
        final errMsg = e.toString();
        final isRateLimit = errMsg.contains('RequestLimitExceeded') ||
            errMsg.contains('rate limit') ||
            errMsg.contains('YouTube mungkin');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isRateLimit
                  ? 'YouTube membatasi unduhan saat ini. Tunggu beberapa menit lalu coba lagi.'
                  : 'Gagal: ${song.title} — $errMsg',
            ),
            backgroundColor: Colors.redAccent,
            duration: const Duration(seconds: 5),
            action: isRateLimit
                ? SnackBarAction(
                    label: 'Coba Lagi',
                    textColor: Colors.white,
                    onPressed: () => _downloadAndImport(song, downloadVideo: downloadVideo),
                  )
                : null,
          ),
        );
      }
    }
  }

  Future<void> _importAsStream(YTSong song) async {
    final videoId = song.id;
    if (_downloadProgress[videoId] != null || _downloadedIds.contains(videoId)) return;

    setState(() {
      _downloadProgress[videoId] = 0.1; // Tunjukkan indikator aktivitas kecil
      _downloadStatus[videoId] = 'Menambahkan...';
    });

    try {
      if (!mounted) return;
      final library = context.read<LibraryProvider>();
      
      // Simpan metadata, cover art URL (thumbnail), dan YouTube ID
      await library.importStreamingSong(
        title: song.title,
        artist: song.artist,
        videoId: videoId,
        coverUrl: song.thumbnailUrl,
        duration: song.duration,
      );

      setState(() {
        _downloadProgress.remove(videoId);
        _downloadStatus.remove(videoId);
        _downloadedIds.add(videoId);
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"${song.title}" berhasil ditambahkan ke Library (Streaming)!'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _downloadProgress.remove(videoId);
        _downloadStatus.remove(videoId);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menambahkan: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }



  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Cari & Unduh Lagu Online'),
      ),
      body: Column(
        children: [
          // Kolom Input Pencarian
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    style: TextStyle(color: AppColors.onBackground),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _performSearch(),
                    decoration: InputDecoration(
                      hintText: 'Cari judul lagu atau nama artis...',
                      hintStyle: TextStyle(color: AppColors.onSurface),
                      prefixIcon: Icon(Icons.cloud_outlined, color: AppColors.onSurface),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.clear, color: AppColors.onSurface),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: AppColors.surfaceVariant,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    onChanged: (text) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: _searching ? null : _performSearch,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _searching
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.black,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.search),
                ),
              ],
            ),
          ),

          // Daftar Hasil
          Expanded(
            child: _searching
                ? const Center(child: CircularProgressIndicator())
                : _results.isEmpty
                    ? Center(
                        child: Text(
                          _searchCtrl.text.trim().isEmpty
                              ? 'Masukkan judul lagu untuk mencari secara online'
                              : 'Tidak ada hasil pencarian online',
                          style: TextStyle(color: AppColors.onSurface, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: _results.length,
                        itemBuilder: (ctx, i) {
                          final song = _results[i];
                          final videoId = song.id;
                          final progress = _downloadProgress[videoId];
                          final isDownloading = progress != null;
                          final isDownloaded = _downloadedIds.contains(videoId);
                          final library = context.watch<LibraryProvider>();
                          final isAdded = isDownloaded || library.songs.any((s) => s.filePath == 'youtube:$videoId');

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                song.thumbnailUrl,
                                width: 56,
                                height: 56,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 56,
                                  height: 56,
                                  color: AppColors.surfaceVariant,
                                  child: const Icon(Icons.music_note, color: Colors.white24),
                                ),
                              ),
                            ),
                            title: Text(
                              song.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.onBackground,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '${song.artist}  •  ${_fmtDuration(song.duration)}',
                                style: TextStyle(color: AppColors.onSurface, fontSize: 11),
                              ),
                            ),
                            trailing: isDownloading
                                ? _buildProgressIndicator(progress, videoId)
                                : isAdded
                                    ? const Icon(Icons.check_circle, color: Colors.green, size: 28)
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            icon: Icon(Icons.cloud_queue, color: AppColors.primary, size: 24),
                                            onPressed: () => _importAsStream(song),
                                            tooltip: 'Stream Online (Hemat Memori)',
                                          ),
                                          IconButton(
                                            icon: Icon(Icons.download_for_offline_outlined, color: AppColors.primary, size: 24),
                                            onPressed: () => _downloadAndImport(song, downloadVideo: true),
                                            tooltip: 'Unduh Offline',
                                          ),
                                        ],
                                      ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressIndicator(double progress, String videoId) {
    final percentage = (progress * 100).toInt();
    final status = _downloadStatus[videoId] ?? '';
    return GestureDetector(
      onTap: () {
        // Tap untuk membatalkan unduhan
        setState(() {
          _cancelRequested[videoId] = true;
        });
      },
      child: SizedBox(
        width: 56,
        height: 56,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CircularProgressIndicator(
              value: progress > 0 ? progress : null,
              color: AppColors.primary,
              backgroundColor: AppColors.surfaceVariant,
              strokeWidth: 3,
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  percentage > 0 ? '$percentage%' : '...',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                if (status.isNotEmpty)
                  Text(
                    status.length > 6 ? '${status.substring(0, 6)}…' : status,
                    style: const TextStyle(fontSize: 6, color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _fmtDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
