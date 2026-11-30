import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/models/friend_group.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../location_sharing/application/sharing_controller.dart';
import '../application/friend_groups_controller.dart';
import '../application/friends_controller.dart';

/// Danh sách nhóm bạn (vd: Gia đình, Đồng nghiệp) — dùng để chia sẻ vị trí theo nhóm.
class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<FriendGroupsController>();
    final friends = context.watch<FriendsController>();
    final sharing = context.watch<SharingController>().settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Nhóm bạn')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/settings/groups/edit'),
        icon: const Icon(Icons.group_add),
        label: const Text('Tạo nhóm'),
      ),
      body: !groups.loaded
          ? const Center(child: CircularProgressIndicator())
          : groups.groups.isEmpty
              ? const EmptyState(
                  icon: Icons.groups_outlined,
                  title: 'Chưa có nhóm nào',
                  message: 'Tạo nhóm như "Gia đình", "Đồng nghiệp" để bật/tắt chia sẻ vị trí cho cả nhóm một lần.',
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    for (final g in groups.groups)
                      ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.groups)),
                        title: Text(g.name),
                        subtitle: Text(_membersLabel(g, friends)),
                        trailing: sharing.selectedGroupIds.contains(g.id)
                            ? const Tooltip(
                                message: 'Đang chia sẻ vị trí với nhóm này',
                                child: Icon(Icons.visibility),
                              )
                            : null,
                        onTap: () => context.push('/settings/groups/edit?id=${g.id}'),
                      ),
                  ],
                ),
    );
  }

  static String _membersLabel(FriendGroup g, FriendsController friends) {
    final current = g.members.where(friends.friendUids.contains).toList();
    if (current.isEmpty) return 'Chưa có thành viên';
    final names = current.map((u) => friends.profile(u)?.name ?? 'Người dùng').take(3).join(', ');
    return '${current.length} người: $names${current.length > 3 ? '…' : ''}';
  }
}
