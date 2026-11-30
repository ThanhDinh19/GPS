import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../application/friends_controller.dart';

class BlockedUsersScreen extends StatelessWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendsController>();
    final blocked = friends.blocked.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Người dùng đã chặn')),
      body: blocked.isEmpty
          ? const EmptyState(
              icon: Icons.block,
              title: 'Chưa chặn ai',
              message: 'Người bị chặn không thể gửi lời mời kết bạn cho bạn.',
            )
          : ListView(
              children: [
                for (final uid in blocked)
                  Builder(builder: (context) {
                    final user = friends.profile(uid);
                    return ListTile(
                      leading: UserAvatar(user: user, uid: uid),
                      title: Text(user?.name ?? 'Người dùng'),
                      subtitle: user != null ? Text('@${user.username}') : null,
                      trailing: OutlinedButton(
                        onPressed: () => context.runGuarded(
                          () => friends.unblock(uid),
                          success: 'Đã bỏ chặn',
                        ),
                        child: const Text('Bỏ chặn'),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
