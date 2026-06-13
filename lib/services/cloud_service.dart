import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'cloudinary_service.dart';

class CloudService {
  static final CloudService _instance = CloudService._();
  factory CloudService() => _instance;
  CloudService._();

  bool get _isReady => Firebase.apps.isNotEmpty;

  FirebaseFirestore get _db {
    if (!_isReady) throw 'Layanan Cloud Firestore tidak aktif (google-services.json belum dikonfigurasi).';
    return FirebaseFirestore.instance;
  }

  FirebaseAuth get _auth {
    if (!_isReady) throw 'Layanan Cloud Firebase tidak aktif (google-services.json belum dikonfigurasi).';
    return FirebaseAuth.instance;
  }

  /// Upload foto profil ke Cloudinary dan simpan URL-nya di Firestore
  Future<String?> uploadProfileImage(String localPath) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return null;

      final url = await CloudinaryService().uploadImage(
        localPath,
        folder: 'lyrion/profile_images',
      );
      if (url == null) return null;

      await _db.collection('users').doc(user.uid).set(
        {'avatarUrl': url, 'avatarType': 'custom', 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
      return url;
    } catch (e) {
      debugPrint('Error uploading profile image: $e');
      return null;
    }
  }

  /// Upload gambar banner ke Cloudinary dan simpan URL-nya di Firestore
  Future<String?> uploadBannerImage(String localPath) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return null;

      final url = await CloudinaryService().uploadImage(
        localPath,
        folder: 'lyrion/banner_images',
      );
      if (url == null) return null;

      await _db.collection('users').doc(user.uid).set(
        {'bannerUrl': url, 'bannerType': 'custom', 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
      return url;
    } catch (e) {
      debugPrint('Error uploading banner image: $e');
      return null;
    }
  }

  /// Upload video banner ke Cloudinary dan simpan URL-nya di Firestore
  Future<String?> uploadBannerVideo(String localPath) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return null;

      final url = await CloudinaryService().uploadVideo(
        localPath,
        folder: 'lyrion/banner_videos',
      );
      if (url == null) return null;

      await _db.collection('users').doc(user.uid).set(
        {'bannerUrl': url, 'bannerType': 'video', 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
      return url;
    } catch (e) {
      debugPrint('Error uploading banner video: $e');
      return null;
    }
  }

  /// Mengunggah playlist/album kontribusi baru ke Firestore secara publik.
  /// [localId] = id playlist/album lokal user, dipakai untuk deteksi update di
  /// upload berikutnya.
  Future<String> uploadContribution({
    required String type, // 'playlist' atau 'album'
    required String name, // nama playlist atau judul album
    String? description,
    required List<Map<String, dynamic>> songs,
    String? artist, // khusus untuk album
    int? localId, // id playlist/album lokal user (untuk deteksi update)
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw 'User harus masuk/login terlebih dahulu untuk berkontribusi.';

      final docRef = _db.collection('shared_contributions').doc();
      final payload = {
        'id': docRef.id,
        'type': type,
        'name': name,
        'artist': artist ?? 'Unknown Artist',
        'description': description ?? '',
        'songs': songs,
        'creatorId': user.uid,
        'creatorName': user.displayName ?? user.email?.split('@').first ?? 'User Kontributor',
        'localId': localId,
        'likesCount': 0,
        'downloadsCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'version': 1,
      };

      await docRef.set(payload);
      return docRef.id;
    } catch (e) {
      debugPrint('Error uploading contribution: $e');
      rethrow;
    }
  }

  /// Cari kontribusi yang sudah di-upload user untuk playlist/album lokal tertentu.
  /// Return doc Map (termasuk `id` Firestore) atau null jika belum pernah upload.
  Future<Map<String, dynamic>?> findExistingContribution({
    required String type,
    required int localId,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return null;
      final q = await _db
          .collection('shared_contributions')
          .where('creatorId', isEqualTo: user.uid)
          .where('type', isEqualTo: type)
          .where('localId', isEqualTo: localId)
          .limit(1)
          .get();
      if (q.docs.isEmpty) return null;
      return q.docs.first.data();
    } catch (e) {
      debugPrint('findExistingContribution error: $e');
      return null;
    }
  }

  /// Update kontribusi yang sudah di-upload (isi lagu, deskripsi, nama, dll).
  /// Tidak reset likesCount / downloadsCount.
  Future<void> updateContribution({
    required String docId,
    required String name,
    String? description,
    required List<Map<String, dynamic>> songs,
    String? artist,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw 'User harus login.';
      final docRef = _db.collection('shared_contributions').doc(docId);
      final snap = await docRef.get();
      if (!snap.exists) throw 'Kontribusi tidak ditemukan.';
      final data = snap.data();
      if (data?['creatorId'] != user.uid) {
        throw 'Anda bukan pemilik kontribusi ini.';
      }
      await docRef.update({
        'name': name,
        'artist': artist ?? data?['artist'] ?? 'Unknown Artist',
        'description': description ?? '',
        'songs': songs,
        'updatedAt': FieldValue.serverTimestamp(),
        'version': FieldValue.increment(1),
      });
    } catch (e) {
      debugPrint('updateContribution error: $e');
      rethrow;
    }
  }

  /// Mengambil daftar semua kontribusi playlist/album dari komunitas
  Future<List<Map<String, dynamic>>> fetchContributions({String? search}) async {
    try {
      Query query = _db.collection('shared_contributions')
          .orderBy('createdAt', descending: true);

      final snapshot = await query.get();
      final list = snapshot.docs.map((doc) => doc.data() as Map<String, dynamic>).toList();

      // Fetch creator profiles to merge avatar details
      final creatorIds = list.map((item) => item['creatorId'] as String?).whereType<String>().toSet();
      final creatorsMap = <String, Map<String, dynamic>>{};
      for (final cid in creatorIds) {
        final doc = await _db.collection('users').doc(cid).get();
        if (doc.exists) {
          creatorsMap[cid] = doc.data() as Map<String, dynamic>;
        }
      }

      for (final item in list) {
        final cid = item['creatorId'] as String?;
        if (cid != null && creatorsMap.containsKey(cid)) {
          final profile = creatorsMap[cid]!;
          item['creatorAvatarType'] = profile['avatarType'];
          item['creatorPremiumAvatarId'] = profile['premiumAvatarId'];
          item['creatorAvatarUrl'] = profile['avatarUrl'];
        }
      }

      if (search != null && search.trim().isNotEmpty) {
        final queryClean = search.toLowerCase().trim();
        return list.where((item) {
          final name = (item['name'] as String? ?? '').toLowerCase();
          final desc = (item['description'] as String? ?? '').toLowerCase();
          final artist = (item['artist'] as String? ?? '').toLowerCase();
          final creator = (item['creatorName'] as String? ?? '').toLowerCase();
          return name.contains(queryClean) || desc.contains(queryClean) || artist.contains(queryClean) || creator.contains(queryClean);
        }).toList();
      }

      return list;
    } catch (e) {
      debugPrint('Error fetching contributions: $e');
      return [];
    }
  }

  /// Menambahkan jumlah unduhan kontribusi
  Future<void> incrementDownload(String docId) async {
    try {
      await _db.collection('shared_contributions').doc(docId).update({
        'downloadsCount': FieldValue.increment(1),
      });
    } catch (e) {
      debugPrint('Error incrementing download counter: $e');
    }
  }

  /// Menghapus kontribusi dari Firestore
  Future<void> deleteContribution(String docId) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw 'User harus login untuk menghapus kontribusi.';

      final doc = await _db.collection('shared_contributions').doc(docId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        if (data['creatorId'] == user.uid) {
          await _db.collection('shared_contributions').doc(docId).delete();
        } else {
          throw 'Anda tidak memiliki hak akses untuk menghapus kontribusi ini.';
        }
      }
    } catch (e) {
      debugPrint('Error deleting contribution: $e');
      rethrow;
    }
  }

  /// Memeriksa ketersediaan versi aplikasi terbaru dari Firebase
  Future<Map<String, dynamic>?> checkAppUpdate() async {
    try {
      final doc = await _db.collection('app_config').doc('version').get();
      if (doc.exists) {
        return doc.data() as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('Error checking app update: $e');
      return null;
    }
  }

  /// Memperbarui informasi profil pengguna di Firestore
  Future<void> updateUserProfile({
    String? displayName,
    String? bio,
    String? avatarType,
    String? premiumAvatarId,
    int? bannerGradientIndex,
    String? bannerType,
    String? avatarUrl,
    String? bannerUrl,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      final data = <String, dynamic>{
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (displayName != null) data['displayName'] = displayName;
      if (bio != null) data['bio'] = bio;
      if (avatarType != null) data['avatarType'] = avatarType;
      if (premiumAvatarId != null) data['premiumAvatarId'] = premiumAvatarId;
      if (bannerGradientIndex != null) data['bannerGradientIndex'] = bannerGradientIndex;
      if (bannerType != null) data['bannerType'] = bannerType;
      if (avatarUrl != null) data['avatarUrl'] = avatarUrl;
      if (bannerUrl != null) data['bannerUrl'] = bannerUrl;

      await _db.collection('users').doc(user.uid).set(data, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error updating user profile: $e');
      rethrow;
    }
  }

  /// Mengambil data profil pengguna dari Firestore
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (doc.exists) {
        return doc.data();
      }
      return null;
    } catch (e) {
      debugPrint('Error getting user profile: $e');
      return null;
    }
  }

  /// Mencari user berdasarkan nama (displayName)
  Future<List<Map<String, dynamic>>> searchUsers(String query) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return [];
      if (query.trim().isEmpty) return [];

      final searchClean = query.toLowerCase().trim();
      final snapshot = await _db.collection('users').limit(100).get();
      final list = <Map<String, dynamic>>[];

      for (final doc in snapshot.docs) {
        if (doc.id == user.uid) continue; // Skip diri sendiri
        final data = doc.data();
        final name = (data['displayName'] as String? ?? '').toLowerCase();

        if (name.contains(searchClean)) {
          list.add({
            'uid': doc.id,
            'displayName': data['displayName'] ?? 'User Lyrion',
            'bio': data['bio'] ?? '',
            'avatarType': data['avatarType'] ?? 'initial',
            'premiumAvatarId': data['premiumAvatarId'] ?? 'cyber_vinyl',
            'avatarUrl': data['avatarUrl'],
          });
        }
      }
      return list;
    } catch (e) {
      debugPrint('Error searching users: $e');
      return [];
    }
  }

  /// Menghasilkan ID obrolan yang unik dan konsisten untuk dua pengguna
  String _getChatId(String uid1, String uid2) {
    return uid1.compareTo(uid2) < 0 ? '${uid1}_$uid2' : '${uid2}_$uid1';
  }

  /// Mengirim permintaan pertemanan ke user lain
  Future<void> sendFriendRequest(String targetUid) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final docId = _getChatId(user.uid, targetUid);
      await _db.collection('friendships').doc(docId).set({
        'users': [user.uid, targetUid],
        'status': 'pending',
        'actionUserId': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error sending friend request: $e');
      rethrow;
    }
  }

  /// Menerima permintaan pertemanan dari user lain
  Future<void> acceptFriendRequest(String targetUid) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final docId = _getChatId(user.uid, targetUid);
      await _db.collection('friendships').doc(docId).update({
        'status': 'accepted',
        'actionUserId': user.uid,
      });
    } catch (e) {
      debugPrint('Error accepting friend request: $e');
      rethrow;
    }
  }

  /// Menghapus pertemanan dengan user lain
  Future<void> removeFriend(String targetUid) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final docId = _getChatId(user.uid, targetUid);
      await _db.collection('friendships').doc(docId).delete();
    } catch (e) {
      debugPrint('Error removing friend: $e');
      rethrow;
    }
  }

  /// Mengambil status hubungan pertemanan dengan user lain
  Future<String> getFriendshipStatus(String targetUid) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return 'none';
      if (user.uid == targetUid) return 'self';
      final docId = _getChatId(user.uid, targetUid);
      final doc = await _db.collection('friendships').doc(docId).get();
      if (!doc.exists) return 'none';
      final data = doc.data() as Map<String, dynamic>;
      final status = data['status'] as String;
      final actionUserId = data['actionUserId'] as String;
      if (status == 'accepted') return 'accepted';
      return actionUserId == user.uid ? 'pending_sent' : 'pending_received';
    } catch (e) {
      debugPrint('Error getting friendship status: $e');
      return 'none';
    }
  }

  /// Mengambil daftar teman aktif (status 'accepted')
  Future<List<Map<String, dynamic>>> fetchFriends() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return [];
      final snapshot = await _db.collection('friendships')
          .where('users', arrayContains: user.uid)
          .where('status', isEqualTo: 'accepted')
          .get();
      
      final list = <Map<String, dynamic>>[];
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final users = List<String>.from(data['users']);
        final friendUid = users.firstWhere((id) => id != user.uid);
        
        final profileDoc = await _db.collection('users').doc(friendUid).get();
        final profile = profileDoc.exists ? profileDoc.data() as Map<String, dynamic> : <String, dynamic>{};
        
        list.add({
          'uid': friendUid,
          'displayName': profile['displayName'] ?? 'User Lyrion',
          'bio': profile['bio'] ?? '',
          'avatarType': profile['avatarType'] ?? 'initial',
          'premiumAvatarId': profile['premiumAvatarId'] ?? 'cyber_vinyl',
          'avatarUrl': profile['avatarUrl'],
        });
      }
      return list;
    } catch (e) {
      debugPrint('Error fetching friends: $e');
      return [];
    }
  }

  /// Mengambil daftar permintaan pertemanan tertunda (pending) yang ditujukan ke kita
  Future<List<Map<String, dynamic>>> fetchPendingRequests() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return [];
      
      final snapshot = await _db.collection('friendships')
          .where('users', arrayContains: user.uid)
          .where('status', isEqualTo: 'pending')
          .get();
          
      final list = <Map<String, dynamic>>[];
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final actionUserId = data['actionUserId'] as String;
        
        if (actionUserId != user.uid) {
          final users = List<String>.from(data['users']);
          final friendUid = users.firstWhere((id) => id != user.uid);
          
          final profileDoc = await _db.collection('users').doc(friendUid).get();
          final profile = profileDoc.exists ? profileDoc.data() as Map<String, dynamic> : <String, dynamic>{};
          
          list.add({
            'uid': friendUid,
            'displayName': profile['displayName'] ?? 'User Lyrion',
            'avatarType': profile['avatarType'] ?? 'initial',
            'premiumAvatarId': profile['premiumAvatarId'] ?? 'cyber_vinyl',
            'avatarUrl': profile['avatarUrl'],
          });
        }
      }
      return list;
    } catch (e) {
      debugPrint('Error fetching pending requests: $e');
      return [];
    }
  }

  /// Mengirim pesan chat langsung ke seorang teman
  Future<void> sendMessage(String targetUid, String text) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      if (text.trim().isEmpty) return;

      final chatId = _getChatId(user.uid, targetUid);
      
      await _db.collection('chats').doc(chatId).set({
        'participants': [user.uid, targetUid],
        'lastMessage': text.trim(),
        'lastMessageSender': user.uid,
        'lastMessageTime': FieldValue.serverTimestamp(),
        'lastMessageSeen': false,
      }, SetOptions(merge: true));

      await _db.collection('chats').doc(chatId).collection('messages').add({
        'senderId': user.uid,
        'text': text.trim(),
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error sending message: $e');
      rethrow;
    }
  }

  /// Menandai pesan obrolan sebagai telah dibaca jika pengirim terakhir adalah teman
  Future<void> markChatAsRead(String friendUid) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final chatId = _getChatId(user.uid, friendUid);
      
      final doc = await _db.collection('chats').doc(chatId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        final lastMessageSender = data['lastMessageSender'] as String?;
        if (lastMessageSender != user.uid) {
          await _db.collection('chats').doc(chatId).update({
            'lastMessageSeen': true,
          });
        }
      }
    } catch (e) {
      debugPrint('Error marking chat as read: $e');
    }
  }

  /// Mengambil aliran (Stream) pesan obrolan secara real-time
  Stream<QuerySnapshot> getMessagesStream(String targetUid) {
    final user = _auth.currentUser;
    if (user == null) return const Stream.empty();
    final chatId = _getChatId(user.uid, targetUid);
    return _db.collection('chats').doc(chatId).collection('messages')
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  /// Mengambil seluruh obrolan (chat thread) yang aktif
  Future<List<Map<String, dynamic>>> fetchActiveChats() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return [];
      
      final snapshot = await _db.collection('chats')
          .where('participants', arrayContains: user.uid)
          .get();
          
      final list = <Map<String, dynamic>>[];
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final participants = List<String>.from(data['participants']);
        final friendUid = participants.firstWhere((id) => id != user.uid);
        
        final profileDoc = await _db.collection('users').doc(friendUid).get();
        final profile = profileDoc.exists ? profileDoc.data() as Map<String, dynamic> : <String, dynamic>{};
        
        list.add({
          'chatId': doc.id,
          'friendUid': friendUid,
          'friendName': profile['displayName'] ?? 'User Lyrion',
          'avatarType': profile['avatarType'] ?? 'initial',
          'premiumAvatarId': profile['premiumAvatarId'] ?? 'cyber_vinyl',
          'avatarUrl': profile['avatarUrl'],
          'lastMessage': data['lastMessage'] ?? '',
          'lastMessageSender': data['lastMessageSender'] ?? '',
          'lastMessageTime': data['lastMessageTime'] as Timestamp?,
          'lastMessageSeen': data['lastMessageSeen'] ?? true,
        });
      }
      
      list.sort((a, b) {
        final timeA = a['lastMessageTime'] as Timestamp?;
        final timeB = b['lastMessageTime'] as Timestamp?;
        if (timeA == null && timeB == null) return 0;
        if (timeA == null) return 1;
        if (timeB == null) return -1;
        return timeB.compareTo(timeA);
      });
      
      return list;
    } catch (e) {
      debugPrint('Error fetching active chats: $e');
      return [];
    }
  }

  /// Mengambil aliran (Stream) seluruh obrolan (chat thread) aktif secara real-time
  Stream<List<Map<String, dynamic>>> getActiveChatsStream() {
    final user = _auth.currentUser;
    if (user == null) return Stream.value([]);
    
    return _db.collection('chats')
        .where('participants', arrayContains: user.uid)
        .snapshots()
        .asyncMap((snapshot) async {
          final list = <Map<String, dynamic>>[];
          for (final doc in snapshot.docs) {
            final data = doc.data();
            final participants = List<String>.from(data['participants']);
            final friendUid = participants.firstWhere((id) => id != user.uid);
            
            final profileDoc = await _db.collection('users').doc(friendUid).get();
            final profile = profileDoc.exists ? profileDoc.data() as Map<String, dynamic> : <String, dynamic>{};
            
            list.add({
              'chatId': doc.id,
              'friendUid': friendUid,
              'friendName': profile['displayName'] ?? 'User Lyrion',
              'avatarType': profile['avatarType'] ?? 'initial',
              'premiumAvatarId': profile['premiumAvatarId'] ?? 'cyber_vinyl',
              'avatarUrl': profile['avatarUrl'],
              'lastMessage': data['lastMessage'] ?? '',
              'lastMessageSender': data['lastMessageSender'] ?? '',
              'lastMessageTime': data['lastMessageTime'] as Timestamp?,
              'lastMessageSeen': data['lastMessageSeen'] ?? true,
            });
          }
          
          list.sort((a, b) {
            final timeA = a['lastMessageTime'] as Timestamp?;
            final timeB = b['lastMessageTime'] as Timestamp?;
            if (timeA == null && timeB == null) return 0;
            if (timeA == null) return 1;
            if (timeB == null) return -1;
            return timeB.compareTo(timeA);
          });
          
          return list;
        });
  }

  /// Mengatur status mengetik pengguna saat ini di dalam obrolan
  Future<void> setTypingStatus(String targetUid, bool isTyping) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final chatId = _getChatId(user.uid, targetUid);
      
      await _db.collection('chats').doc(chatId).set({
        'typing': {
          user.uid: isTyping,
        }
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error setting typing status: $e');
    }
  }

  /// Mengambil aliran (Stream) dokumen obrolan tunggal untuk memantau status mengetik, dsb.
  Stream<DocumentSnapshot> getChatStream(String targetUid) {
    final user = _auth.currentUser;
    if (user == null) return const Stream.empty();
    final chatId = _getChatId(user.uid, targetUid);
    return _db.collection('chats').doc(chatId).snapshots();
  }
}

