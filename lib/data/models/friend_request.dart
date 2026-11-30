import '../firebase/firestore_ids.dart';

enum FriendRequestStatus {
  pending,
  accepted,
  declined,
  cancelled;

  static FriendRequestStatus parse(Object? value) {
    return FriendRequestStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => FriendRequestStatus.pending,
    );
  }
}

/// Lời mời kết bạn — `friendRequests/{fromUid_toUid}`.
class FriendRequest {
  const FriendRequest({
    required this.id,
    required this.fromUid,
    required this.toUid,
    required this.status,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String fromUid;
  final String toUid;
  final FriendRequestStatus status;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isPending => status == FriendRequestStatus.pending;

  /// Uid của người còn lại so với [myUid].
  String otherUid(String myUid) => fromUid == myUid ? toUid : fromUid;

  factory FriendRequest.fromMap(String id, Map<String, dynamic> data) {
    return FriendRequest(
      id: id,
      fromUid: data['fromUid'] as String? ?? '',
      toUid: data['toUid'] as String? ?? '',
      status: FriendRequestStatus.parse(data['status']),
      createdAt: readDate(data['createdAt']),
      updatedAt: readDate(data['updatedAt']),
    );
  }
}
