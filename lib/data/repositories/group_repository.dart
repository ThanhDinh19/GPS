import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../models/friend_group.dart';

/// Nhóm bạn — `friendGroups/{uid}` (một tài liệu chứa danh sách nhóm, chỉ chủ sở hữu).
class GroupRepository {
  GroupRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _ref(String uid) =>
      _db.collection(Collections.friendGroups).doc(uid);

  Stream<List<FriendGroup>> watchGroups(String uid) {
    return _ref(uid).snapshots().map((snap) {
      final raw = snap.data()?['groups'] as List? ?? const [];
      return raw
          .whereType<Map>()
          .map((m) => FriendGroup.fromMap(Map<String, dynamic>.from(m)))
          .where((g) => g.id.isNotEmpty)
          .toList();
    });
  }

  Future<void> saveGroups(String uid, List<FriendGroup> groups) {
    return _ref(uid).set({
      'groups': groups.map((g) => g.toMap()).toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
