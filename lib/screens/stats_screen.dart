import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import '../widgets/song_tile.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  List<Song> _recent = [];
  List<Song> _mostPlayed = [];
  int _totalPlays = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final lib = context.read<LibraryProvider>();
    final recent = await lib.getRecentlyPlayed();
    final most = await lib.getMostPlayed();
    final total = await lib.getTotalPlays();
    if (mounted) {
      setState(() {
        _recent = recent;
        _mostPlayed = most;
        _totalPlays = total;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Statistik & Riwayat'),
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.onSurface,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(text: 'Baru Diputar'),
            Tab(text: 'Terbanyak'),
          ],
        ),
      ),
      body: _loading
          ? Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : Column(
              children: [
                // Ringkasan total
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _stat('$_totalPlays', 'Total Putar'),
                      _stat('${_mostPlayed.length}', 'Lagu Pernah Diputar'),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _recentList(),
                      _mostPlayedList(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _stat(String value, String label) => Column(
        children: [
          Text(value,
              style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 24,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label,
              style:
                  TextStyle(color: AppColors.onSurface, fontSize: 12)),
        ],
      );

  Widget _recentList() {
    if (_recent.isEmpty) {
      return _empty('Belum ada lagu yang diputar');
    }
    return ListView.builder(
      itemCount: _recent.length,
      itemBuilder: (ctx, i) =>
          SongTile(song: _recent[i], queue: _recent, index: i),
    );
  }

  Widget _mostPlayedList() {
    if (_mostPlayed.isEmpty) {
      return _empty('Belum ada statistik pemutaran');
    }
    final player = context.read<PlayerProvider>();
    return ListView.builder(
      itemCount: _mostPlayed.length,
      itemBuilder: (ctx, i) {
        final song = _mostPlayed[i];
        return ListTile(
          onTap: () => player.playQueue(_mostPlayed, startIndex: i),
          leading: Stack(
            children: [
              CoverArt(path: song.coverPath, size: 48),
              // Ranking badge
              Positioned(
                left: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('${i + 1}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
          title: Text(song.title,
              style: TextStyle(
                  color: AppColors.onBackground, fontSize: 14),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          subtitle: Text(song.artist,
              style:
                  TextStyle(color: AppColors.onSurface, fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          trailing: Text('${song.playCount}x',
              style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold)),
        );
      },
    );
  }

  Widget _empty(String msg) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history, size: 60, color: AppColors.onSurface),
            const SizedBox(height: 12),
            Text(msg,
                style:
                    TextStyle(color: AppColors.onSurface, fontSize: 14)),
          ],
        ),
      );
}
