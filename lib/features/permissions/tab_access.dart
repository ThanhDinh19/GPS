import 'package:flutter/material.dart';

/// Các tab ở thanh điều hướng dưới.
///
/// [key] được admin lưu trong `users/{uid}.allowedTabs` để phân quyền. Thứ tự khai báo
/// ở đây PHẢI khớp thứ tự các nhánh trong [createRouter] (map=0, friends=1, notes=2, settings=3).
enum AppTab {
  map('map', '/map', 'Bản đồ', Icons.map_outlined, Icons.map),
  friends('friends', '/friends', 'Bạn bè', Icons.people_outline, Icons.people),
  notes('notes', '/notes', 'Ghi chú', Icons.sticky_note_2_outlined, Icons.sticky_note_2),
  settings('settings', '/settings', 'Cài đặt', Icons.settings_outlined, Icons.settings);

  const AppTab(this.key, this.location, this.label, this.icon, this.selectedIcon);

  final String key;
  final String location;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  static AppTab? fromKey(String key) {
    for (final t in values) {
      if (t.key == key) return t;
    }
    return null;
  }

  /// Tab mà một đường dẫn thuộc về (theo tiền tố), vd `/settings/profile` → settings.
  static AppTab? ofLocation(String location) {
    for (final t in values) {
      if (location == t.location || location.startsWith('${t.location}/')) return t;
    }
    return null;
  }
}

/// Tab admin có thể bật/tắt cho từng tài khoản.
const configurableTabs = [AppTab.map, AppTab.friends, AppTab.notes];

/// Tab luôn hiển thị cho mọi tài khoản (để còn vào Cài đặt, đăng xuất).
const alwaysOnTabs = [AppTab.settings];

/// Danh sách tab một tài khoản được thấy.
///
/// - [isAdmin] → thấy tất cả.
/// - [allowedKeys] null (chưa phân quyền) → thấy tất cả.
/// - Ngược lại: các tab trong [alwaysOnTabs] cộng với tab có key nằm trong [allowedKeys].
List<AppTab> visibleTabs({required List<String>? allowedKeys, required bool isAdmin}) {
  if (isAdmin || allowedKeys == null) return AppTab.values;
  final allowed = allowedKeys.toSet();
  return [
    for (final t in AppTab.values)
      if (alwaysOnTabs.contains(t) || allowed.contains(t.key)) t,
  ];
}

/// Các mục bên trong màn Cài đặt mà admin có thể bật/tắt cho từng tài khoản.
///
/// [key] được lưu trong `users/{uid}.allowedSettings`. `null` = chưa phân quyền → thấy tất cả.
enum SettingsItem {
  sharing('sharing', '/settings/sharing', 'Chia sẻ vị trí'),
  blocked('blocked', '/settings/blocked', 'Người dùng đã chặn'),
  privacy('privacy', '/privacy', 'Quyền riêng tư & Điều khoản');

  const SettingsItem(this.key, this.location, this.label);

  final String key;
  final String location;
  final String label;

  static SettingsItem? fromKey(String key) {
    for (final s in values) {
      if (s.key == key) return s;
    }
    return null;
  }

  /// Mục cài đặt mà một đường dẫn thuộc về (theo tiền tố), vd `/settings/sharing`.
  static SettingsItem? ofLocation(String location) {
    for (final s in values) {
      if (location == s.location || location.startsWith('${s.location}/')) return s;
    }
    return null;
  }
}

/// Mục cài đặt admin có thể bật/tắt (hiện tại là tất cả).
const configurableSettings = SettingsItem.values;

/// Một tài khoản có được xem mục cài đặt [item] không.
///
/// - [isAdmin] hoặc [allowedKeys] null (chưa phân quyền) → được xem tất cả.
/// - Ngược lại: chỉ khi key của mục nằm trong [allowedKeys].
bool canSeeSetting(
  SettingsItem item, {
  required List<String>? allowedKeys,
  required bool isAdmin,
}) {
  if (isAdmin || allowedKeys == null) return true;
  return allowedKeys.contains(item.key);
}
