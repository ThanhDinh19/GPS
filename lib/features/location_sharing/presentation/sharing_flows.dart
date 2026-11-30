import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/extensions/context_extensions.dart';
import '../application/permission_controller.dart';
import '../application/sharing_controller.dart';

/// Các luồng xin quyền + bật/tắt chia sẻ. Luôn giải thích TRƯỚC khi hệ điều hành hỏi quyền.
class SharingFlows {
  SharingFlows._();

  static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Xin quyền vị trí foreground (có giải thích). Trả về `true` nếu đã có quyền.
  static Future<bool> ensureForegroundPermission(BuildContext context) async {
    final permissions = context.read<PermissionController>();
    await permissions.refresh();
    if (permissions.hasForeground) return true;
    if (!context.mounted) return false;

    if (permissions.access == LocationAccess.deniedForever) {
      await _openSettingsDialog(
        context,
        title: 'Quyền vị trí đang bị chặn',
        message:
            'Bạn đã từ chối quyền vị trí. Hãy mở Cài đặt › Quyền › Vị trí và chọn "Cho phép khi dùng ứng dụng".',
      );
      return false;
    }

    final proceed = await context.confirm(
      title: 'Cho phép truy cập vị trí',
      message: 'FriendMap dùng vị trí để hiển thị bạn trên bản đồ và — chỉ khi bạn bật chia sẻ — '
          'gửi vị trí mới nhất cho những bạn bè bạn cho phép. FriendMap không lưu lịch sử di chuyển.',
      confirmText: 'Tiếp tục',
    );
    if (!proceed || !context.mounted) return false;

    final access = await permissions.requestForeground();
    if (!context.mounted) return false;
    if (access == LocationAccess.deniedForever) {
      await _openSettingsDialog(
        context,
        title: 'Cần quyền vị trí',
        message: 'Hãy mở Cài đặt và cấp quyền vị trí cho FriendMap.',
      );
    } else if (!permissions.hasForeground) {
      context.showSnack('Cần quyền vị trí để dùng tính năng này');
    }
    return permissions.hasForeground;
  }

  static Future<void> enableSharing(BuildContext context) async {
    final sharing = context.read<SharingController>();
    final permissions = context.read<PermissionController>();
    if (!await ensureForegroundPermission(context) || !context.mounted) return;

    if (!permissions.serviceEnabled) {
      final open = await context.confirm(
        title: 'GPS đang tắt',
        message: 'Bật dịch vụ vị trí (GPS) để FriendMap có thể lấy vị trí của bạn.',
        confirmText: 'Mở cài đặt',
      );
      if (open) await permissions.openLocationSettings();
      if (!context.mounted) return;
    }

    await context.runGuarded(() async {
      final synced = await sharing.setSharingEnabled(true);
      if (!context.mounted) return;
      context.showSnack(synced
          ? 'Đã bật chia sẻ vị trí'
          : 'Đã bật chia sẻ — sẽ đồng bộ khi có mạng');
    });
  }

  static Future<void> disableSharing(BuildContext context) async {
    final sharing = context.read<SharingController>();
    await context.runGuarded(() async {
      final synced = await sharing.setSharingEnabled(false);
      if (!context.mounted) return;
      context.showSnack(synced
          ? 'Đã tắt chia sẻ và xóa vị trí của bạn khỏi máy chủ'
          : 'Đã tắt chia sẻ — sẽ đồng bộ khi có mạng');
    });
  }

  /// Bật cập nhật nền: giải thích → quyền thông báo → quyền "Luôn cho phép".
  static Future<void> enableBackground(BuildContext context) async {
    final sharing = context.read<SharingController>();
    final permissions = context.read<PermissionController>();
    if (!await ensureForegroundPermission(context) || !context.mounted) return;

    if (!permissions.hasBackground) {
      final proceed = await context.confirm(
        title: 'Cập nhật khi chạy nền',
        message: _isAndroid
            ? 'Để tiếp tục gửi vị trí khi bạn thoát app hoặc khóa màn hình, FriendMap cần quyền vị trí '
                '"Cho phép mọi lúc".\n\nỞ màn hình tiếp theo, chọn Quyền › Vị trí › "Cho phép mọi lúc". '
                'Khi chia sẻ chạy nền, điện thoại luôn hiển thị một thông báo để bạn biết và có thể tắt bất cứ lúc nào.'
            : 'Để tiếp tục gửi vị trí khi app chạy nền hoặc khóa màn hình, hãy chọn "Luôn luôn" cho quyền vị trí. '
                'iOS sẽ hiển thị biểu tượng vị trí khi FriendMap đang dùng vị trí ở chế độ nền.',
        confirmText: 'Tiếp tục',
      );
      if (!proceed || !context.mounted) return;
    }

    await permissions.requestNotifications();
    final access = await permissions.requestBackground();
    if (!context.mounted) return;

    if (access == LocationAccess.always) {
      await sharing.setBackgroundEnabled(true);
      if (context.mounted) context.showSnack('Đã bật cập nhật khi chạy nền');
    } else {
      await _openSettingsDialog(
        context,
        title: 'Chưa có quyền "Cho phép mọi lúc"',
        message: 'Vị trí chỉ được cập nhật khi app đang mở. Để chạy nền, hãy mở Cài đặt › '
            'Quyền › Vị trí và chọn "Cho phép mọi lúc".',
      );
    }
  }

  static Future<void> disableBackground(BuildContext context) async {
    await context.read<SharingController>().setBackgroundEnabled(false);
    if (context.mounted) {
      context.showSnack('Vị trí chỉ được cập nhật khi app đang mở');
    }
  }

  static Future<void> _openSettingsDialog(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    final open = await context.confirm(title: title, message: message, confirmText: 'Mở cài đặt');
    if (open && context.mounted) {
      await context.read<PermissionController>().openAppSettings();
    }
  }
}
