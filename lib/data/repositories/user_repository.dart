import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exception.dart';
import '../models/app_user.dart';

/// Hồ sơ người dùng, username duy nhất, tìm kiếm, avatar và FCM token.
class UserRepository {
  UserRepository(this._db, this._storage);

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  /// Cache hồ sơ người khác (giảm số lần đọc Firestore).
  final Map<String, AppUser> _cache = {};

  CollectionReference<Map<String, dynamic>> get _users => _db.collection(Collections.users);

  Stream<AppUser?> watchUser(String uid) {
    return _users
        .doc(uid)
        // includeMetadataChanges: cần nhận cả sự kiện "server xác nhận" (fromCache → false).
        // Nếu cache đã ghi nhận "không tồn tại" từ lần mở trước, server trả về y hệt nên
        // KHÔNG có sự kiện mới nếu thiếu cờ này → app kẹt ở màn chờ mãi mãi.
        .snapshots(includeMetadataChanges: true)
        // "Không tồn tại" từ cache (offline / chưa xác nhận) — bỏ qua để không kết luận
        // nhầm là người dùng chưa có hồ sơ; chờ server xác nhận.
        .where((snap) => snap.exists || !snap.metadata.isFromCache)
        .map((snap) {
      final data = snap.data();
      if (data == null) return null;
      final user = AppUser.fromMap(uid, data);
      _cache[uid] = user;
      return user;
    });
  }

  AppUser? cached(String uid) => _cache[uid];

  /// Tất cả hồ sơ (dùng cho màn Phân quyền của admin).
  Stream<List<AppUser>> watchAllUsers() {
    return _users.orderBy('displayName').snapshots().map(
          (snap) => snap.docs.map((d) => AppUser.fromMap(d.id, d.data())).toList(),
        );
  }

  /// Admin đặt danh sách tab được phép cho một tài khoản.
  Future<void> setAllowedTabs(String uid, List<String> tabs) async {
    await _users.doc(uid).update({'allowedTabs': tabs});
    _cache.remove(uid);
  }

  /// Admin đặt danh sách mục Cài đặt được phép cho một tài khoản.
  Future<void> setAllowedSettings(String uid, List<String> settings) async {
    await _users.doc(uid).update({'allowedSettings': settings});
    _cache.remove(uid);
  }

  Future<AppUser?> getUser(String uid, {bool forceRefresh = false}) async {
    if (!forceRefresh && _cache.containsKey(uid)) return _cache[uid];
    final snap = await _users.doc(uid).get();
    final data = snap.data();
    if (data == null) return null;
    return _cache[uid] = AppUser.fromMap(uid, data);
  }

  Future<Map<String, AppUser>> getUsers(Iterable<String> uids) async {
    final result = <String, AppUser>{};
    await Future.wait(uids.toSet().map((uid) async {
      try {
        final user = await getUser(uid);
        if (user != null) result[uid] = user;
      } catch (_) {
        // Bỏ qua hồ sơ không đọc được (vd: tài khoản đã bị xóa).
      }
    }));
    return result;
  }

  void clearCache() => _cache.clear();

  /// Tạo hồ sơ + giữ chỗ username trong một transaction để bảo đảm username duy nhất.
  Future<void> createProfile({
    required String uid,
    required String username,
    required String displayName,
  }) async {
    final usernameRef = _db.collection(Collections.usernames).doc(username);
    final userRef = _users.doc(uid);
    await _db.runTransaction((tx) async {
      final existing = await tx.get(usernameRef);
      if (existing.exists && existing.data()?['uid'] != uid) {
        throw const AppException('Username này đã có người dùng. Hãy chọn username khác.',
            code: 'username-taken');
      }
      tx.set(usernameRef, {'uid': uid});
      tx.set(userRef, {
        'uid': uid,
        'username': username,
        'displayName': displayName.trim(),
        'photoUrl': null,
        'createdAt': FieldValue.serverTimestamp(),
        'lastSeenAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> updateProfile(String uid, {String? displayName, String? photoUrl}) async {
    final data = <String, dynamic>{
      if (displayName != null) 'displayName': displayName.trim(),
      if (photoUrl != null) 'photoUrl': photoUrl,
    };
    if (data.isEmpty) return;
    await _users.doc(uid).update(data);
    _cache.remove(uid);
  }

  /// Tải ảnh đại diện lên Storage: `avatars/{uid}/avatar.jpg`.
  Future<String> uploadAvatar(String uid, Uint8List bytes) async {
    final ref = _storage.ref('avatars/$uid/avatar.jpg');
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  Future<void> touchLastSeen(String uid) async {
    await _users.doc(uid).update({'lastSeenAt': FieldValue.serverTimestamp()});
  }

  /// Tìm theo tiền tố username (không phân biệt hoa thường vì username luôn viết thường).
  Future<List<AppUser>> searchByUsername(String query, {int limit = 20}) async {
    final q = query.trim().toLowerCase().replaceAll('@', '');
    if (q.isEmpty) return [];
    final snap = await _users
        .where('username', isGreaterThanOrEqualTo: q)
        .where('username', isLessThan: '$q')
        .limit(limit)
        .get();
    return snap.docs.map((d) {
      final user = AppUser.fromMap(d.id, d.data());
      _cache[d.id] = user;
      return user;
    }).toList();
  }

  // ---------------- FCM tokens (chỉ chủ sở hữu đọc/ghi) ----------------

  Future<void> saveFcmToken(String uid, String token) async {
    await _db.collection(Collections.fcmTokens).doc(uid).set({
      'tokens': FieldValue.arrayUnion([token]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> removeFcmToken(String uid, String token) async {
    await _db.collection(Collections.fcmTokens).doc(uid).set({
      'tokens': FieldValue.arrayRemove([token]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
