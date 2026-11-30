import '../firebase/firestore_ids.dart';

/// Quan hệ bạn bè đã được chấp nhận — `friendships/{uidA_uidB}`.
class Friendship {
  const Friendship({required this.id, required this.members, this.createdAt});

  final String id;
  final List<String> members;
  final DateTime? createdAt;

  String otherUid(String myUid) =>
      members.firstWhere((m) => m != myUid, orElse: () => myUid);

  factory Friendship.fromMap(String id, Map<String, dynamic> data) {
    return Friendship(
      id: id,
      members: List<String>.from(data['members'] as List? ?? const []),
      createdAt: readDate(data['createdAt']),
    );
  }
}
