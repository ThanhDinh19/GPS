import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../../../core/utils/logger.dart';

/// Mức quyền vị trí hiện tại, đã quy về các trường hợp UI cần xử lý.
enum LocationAccess {
  unknown,

  /// Chưa cấp / bị từ chối nhưng vẫn có thể hỏi lại.
  denied,

  /// Bị từ chối vĩnh viễn — chỉ có thể bật lại trong Cài đặt hệ thống.
  deniedForever,

  /// Chỉ khi đang dùng app.
  whileInUse,

  /// Luôn cho phép (cần cho cập nhật nền).
  always,
}

/// Theo dõi & xin quyền: vị trí (foreground/background), dịch vụ GPS, thông báo.
/// Không tự xin quyền khi khởi động — chỉ xin khi người dùng bật tính năng cần quyền đó.
class PermissionController extends ChangeNotifier {
  LocationAccess _access = LocationAccess.unknown;
  bool _serviceEnabled = true;
  bool _notificationsGranted = true;

  LocationAccess get access => _access;
  bool get serviceEnabled => _serviceEnabled;
  bool get notificationsGranted => _notificationsGranted;

  bool get hasForeground =>
      _access == LocationAccess.whileInUse || _access == LocationAccess.always;
  bool get hasBackground => _access == LocationAccess.always;

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Đọc lại trạng thái (gọi khi app quay lại foreground — người dùng có thể đã đổi trong Cài đặt).
  Future<void> refresh() async {
    try {
      _serviceEnabled = await Geolocator.isLocationServiceEnabled();
      _access = _map(await Geolocator.checkPermission());
      if (_isMobile) {
        _notificationsGranted = await ph.Permission.notification.isGranted;
      }
    } catch (e) {
      AppLogger.warn('Permission', 'Không đọc được trạng thái quyền', e);
    }
    notifyListeners();
  }

  /// Xin quyền vị trí khi đang dùng app.
  Future<LocationAccess> requestForeground() async {
    try {
      final current = await Geolocator.checkPermission();
      if (current == LocationPermission.denied) {
        _access = _map(await Geolocator.requestPermission());
      } else {
        _access = _map(current);
      }
    } catch (e) {
      AppLogger.warn('Permission', 'Xin quyền vị trí thất bại', e);
    }
    notifyListeners();
    return _access;
  }

  /// Xin quyền vị trí nền ("Luôn cho phép"). Phải có quyền foreground trước.
  /// Android 11+ sẽ mở trang Cài đặt của app để người dùng chọn "Luôn cho phép".
  Future<LocationAccess> requestBackground() async {
    if (!hasForeground) {
      await requestForeground();
      if (!hasForeground) return _access;
    }
    try {
      await ph.Permission.locationAlways.request();
    } catch (e) {
      AppLogger.warn('Permission', 'Xin quyền vị trí nền thất bại', e);
    }
    await refresh();
    return _access;
  }

  /// Android 13+ / iOS: quyền hiển thị thông báo (thông báo trạng thái chia sẻ, lời mời kết bạn).
  Future<bool> requestNotifications() async {
    if (!_isMobile) return true;
    try {
      _notificationsGranted = (await ph.Permission.notification.request()).isGranted;
    } catch (e) {
      AppLogger.warn('Permission', 'Xin quyền thông báo thất bại', e);
    }
    notifyListeners();
    return _notificationsGranted;
  }

  Future<void> openAppSettings() => Geolocator.openAppSettings();
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();

  static LocationAccess _map(LocationPermission p) {
    switch (p) {
      case LocationPermission.always:
        return LocationAccess.always;
      case LocationPermission.whileInUse:
        return LocationAccess.whileInUse;
      case LocationPermission.deniedForever:
        return LocationAccess.deniedForever;
      case LocationPermission.denied:
        return LocationAccess.denied;
      case LocationPermission.unableToDetermine:
        return LocationAccess.unknown;
    }
  }
}
