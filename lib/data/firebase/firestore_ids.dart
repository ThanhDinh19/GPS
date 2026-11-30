import 'package:cloud_firestore/cloud_firestore.dart';

/// ID tài liệu có tính xác định (deterministic) để chống trùng lặp và để
/// Security Rules có thể tự tính lại đường dẫn.
class FirestoreIds {
  FirestoreIds._();

  /// `friendships/{a_b}` với a < b theo thứ tự chuỗi.
  static String friendship(String uidA, String uidB) {
    return uidA.compareTo(uidB) < 0 ? '${uidA}_$uidB' : '${uidB}_$uidA';
  }

  /// Hai thành viên đã sắp xếp — khớp với [friendship].
  static List<String> sortedPair(String uidA, String uidB) {
    return uidA.compareTo(uidB) < 0 ? [uidA, uidB] : [uidB, uidA];
  }

  /// `friendRequests/{from_to}` — mỗi chiều chỉ có tối đa 1 lời mời.
  static String friendRequest(String fromUid, String toUid) => '${fromUid}_$toUid';
}

/// Chuyển giá trị thời gian từ Firestore (Timestamp) hoặc DateTime về DateTime.
DateTime? readDate(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  return null;
}

double readDouble(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  return fallback;
}
