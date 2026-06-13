import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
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

  UpdateInfo({
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.forceUpdate,
  });
}

/// Service pengecek update aplikasi via Firestore (`app_meta/version`).
///
/// Struktur dokumen yang diharapkan:
/// ```
/// app_meta/version
///   latestVersion: "1.1.0"   (string)
///   buildNumber: 2            (int)
///   releaseNotes: "..."       (string, multiline)
///   downloadUrl: "https://..."(string, link APK langsung)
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
      final doc = await _db.collection('app_meta').doc('version').get();
      if (!doc.exists) return null;
      final data = doc.data();
      if (data == null) return null;
      return UpdateInfo(
        latestVersion: data['latestVersion'] as String? ?? '0.0.0',
        latestBuildNumber: (data['buildNumber'] as num?)?.toInt() ?? 0,
        releaseNotes: data['releaseNotes'] as String? ?? '',
        downloadUrl: data['downloadUrl'] as String? ?? '',
        forceUpdate: data['forceUpdate'] as bool? ?? false,
      );
    } catch (e) {
      debugPrint('UpdateService.fetchLatest error: $e');
      return null;
    }
  }

  /// Cek apakah ada update tersedia.
  /// Return [UpdateInfo] jika versi terbaru lebih baru dari versi terinstall.
  Future<UpdateInfo?> checkForUpdate() async {
    final info = await fetchLatest();
    if (info == null) return null;

    final pkg = await PackageInfo.fromPlatform();
    final currentBuild = int.tryParse(pkg.buildNumber) ?? 0;

    // Bandingkan dulu via buildNumber (paling akurat), lalu fallback ke string version.
    if (info.latestBuildNumber > currentBuild) return info;
    if (info.latestBuildNumber == 0 &&
        _isNewerVersionString(info.latestVersion, pkg.version)) {
      return info;
    }
    return null;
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
  Future<bool> downloadAndInstall(
    String url, {
    required void Function(double progress) onProgress,
  }) async {
    try {
      final response = await http.Client().send(http.Request('GET', Uri.parse(url)));
      final total = response.contentLength ?? 0;
      final dir = await getTemporaryDirectory();
      final destPath = p.join(dir.path, 'lyrion_update.apk');
      final file = File(destPath);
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

      onProgress(1.0);

      // Buka APK lewat system installer
      final result = await OpenFilex.open(destPath, type: 'application/vnd.android.package-archive');
      debugPrint('OpenFilex result: ${result.type} ${result.message}');
      return result.type == ResultType.done;
    } catch (e) {
      debugPrint('downloadAndInstall error: $e');
      return false;
    }
  }
}
