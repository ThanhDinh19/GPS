import '../firebase/firestore_ids.dart';

/// Hồ sơ công khai — `users/{uid}`.
class AppUser {
  const AppUser({
    required this.uid,
    required this.username,
    required this.displayName,
    this.photoUrl,
    this.createdAt,
    this.lastSeenAt,
    this.allowedTabs,
    this.allowedSettings,
  });

  final String uid;
  final String username;
  final String displayName;
  final String? photoUrl;
  final DateTime? createdAt;
  final DateTime? lastSeenAt;

  /// Các key tab admin cho phép tài khoản này xem (vd `['map','notes']`).
  /// `null` = chưa phân quyền → thấy tất cả tab.
  final List<String>? allowedTabs;

  /// Các key mục Cài đặt admin cho phép tài khoản này xem (vd `['sharing','privacy']`).
  /// `null` = chưa phân quyền → thấy tất cả mục.
  final List<String>? allowedSettings;

  factory AppUser.fromMap(String uid, Map<String, dynamic> data) {
    final tabs = data['allowedTabs'];
    final settings = data['allowedSettings'];
    return AppUser(
      uid: uid,
      username: (data['username'] as String?) ?? '',
      displayName: (data['displayName'] as String?) ?? '',
      photoUrl: data['photoUrl'] as String?,
      createdAt: readDate(data['createdAt']),
      lastSeenAt: readDate(data['lastSeenAt']),
      allowedTabs: tabs is List ? tabs.whereType<String>().toList() : null,
      allowedSettings: settings is List ? settings.whereType<String>().toList() : null,
    );
  }

  /// Tên để hiển thị; rơi về username nếu chưa có tên.
  String get name => displayName.trim().isNotEmpty ? displayName.trim() : username;

  /// Tối đa 2 chữ cái đầu (dùng cho avatar mặc định và marker bản đồ).
  String get initials {
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.prefix(2).toUpperCase();
    return (parts.first.prefix(1) + parts.last.prefix(1)).toUpperCase();
  }

  AppUser copyWith({String? displayName, String? photoUrl}) {
    return AppUser(
      uid: uid,
      username: username,
      displayName: displayName ?? this.displayName,
      photoUrl: photoUrl ?? this.photoUrl,
      createdAt: createdAt,
      lastSeenAt: lastSeenAt,
      allowedTabs: allowedTabs,
      allowedSettings: allowedSettings,
    );
  }
}

extension on String {
  /// Lấy [n] ký tự đầu, an toàn với chuỗi ngắn hơn.
  String prefix(int n) => length <= n ? this : substring(0, n);
}
