import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/friend_repository.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../application/friends_controller.dart';

/// Các hành động bạn bè có xác nhận + thông báo kết quả, dùng chung nhiều màn hình.
class FriendActions {
  FriendActions._();

  static Future<void> sendRequest(BuildContext context, String uid) async {
    final friends = context.read<FriendsController>();
    await context.runGuarded(() async {
      final result = await friends.sendRequest(uid);
      if (!context.mounted) return;
      context.showSnack(result == SendRequestResult.becameFriends
          ? 'Người này đã mời bạn trước đó — hai bạn giờ là bạn bè!'
          : 'Đã gửi lời mời kết bạn');
    });
  }

  static Future<void> unfriend(BuildContext context, String uid, String name) async {
    final ok = await context.confirm(
      title: 'Hủy kết bạn?',
      message: '$name sẽ không còn xem được vị trí của bạn và bạn cũng không xem được vị trí của họ.',
      confirmText: 'Hủy kết bạn',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await context.runGuarded(
      () => context.read<FriendsController>().unfriend(uid),
      success: 'Đã hủy kết bạn với $name',
    );
  }

  static Future<void> block(BuildContext context, String uid, String name) async {
    final ok = await context.confirm(
      title: 'Chặn $name?',
      message:
          'Hai bạn sẽ không còn là bạn bè, mọi lời mời bị hủy và $name không thể gửi lời mời cho bạn nữa. Bạn có thể bỏ chặn sau.',
      confirmText: 'Chặn',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await context.runGuarded(
      () => context.read<FriendsController>().block(uid),
      success: 'Đã chặn $name',
    );
  }
}
