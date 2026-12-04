import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/models/app_user.dart';
import '../../../data/repositories/user_repository.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../auth/application/session_controller.dart';
import '../tab_access.dart';

/// Màn hình admin: phân quyền tab cho từng tài khoản.
class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final users = context.read<UserRepository>();
    final myUid = context.read<SessionController>().uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Phân quyền')),
      body: StreamBuilder<List<AppUser>>(
        stream: users.watchAllUsers(),
        builder: (context, snap) {
          if (snap.hasError) {
            return const _Info('Không tải được danh sách tài khoản.');
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return const _Info('Chưa có tài khoản nào.');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: list.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              if (i == 0) return const _Legend();
              final user = list[i - 1];
              return _UserPermissionCard(
                user: user,
                isSelf: user.uid == myUid,
                repo: users,
              );
            },
          );
        },
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'Bật/tắt tab và mục trong Cài đặt mà mỗi tài khoản được xem. '
          'Tab "Cài đặt" luôn hiển thị. Tài khoản admin luôn thấy tất cả.',
        ),
      ),
    );
  }
}

class _UserPermissionCard extends StatelessWidget {
  const _UserPermissionCard({
    required this.user,
    required this.isSelf,
    required this.repo,
  });

  final AppUser user;
  final bool isSelf;
  final UserRepository repo;

  bool _tabEnabled(AppTab tab) =>
      user.allowedTabs == null || user.allowedTabs!.contains(tab.key);

  bool _settingEnabled(SettingsItem item) =>
      user.allowedSettings == null || user.allowedSettings!.contains(item.key);

  Future<void> _toggleTab(BuildContext context, AppTab tab, bool on) {
    final keys = <String>{
      for (final t in configurableTabs)
        if (_tabEnabled(t)) t.key,
    };
    if (on) {
      keys.add(tab.key);
    } else {
      keys.remove(tab.key);
    }
    return _save(
      context,
      () => repo.setAllowedTabs(
        user.uid,
        [for (final t in configurableTabs) if (keys.contains(t.key)) t.key],
      ),
    );
  }

  Future<void> _toggleSetting(BuildContext context, SettingsItem item, bool on) {
    final keys = <String>{
      for (final s in configurableSettings)
        if (_settingEnabled(s)) s.key,
    };
    if (on) {
      keys.add(item.key);
    } else {
      keys.remove(item.key);
    }
    return _save(
      context,
      () => repo.setAllowedSettings(
        user.uid,
        [for (final s in configurableSettings) if (keys.contains(s.key)) s.key],
      ),
    );
  }

  Future<void> _save(BuildContext context, Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    try {
      await action();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Không lưu được phân quyền. Có thể Security Rules chưa được deploy. ($e)',
          ),
          backgroundColor: errorColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: UserAvatar(user: user, radius: 22),
              title: Text(user.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('@${user.username}', maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: isSelf
                  ? Chip(
                      label: const Text('Bạn'),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: theme.colorScheme.secondaryContainer,
                    )
                  : null,
            ),
            if (isSelf)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Admin luôn thấy tất cả tab và mục cài đặt.',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
                ),
              )
            else ...[
              _GroupLabel('Tab dưới', theme),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final tab in configurableTabs)
                    FilterChip(
                      avatar: Icon(tab.icon, size: 18),
                      label: Text(tab.label),
                      selected: _tabEnabled(tab),
                      onSelected: (on) => _toggleTab(context, tab, on),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              _GroupLabel('Mục trong Cài đặt', theme),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final item in configurableSettings)
                    FilterChip(
                      label: Text(item.label),
                      selected: _settingEnabled(item),
                      onSelected: (on) => _toggleSetting(context, item, on),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text, this.theme);

  final String text;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(color: theme.hintColor),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}
