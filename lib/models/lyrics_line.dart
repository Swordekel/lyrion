class LyricsLine {
  final Duration timestamp;
  final String text;

  const LyricsLine({required this.timestamp, required this.text});

  static List<LyricsLine> parseLrc(String lrcContent) {
    final lines = <LyricsLine>[];
    final regex = RegExp(r'\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)');

    for (final line in lrcContent.split('\n')) {
      final match = regex.firstMatch(line.trim());
      if (match != null) {
        final min = int.parse(match.group(1)!);
        final sec = int.parse(match.group(2)!);
        final ms = match.group(3)!.padRight(3, '0');
        final milliseconds = int.parse(ms.substring(0, 3));
        final text = match.group(4)!.trim();

        lines.add(LyricsLine(
          timestamp: Duration(minutes: min, seconds: sec, milliseconds: milliseconds),
          text: text,
        ));
      }
    }

    // Lirik polos (tanpa timestamp [mm:ss.xx]) — tetap tampilkan statis dengan
    // timestamp nol. Layar lirik tidak meng-highlight/auto-scroll bila semua
    // baris bertimestamp nol (lihat PlayerProvider).
    if (lines.isEmpty) {
      for (final raw in lrcContent.split('\n')) {
        final t = raw.trim();
        if (t.isEmpty) continue;
        lines.add(LyricsLine(timestamp: Duration.zero, text: t));
      }
      return lines; // pertahankan urutan asli
    }

    lines.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return lines;
  }

  static String toLrc(List<LyricsLine> lines) {
    final buffer = StringBuffer();
    for (final line in lines) {
      final min = line.timestamp.inMinutes.remainder(60).toString().padLeft(2, '0');
      final sec = line.timestamp.inSeconds.remainder(60).toString().padLeft(2, '0');
      final ms = (line.timestamp.inMilliseconds.remainder(1000) ~/ 10).toString().padLeft(2, '0');
      buffer.writeln('[$min:$sec.$ms]${line.text}');
    }
    return buffer.toString();
  }
}
