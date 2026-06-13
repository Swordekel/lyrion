import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/foundation.dart';

class AuthService {
  static final AuthService _instance = AuthService._();
  factory AuthService() => _instance;
  AuthService._();

  bool get _isReady => Firebase.apps.isNotEmpty;

  FirebaseAuth get _auth => FirebaseAuth.instance;
  GoogleSignIn get _googleSignIn => GoogleSignIn();

  /// Mendapatkan user aktif saat ini
  User? get currentUser {
    if (!_isReady) return null;
    return _auth.currentUser;
  }

  /// Memantau perubahan status autentikasi user
  Stream<User?> get authStateChanges {
    if (!_isReady) return const Stream<User?>.empty();
    return _auth.authStateChanges();
  }

  /// Register menggunakan Email dan Password
  Future<UserCredential?> registerWithEmail(String email, String password) async {
    if (!_isReady) throw 'Layanan Cloud Firebase tidak aktif (google-services.json belum dikonfigurasi).';
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return credential;
    } catch (e) {
      debugPrint('Error registering user: $e');
      rethrow;
    }
  }

  /// Login menggunakan Email dan Password
  Future<UserCredential?> signInWithEmail(String email, String password) async {
    if (!_isReady) throw 'Layanan Cloud Firebase tidak aktif (google-services.json belum dikonfigurasi).';
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return credential;
    } catch (e) {
      debugPrint('Error signing in user: $e');
      rethrow;
    }
  }

  /// Login menggunakan Akun Google (Google Sign-In)
  Future<UserCredential?> signInWithGoogle() async {
    if (!_isReady) throw 'Layanan Cloud Firebase tidak aktif (google-services.json belum dikonfigurasi).';
    try {
      // Jalankan alur login interaktif Google
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        // User membatalkan login
        return null;
      }

      // Ambil detail autentikasi Google
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

      // Buat credential kredensial baru untuk Firebase
      final OAuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // Masuk ke Firebase dengan kredensial Google
      return await _auth.signInWithCredential(credential);
    } catch (e) {
      debugPrint('Error Google Sign-In: $e');
      rethrow;
    }
  }

  /// Keluar dari akun (Sign Out)
  Future<void> signOut() async {
    if (!_isReady) return;
    try {
      await _googleSignIn.signOut();
      await _auth.signOut();
    } catch (e) {
      debugPrint('Error signing out user: $e');
      rethrow;
    }
  }
}
