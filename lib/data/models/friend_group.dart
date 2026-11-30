/// Nhóm bạn do người dùng tự đặt (vd: "Gia đình", "Đồng nghiệp") để chia sẻ vị trí nhanh.
/// Lưu trong `friendGroups/{uid}` — chỉ chủ sở hữu đọc/ghi.
class FriendGroup {
  const FriendGroup({required this.id, required this.name, required this.members});

  static const maxGroups = 20;
  static const maxMembers = 200;

  final String id;
  final String name;
  final List<String> members;

  factory FriendGroup.fromMap(Map<String, dynamic> data) {
    return FriendGroup(
      id: data['id'] as String? ?? '',
      name: data['name'] as String? ?? '',
      members: List<String>.from(data['members'] as List? ?? const []),
    );
  }

  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'members': members};

  FriendGroup copyWith({String? name, List<String>? members}) =>
      FriendGroup(id: id, name: name ?? this.name, members: members ?? this.members);

  static String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
}
