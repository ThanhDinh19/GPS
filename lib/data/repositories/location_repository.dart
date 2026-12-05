import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../models/sharing_settings.dart';
import '../models/user_location.dart';
import '../../features/location_sharing/domain/location_sample.dart';

/// Vị trí mới nhất (`locations/{uid}`) và cấu hình chia sẻ (`locationSharing/{uid}`).
class LocationRepository {
  LocationRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _locationRef(String uid) =>
      _db.collection(Collections.locations).doc(uid);
  DocumentReference<Map<String, dynamic>> _sharingRef(String uid) =>
      _db.collection(Collections.locationSharing).doc(uid);

  // ---------------- Cấu hình chia sẻ ----------------

  Stream<SharingSettings> watchSharing(String uid) {
    return _sharingRef(uid).snapshots().map((snap) {
      final data = snap.data();
      // Chưa có cấu hình → hiển thị MẶC ĐỊNH BẬT (controller sẽ tạo document tương ứng).
      return data == null ? SharingSettings.defaultOn : SharingSettings.fromMap(data);
    });
  }

  /// Đọc một lần cấu hình chia sẻ; `null` nếu tài khoản chưa có document.
  Future<SharingSettings?> getSharing(String uid) async {
    final snap = await _sharingRef(uid).get();
    final data = snap.data();
    return data == null ? null : SharingSettings.fromMap(data);
  }

  Future<void> saveSharing(String uid, SharingSettings settings) {
    return _sharingRef(uid).set({
      ...settings.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ---------------- Vị trí ----------------

  /// Ghi vị trí mới nhất (ghi đè, không lưu lịch sử).
  ///
  /// Firestore có hàng đợi ghi offline lưu trên đĩa: khi mất mạng, lệnh ghi được
  /// giữ lại và tự đồng bộ khi có mạng. Future chỉ hoàn tất khi server xác nhận.
  Future<void> uploadLocation(String uid, LocationSample sample) {
    return _locationRef(uid).set({
      'latitude': sample.latitude,
      'longitude': sample.longitude,
      'accuracy': sample.accuracy,
      'capturedAt': Timestamp.fromDate(sample.timestamp),
      'updatedAt': FieldValue.serverTimestamp(),
      'sharingEnabled': true,
    });
  }

  /// Xóa vị trí khi tắt chia sẻ (chính sách: không giữ vị trí khi không chia sẻ).
  Future<void> deleteLocation(String uid) => _locationRef(uid).delete();

  /// Lắng nghe vị trí của một người bạn. Stream báo lỗi `permission-denied`
  /// nếu người đó không chia sẻ cho mình (Security Rules từ chối).
  Stream<UserLocation?> watchLocation(String uid) {
    return _locationRef(uid).snapshots().map((snap) {
      final data = snap.data();
      return data == null ? null : UserLocation.fromMap(uid, data);
    });
  }
}
