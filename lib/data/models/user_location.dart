import '../../core/constants/app_constants.dart';
import '../firebase/firestore_ids.dart';

enum LocationFreshness {
  /// Vừa cập nhật — "Đang cập nhật".
  live,

  /// Cập nhật cách đây một lúc.
  recent,

  /// Đã lâu không cập nhật — có thể đã mất mạng, tắt máy hoặc app bị dừng.
  stale,
}

/// Vị trí mới nhất — `locations/{uid}` (không lưu lịch sử).
class UserLocation {
  const UserLocation({
    required this.uid,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.capturedAt,
    this.updatedAt,
  });

  final String uid;
  final double latitude;
  final double longitude;

  /// Bán kính sai số ước tính (mét).
  final double accuracy;

  /// Thời điểm thiết bị đo được vị trí (dùng để hiển thị "cập nhật X phút trước").
  final DateTime capturedAt;

  /// Thời điểm server nhận (có thể trễ hơn [capturedAt] nếu gửi từ hàng đợi offline).
  final DateTime? updatedAt;

  bool get isPoorAccuracy => accuracy > TrackingConfig.maxGoodAccuracyMeters;

  LocationFreshness freshness([DateTime? now]) {
    final age = (now ?? DateTime.now()).difference(capturedAt);
    if (age <= TrackingConfig.liveThreshold) return LocationFreshness.live;
    if (age <= TrackingConfig.staleThreshold) return LocationFreshness.recent;
    return LocationFreshness.stale;
  }

  factory UserLocation.fromMap(String uid, Map<String, dynamic> data) {
    final updatedAt = readDate(data['updatedAt']);
    return UserLocation(
      uid: uid,
      latitude: readDouble(data['latitude']),
      longitude: readDouble(data['longitude']),
      accuracy: readDouble(data['accuracy'], 9999),
      capturedAt: readDate(data['capturedAt']) ?? updatedAt ?? DateTime.now(),
      updatedAt: updatedAt,
    );
  }
}
