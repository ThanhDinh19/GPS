import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/logger.dart';

/// Xóa toàn bộ dữ liệu của một tài khoản (quyền riêng tư — mục 7 kế hoạch).
class AccountRepository {
  AccountRepository(this._db, this._storage);

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  /// Xóa dữ liệu Firestore + Storage của [uid]. Gọi TRƯỚC khi xóa tài khoản Auth
  /// (sau khi xóa Auth thì không còn quyền ghi).
  Future<void> deleteUserData({required String uid, required String? username}) async {
    final refs = <DocumentReference>[
      _db.collection(Collections.locations).doc(uid),
      _db.collection(Collections.locationSharing).doc(uid),
      _db.collection(Collections.fcmTokens).doc(uid),
      _db.collection(Collections.friendGroups).doc(uid),
    ];

    final friendships = await _db
        .collection(Collections.friendships)
        .where('members', arrayContains: uid)
        .get();
    refs.addAll(friendships.docs.map((d) => d.reference));

    final outgoing = await _db
        .collection(Collections.friendRequests)
        .where('fromUid', isEqualTo: uid)
        .get();
    final incoming = await _db
        .collection(Collections.friendRequests)
        .where('toUid', isEqualTo: uid)
        .get();
    refs.addAll(outgoing.docs.map((d) => d.reference));
    refs.addAll(incoming.docs.map((d) => d.reference));

    final blocked = await _db
        .collection(Collections.blocks)
        .doc(uid)
        .collection(Collections.blockedSub)
        .get();
    refs.addAll(blocked.docs.map((d) => d.reference));

    // Hồ sơ và username xóa cuối cùng.
    if (username != null && username.isNotEmpty) {
      refs.add(_db.collection(Collections.usernames).doc(username));
    }
    refs.add(_db.collection(Collections.users).doc(uid));

    // Firestore batch tối đa 500 thao tác.
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      for (final ref in refs.skip(i).take(400)) {
        batch.delete(ref);
      }
      await batch.commit();
    }

    try {
      await _storage.ref('avatars/$uid/avatar.jpg').delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') {
        AppLogger.warn('Account', 'Không xóa được avatar', e);
      }
    }
  }
}
