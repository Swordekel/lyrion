import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class CloudinaryService {
  static final CloudinaryService _instance = CloudinaryService._();
  factory CloudinaryService() => _instance;
  CloudinaryService._();

  // ============================================================
  // GANTI DENGAN KREDENSIAL CLOUDINARY ANDA
  // Ikuti langkah setup di bawah untuk mendapatkan nilai ini:
  // ============================================================
  static const String _cloudName = 'dlvydtqfy';
  static const String _uploadPreset = 'lyrion_unsigned';
  // ============================================================

  bool get isConfigured =>
      _cloudName != 'YOUR_CLOUD_NAME' && _uploadPreset != 'YOUR_UPLOAD_PRESET';

  /// Upload gambar ke Cloudinary dan kembalikan URL publik
  Future<String?> uploadImage(String localPath, {String folder = 'lyrion'}) async {
    if (!isConfigured) {
      debugPrint('Cloudinary belum dikonfigurasi. Isi _cloudName dan _uploadPreset.');
      return null;
    }

    try {
      final file = File(localPath);
      if (!file.existsSync()) return null;

      final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/$_cloudName/image/upload',
      );

      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = _uploadPreset
        ..fields['folder'] = folder
        ..files.add(await http.MultipartFile.fromPath('file', localPath));

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );
      final responseBytes = await streamedResponse.stream.toBytes();
      final jsonResult = jsonDecode(String.fromCharCodes(responseBytes));

      if (streamedResponse.statusCode == 200) {
        final url = jsonResult['secure_url'] as String?;
        debugPrint('Upload Cloudinary berhasil: $url');
        return url;
      } else {
        debugPrint('Cloudinary error ${streamedResponse.statusCode}: $jsonResult');
        debugPrint('========================================================================');
        debugPrint('TIPS CLOUDINARY UPLOAD GAGAL:');
        debugPrint('1. Periksa apakah Cloud Name "$_cloudName" di cloudinary_service.dart sudah sesuai dengan Cloud Name akun Anda.');
        debugPrint('2. Pastikan Upload Preset "$_uploadPreset" sudah dibuat di Settings -> Upload di Cloudinary Console.');
        debugPrint('3. PENTING: Ubah Signing Mode preset tersebut menjadi "Unsigned" (secara default adalah "Signed").');
        debugPrint('========================================================================');
        return null;
      }
    } catch (e) {
      debugPrint('Error uploading to Cloudinary: $e');
      return null;
    }
  }

  /// Upload video ke Cloudinary dan kembalikan URL publik
  Future<String?> uploadVideo(String localPath, {String folder = 'lyrion'}) async {
    if (!isConfigured) {
      debugPrint('Cloudinary belum dikonfigurasi. Isi _cloudName dan _uploadPreset.');
      return null;
    }

    try {
      final file = File(localPath);
      if (!file.existsSync()) return null;

      final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/$_cloudName/video/upload',
      );

      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = _uploadPreset
        ..fields['folder'] = folder
        ..files.add(await http.MultipartFile.fromPath('file', localPath));

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 90), // Videos might take longer to upload
      );
      final responseBytes = await streamedResponse.stream.toBytes();
      final jsonResult = jsonDecode(String.fromCharCodes(responseBytes));

      if (streamedResponse.statusCode == 200) {
        final url = jsonResult['secure_url'] as String?;
        debugPrint('Upload video Cloudinary berhasil: $url');
        return url;
      } else {
        debugPrint('Cloudinary video upload error ${streamedResponse.statusCode}: $jsonResult');
        debugPrint('========================================================================');
        debugPrint('TIPS CLOUDINARY UPLOAD GAGAL:');
        debugPrint('1. Periksa apakah Cloud Name "$_cloudName" di cloudinary_service.dart sudah sesuai dengan Cloud Name akun Anda.');
        debugPrint('2. Pastikan Upload Preset "$_uploadPreset" sudah dibuat di Settings -> Upload di Cloudinary Console.');
        debugPrint('3. PENTING: Ubah Signing Mode preset tersebut menjadi "Unsigned" (secara default adalah "Signed").');
        debugPrint('========================================================================');
        return null;
      }
    } catch (e) {
      debugPrint('Error uploading video to Cloudinary: $e');
      return null;
    }
  }
}
