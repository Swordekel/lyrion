import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Info update yang diambil dari Firestore.
class UpdateInfo {
  final String latestVersion;
  final int latestBuildNumber;
  final String releaseNotes;
  final String downloadUrl;
  final bool forceUpdate;

  /// SHA-256 hex (lowercase) dari APK yang sah. Bila diisi, APK yang diunduh
  /// WAJIB cocok dengan hash ini sebelum installer dibuka — mencegah APK palsu
  /// disisipkan lewat dokumen Firestore yang dimanipulasi atau MITM.
  final String? sha256;

  UpdateInfo({
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.forceUpdate,
    this.sha256,
  });
}

/// Service pengecek update aplikasi via Firestore (`app_config/version`).
/// Ini adalah SATU-SATUNYA sumber info versi (dipakai splash & tombol manual
/// di Settings).
///
/// Struktur dokumen yang diharapkan:
/// ```
/// app_config/version
///   latestVersion: "1.1.0"   (string)
///   buildNumber: 2            (int — dibandingkan dengan build terpasang)
///   releaseNotes: "..."       (string, multiline)
///   downloadUrl: "https://..."(string, link APK langsung HTTPS)
///   sha256: "abc123..."       (string, opsional — verifikasi integritas APK)
///   forceUpdate: false        (bool)
/// ```
class UpdateService {
  static final UpdateService _instance = UpdateService._();
  factory UpdateService() => _instance;
  UpdateService._();

  final _db = FirebaseFirestore.instance;

  /// Ambil info update terbaru. Return null jika gagal atau dokumen kosong.
  Future<UpdateInfo?> fetchLatest() async {
    try {
      final doc = await _db
          .collection('app_config')
          .doc('version')
          .get()
          .timeout(const Duration(seconds: 5));
      if (!doc.exists) return null;
      final data = doc.data();
      if (data == null) return null;
      return UpdateInfo(
        latestVersion: data['latestVersion'] as String? ?? '0.0.0',
        latestBuildNumber: (data['buildNumber'] as num?)?.toInt() ?? 0,
        releaseNotes: data['releaseNotes'] as String? ?? '',
        downloadUrl: data['downloadUrl'] as String? ?? '',
        forceUpdate: data['forceUpdate'] as bool? ?? false,
        sha256: (data['sha256'] as String?)?.trim().toLowerCase(),
      );
    } catch (e) {
      debugPrint('UpdateService.fetchLatest error: $e');
      return null;
    }
  }

  /// True jika [info] lebih baru daripada versi yang terinstall.
  /// Bandingkan via buildNumber (paling akurat); fallback ke string version
  /// bila buildNumber tidak diisi (0).
  Future<bool> isUpdateAvailable(UpdateInfo info) async {
    final pkg = await PackageInfo.fromPlatform();
    final currentBuild = int.tryParse(pkg.buildNumber) ?? 0;
    if (info.latestBuildNumber > 0) {
      return info.latestBuildNumber > currentBuild;
    }
    return _isNewerVersionString(info.latestVersion, pkg.version);
  }

  /// Cek apakah ada update tersedia.
  /// Return [UpdateInfo] jika versi terbaru lebih baru dari versi terinstall,
  /// atau null bila sudah terbaru / gagal mengambil info.
  Future<UpdateInfo?> checkForUpdate() async {
    final info = await fetchLatest();
    if (info == null) return null;
    return (await isUpdateAvailable(info)) ? info : null;
  }

  /// Bandingkan "1.2.3" dengan "1.0.0" — true jika [latest] > [current].
  bool _isNewerVersionString(String latest, String current) {
    final l = latest.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final c = current.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final n = l.length > c.length ? l.length : c.length;
    while (l.length < n) {
      l.add(0);
    }
    while (c.length < n) {
      c.add(0);
    }
    for (int i = 0; i < n; i++) {
      if (l[i] > c[i]) return true;
      if (l[i] < c[i]) return false;
    }
    return false;
  }

  /// Download APK ke direktori cache & buka system installer.
  /// [onProgress] dipanggil dengan rasio 0.0-1.0.
  /// [expectedSha256] (opsional) — bila diisi, APK diverifikasi cocok sebelum
  /// installer dibuka. Sangat disarankan untuk mencegah pemasangan APK palsu.
  Future<bool> downloadAndInstall(
    String url, {
    required void Function(double progress) onProgress,
    String? expectedSha256,
  }) async {
    File? file;
    try {
      // 1) Tolak URL non-HTTPS — cegah MITM menukar APK lewat http polos.
      final uri = Uri.tryParse(url);
      if (uri == null || uri.scheme.toLowerCase() != 'https') {
        debugPrint('downloadAndInstall ditolak: URL bukan HTTPS ($url)');
        return false;
      }

      final response = await http.Client().send(http.Request('GET', uri));
      if (response.statusCode != 200) {
        debugPrint('downloadAndInstall: HTTP ${response.statusCode}');
        return false;
      }
      final total = response.contentLength ?? 0;
      final dir = await getTemporaryDirectory();
      final destPath = p.join(dir.path, 'lyrion_update.apk');
      file = File(destPath);
      if (await file.exists()) await file.delete();
      final sink = file.openWrite();

      int received = 0;
      await response.stream.forEach((chunk) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress(received / total);
      });
      await sink.flush();
      await sink.close();

      // 2) Verifikasi integritas APK bila hash referensi tersedia.
      if (expectedSha256 != null && expectedSha256.isNotEmpty) {
        final actual = await _sha256OfFile(file);
        if (actual != expectedSha256.toLowerCase()) {
          debugPrint('downloadAndInstall: SHA-256 TIDAK COCOK. '
              'expected=$expectedSha256 actual=$actual');
          await file.delete();
          return false;
        }
        debugPrint('downloadAndInstall: SHA-256 terverifikasi OK');
      }

      onProgress(1.0);

      // 3) Buka APK lewat system installer
      final result = await OpenFilex.open(destPath,
          type: 'application/vnd.android.package-archive');
      debugPrint('OpenFilex result: ${result.type} ${result.message}');
      return result.type == ResultType.done;
    } catch (e) {
      debugPrint('downloadAndInstall error: $e');
      try {
        if (file != null && await file.exists()) await file.delete();
      } catch (_) {}
      return false;
    }
  }

  /// Hitung SHA-256 (hex lowercase) file secara streaming agar hemat memori.
  Future<String> _sha256OfFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}
