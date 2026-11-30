import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/logger.dart';
import '../firebase/firestore_ids.dart';
import '../models/friend_group.dart';
import '../models/friend_request.dart';
import '../models/friendship.dart';
import '../models/sharing_settings.dart';

enum SendRequestResult {
  /// Đã gửi lời mời mới (hoặc gửi lại sau khi bị từ chối/hủy).
  sent,

  /// Người kia đã gửi lời mời cho mình trước → tự động chấp nhận, trở thành bạn bè.
  becameFriends,
}

/// Lời mời kết bạn, quan hệ bạn bè và danh sách chặn.
class FriendRepository {
  FriendRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection(Collections.friendRequests);
  CollectionReference<Map<String, dynamic>> get _friendships =>
      _db.collection(Collections.friendships);
  CollectionReference<Map<String, dynamic>> _blocked(String uid) =>
      _db.collection(Collections.blocks).doc(uid).collection(Collections.blockedSub);

  // ---------------- Streams ----------------

  Stream<List<Friendship>> watchFriendships(String uid) {
    return _friendships.where('members', arrayContains: uid).snapshots().map(
          (s) => s.docs.map((d) => Friendship.fromMap(d.id, d.data())).toList(),
        );
  }

  Stream<List<FriendRequest>> watchIncoming(String uid) {
    return _requests
        .where('toUid', isEqualTo: uid)
        .where('status', isEqualTo: FriendRequestStatus.pending.name)
        .snapshots()
        .map(_mapRequests);
  }

  Stream<List<FriendRequest>> watchOutgoing(String uid) {
    return _requests
        .where('fromUid', isEqualTo: uid)
        .where('status', isEqualTo: FriendRequestStatus.pending.name)
        .snapshots()
        .map(_mapRequests);
  }

  Stream<List<String>> watchBlocked(String uid) {
    return _blocked(uid).snapshots().map((s) => s.docs.map((d) => d.id).toList());
  }

  List<FriendRequest> _mapRequests(QuerySnapshot<Map<String, dynamic>> s) {
    final list = s.docs.map((d) => FriendRequest.fromMap(d.id, d.data())).toList();
    list.sort((a, b) => (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0)));
    return list;
  }

  // ---------------- Lời mời ----------------

  /// Gửi lời mời. Xử lý trong transaction để tránh trùng lặp và race condition:
  /// - Không tự gửi cho chính mình.
  /// - Đã là bạn bè → báo lỗi.
  /// - Người kia đã gửi lời mời cho mình → tự động chấp nhận.
  /// - Đã có lời mời đang chờ → không tạo thêm.
  Future<SendRequestResult> sendRequest({required String me, required String other}) async {
    if (me == other) {
      throw const AppException('Bạn không thể gửi lời mời cho chính mình.');
    }
    final myBlock = await _blocked(me).doc(other).get();
    if (myBlock.exists) {
      throw const AppException('Bạn đang chặn người này. Hãy bỏ chặn trước khi gửi lời mời.');
    }

    final friendshipRef = _friendships.doc(FirestoreIds.friendship(me, other));
    final myRequestRef = _requests.doc(FirestoreIds.friendRequest(me, other));
    final reverseRef = _requests.doc(FirestoreIds.friendRequest(other, me));

    try {
      return await _db.runTransaction((tx) async {
        final friendship = await tx.get(friendshipRef);
        if (friendship.exists) {
          throw const AppException('Hai bạn đã là bạn bè.');
        }
        final reverse = await tx.get(reverseRef);
        final mine = await tx.get(myRequestRef);

        if (reverse.exists && reverse.data()?['status'] == FriendRequestStatus.pending.name) {
          _acceptInTx(tx, me: me, other: other, requestRef: reverseRef);
          if (mine.exists && mine.data()?['status'] == FriendRequestStatus.pending.name) {
            tx.update(myRequestRef, _statusUpdate(FriendRequestStatus.cancelled));
          }
          return SendRequestResult.becameFriends;
        }

        if (mine.exists) {
          if (mine.data()?['status'] == FriendRequestStatus.pending.name) {
            throw const AppException('Bạn đã gửi lời mời cho người này rồi.');
          }
          // Gửi lại sau khi đã bị từ chối / tự hủy trước đó.
          tx.update(myRequestRef, {
            'status': FriendRequestStatus.pending.name,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          tx.set(myRequestRef, {
            'fromUid': me,
            'toUid': other,
            'status': FriendRequestStatus.pending.name,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
        return SendRequestResult.sent;
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        // Rules từ chối: người kia đã chặn mình hoặc tài khoản không tồn tại.
        throw const AppException('Không thể gửi lời mời tới người dùng này.');
      }
      rethrow;
    }
  }

  /// Chấp nhận: cập nhật lời mời + tạo friendship trong cùng transaction.
  Future<void> acceptRequest({required String me, required FriendRequest request}) async {
    if (request.toUid != me) {
      throw const AppException('Lời mời không hợp lệ.');
    }
    final requestRef = _requests.doc(request.id);
    final reverseRef = _requests.doc(FirestoreIds.friendRequest(me, request.fromUid));
    await _db.runTransaction((tx) async {
      final current = await tx.get(requestRef);
      final reverse = await tx.get(reverseRef);
      if (!current.exists || current.data()?['status'] != FriendRequestStatus.pending.name) {
        throw const AppException('Lời mời không còn hiệu lực.');
      }
      _acceptInTx(tx, me: me, other: request.fromUid, requestRef: requestRef);
      if (reverse.exists && reverse.data()?['status'] == FriendRequestStatus.pending.name) {
        tx.update(reverseRef, _statusUpdate(FriendRequestStatus.cancelled));
      }
    });
  }

  void _acceptInTx(
    Transaction tx, {
    required String me,
    required String other,
    required DocumentReference<Map<String, dynamic>> requestRef,
  }) {
    tx.update(requestRef, _statusUpdate(FriendRequestStatus.accepted));
    tx.set(_friendships.doc(FirestoreIds.friendship(me, other)), {
      'members': FirestoreIds.sortedPair(me, other),
      'status': 'accepted',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> declineRequest(FriendRequest request) =>
      _requests.doc(request.id).update(_statusUpdate(FriendRequestStatus.declined));

  Future<void> cancelRequest(FriendRequest request) =>
      _requests.doc(request.id).update(_statusUpdate(FriendRequestStatus.cancelled));

  Map<String, dynamic> _statusUpdate(FriendRequestStatus status) => {
        'status': status.name,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  // ---------------- Bạn bè & chặn ----------------

  /// Hủy kết bạn. Security Rules tự thu hồi quyền xem vị trí ngay khi friendship bị xóa.
  Future<void> unfriend({required String me, required String other}) async {
    await _friendships.doc(FirestoreIds.friendship(me, other)).delete();
    await _removeViewer(me, other);
  }

  /// Chặn: xóa quan hệ bạn bè, lời mời 2 chiều và ghi vào danh sách chặn.
  Future<void> block({required String me, required String other}) async {
    final batch = _db.batch()
      ..set(_blocked(me).doc(other), {'createdAt': FieldValue.serverTimestamp()})
      ..delete(_friendships.doc(FirestoreIds.friendship(me, other)))
      ..delete(_requests.doc(FirestoreIds.friendRequest(me, other)))
      ..delete(_requests.doc(FirestoreIds.friendRequest(other, me)));
    await batch.commit();
    await _removeViewer(me, other);
  }

  Future<void> unblock({required String me, required String other}) =>
      _blocked(me).doc(other).delete();

  /// Bỏ [other] khỏi cấu hình chia sẻ (chọn lẻ + mọi nhóm) của [me].
  ///
  /// Không bắt buộc cho bảo mật — Security Rules đã chặn ngay khi friendship bị xóa —
  /// nhưng bảo đảm nếu kết bạn lại sau này, người đó KHÔNG tự động được xem lại.
  /// Lỗi (vd: đang offline) chỉ được ghi log.
  Future<void> _removeViewer(String me, String other) async {
    final sharingRef = _db.collection(Collections.locationSharing).doc(me);
    final groupsRef = _db.collection(Collections.friendGroups).doc(me);
    try {
      await _db.runTransaction((tx) async {
        final sharingSnap = await tx.get(sharingRef);
        final groupsSnap = await tx.get(groupsRef);

        final sharingData = sharingSnap.data();
        if (sharingData != null) {
          final s = SharingSettings.fromMap(sharingData);
          tx.update(sharingRef, {
            'allowedViewerUids': s.allowedViewerUids.where((u) => u != other).toList(),
            'selectedUids': s.selectedUids.where((u) => u != other).toList(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }

        final rawGroups = groupsSnap.data()?['groups'] as List?;
        if (rawGroups != null) {
          var changed = false;
          final updated = rawGroups.whereType<Map>().map((m) {
            final group = FriendGroup.fromMap(Map<String, dynamic>.from(m));
            if (!group.members.contains(other)) return group.toMap();
            changed = true;
            return group.copyWith(members: group.members.where((u) => u != other).toList()).toMap();
          }).toList();
          if (changed) {
            tx.update(groupsRef, {'groups': updated, 'updatedAt': FieldValue.serverTimestamp()});
          }
        }
      });
    } catch (e) {
      AppLogger.warn('Friends', 'Chưa dọn được cấu hình chia sẻ sau khi hủy kết bạn/chặn', e);
    }
  }
}
