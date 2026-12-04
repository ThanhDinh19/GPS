/// Hằng số dùng chung toàn app.
class AppConstants {
  AppConstants._();

  static const appName = 'Notes';

  /// Tài khoản quản trị: được toàn quyền và có thể phân quyền tab cho người khác.
  /// Đăng ký một lần bằng email này để trở thành admin (xem docs/phan-quyen.md).
  static const adminEmail = 'admin@gmail.com';

  /// Bật bằng `--dart-define=USE_EMULATOR=true` để chạy với Firebase Emulator
  /// (môi trường dev/test, không cần Firebase project thật).
  static const useEmulator = bool.fromEnvironment('USE_EMULATOR');

  /// Host của Firebase Emulator. Android emulator truy cập máy host qua 10.0.2.2.
  static const emulatorHost = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
}

/// Tên collection Firestore — xem `docs/ke_hoach_app_dinh_vi_ban_be_flutter.md` mục 5.
class Collections {
  Collections._();

  static const users = 'users';
  static const usernames = 'usernames';
  static const friendRequests = 'friendRequests';
  static const friendships = 'friendships';
  static const locations = 'locations';
  static const locationSharing = 'locationSharing';
  static const blocks = 'blocks';
  static const blockedSub = 'blocked';
  static const fcmTokens = 'fcmTokens';
  static const friendGroups = 'friendGroups';
  static const notes = 'notes';
  static const noteItems = 'items';
}

/// Tham số cập nhật vị trí (mục 8 của kế hoạch). Đây là tham số thử nghiệm —
/// hệ điều hành có thể không cung cấp vị trí đúng lịch.
class TrackingConfig {
  TrackingConfig._();

  /// Khoảng cách tối thiểu giữa 2 lần gửi khi đang di chuyển.
  static const movingDistanceMeters = 25.0;

  /// Không gửi dày hơn khoảng này (chống ghi Firestore liên tục).
  static const minUploadInterval = Duration(seconds: 15);

  /// Khi đứng yên: vẫn gửi "nhịp tim" để bạn bè biết vị trí còn mới.
  static const stationaryUploadInterval = Duration(minutes: 2);

  /// Vị trí có sai số lớn hơn ngưỡng này bị coi là kém chính xác.
  static const maxGoodAccuracyMeters = 100.0;

  /// Nếu quá lâu không có vị trí tốt, chấp nhận gửi vị trí kém chính xác
  /// (kèm accuracy để người xem biết).
  static const poorAccuracyFallback = Duration(minutes: 5);

  /// Khoảng thời gian yêu cầu cập nhật từ GPS (Android).
  static const gpsInterval = Duration(seconds: 10);

  /// Ngưỡng hiển thị trạng thái vị trí của bạn bè.
  static const liveThreshold = Duration(minutes: 3);
  static const staleThreshold = Duration(minutes: 30);
}
