import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../auth/application/session_controller.dart';
import '../../location_sharing/application/sharing_controller.dart';
import '../../permissions/tab_access.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final sharing = context.watch<SharingController>();
    final user = session.user;
    final allowedSettings = session.allowedSettings;
    final isAdmin = session.isAdmin;
    bool canSee(SettingsItem item) =>
        canSeeSetting(item, allowedKeys: allowedSettings, isAdmin: isAdmin);

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: UserAvatar(user: user, radius: 28),
            title: Text(user?.name ?? '', style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text('@${user?.username ?? ''}\n${session.email ?? ''}'),
            isThreeLine: true,
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => context.push('/settings/profile'),
          ),
          const Divider(),
          if (canSee(SettingsItem.sharing))
            ListTile(
              leading: const Icon(Icons.share_location),
              title: const Text('Chia sẻ vị trí'),
              subtitle: Text(sharing.sharingEnabled
                  ? 'Đang bật${sharing.backgroundEnabled ? ' · cập nhật khi chạy nền' : ''}'
                  : 'Đang tắt'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/sharing'),
            ),
          if (canSee(SettingsItem.blocked))
            ListTile(
              leading: const Icon(Icons.block),
              title: const Text('Người dùng đã chặn'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/blocked'),
            ),
          if (canSee(SettingsItem.privacy))
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Quyền riêng tư & Điều khoản'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/privacy'),
            ),
          if (session.isAdmin) ...[
            const Divider(),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Phân quyền'),
              subtitle: const Text('Chọn tab và mục cài đặt mỗi tài khoản được xem'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/permissions'),
            ),
          ],
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Đăng xuất'),
            onTap: () async {
              final ok = await context.confirm(
                title: 'Đăng xuất?',
                message: 'Thiết bị này sẽ ngừng gửi vị trí của bạn cho tới khi bạn đăng nhập lại.',
                confirmText: 'Đăng xuất',
              );
              if (ok && context.mounted) {
                await context.runGuarded(session.signOut);
              }
            },
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              '${AppConstants.appName}${AppConstants.useEmulator ? ' · Firebase Emulator' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
