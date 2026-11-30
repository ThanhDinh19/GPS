import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/time_format.dart';
import '../../../data/models/friend_request.dart';
import '../../../data/models/sharing_settings.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../location_sharing/application/sharing_controller.dart';
import '../../map/application/friend_locations_controller.dart';
import '../application/friends_controller.dart';
import 'friend_actions.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key, this.initialTab});

  /// `requests` để mở thẳng tab lời mời (từ thông báo đẩy).
  final String? initialTab;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 3,
    vsync: this,
    initialIndex: _indexFor(widget.initialTab),
  );

  static int _indexFor(String? tab) => switch (tab) {
        'requests' => 1,
        'sent' => 2,
        _ => 0,
      };

  @override
  void didUpdateWidget(covariant FriendsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab && widget.initialTab != null) {
      _tabs.animateTo(_indexFor(widget.initialTab));
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendsController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bạn bè'),
        actions: [
          IconButton(
            tooltip: 'Tìm bạn',
            icon: const Icon(Icons.person_add_alt_1),
            onPressed: () => context.push('/friends/search'),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: 'Bạn bè (${friends.friendUids.length})'),
            Tab(
              child: Badge(
                isLabelVisible: friends.incoming.isNotEmpty,
                label: Text('${friends.incoming.length}'),
                offset: const Offset(14, -4),
                child: const Text('Lời mời'),
              ),
            ),
            const Tab(text: 'Đã gửi'),
          ],
        ),
      ),
      body: friends.error != null && friends.friendUids.isEmpty
          ? EmptyState(
              icon: Icons.cloud_off,
              title: 'Không tải được dữ liệu',
              message: describeError(friends.error!),
            )
          : TabBarView(
              controller: _tabs,
              children: const [_FriendsTab(), _IncomingTab(), _OutgoingTab()],
            ),
    );
  }
}

class _FriendsTab extends StatelessWidget {
  const _FriendsTab();

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendsController>();
    final locations = context.watch<FriendLocationsController>();
    final sharingController = context.watch<SharingController>();
    final sharing = sharingController.settings;

    if (friends.loading) return const Center(child: CircularProgressIndicator());
    final uids = friends.sortedFriendUids;
    if (uids.isEmpty) {
      return EmptyState(
        icon: Icons.group_outlined,
        title: 'Chưa có bạn bè',
        message: 'Tìm bạn bè theo username và gửi lời mời kết bạn.',
        action: FilledButton.icon(
          onPressed: () => context.push('/friends/search'),
          icon: const Icon(Icons.search),
          label: const Text('Tìm bạn'),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {
        locations.refresh();
        await friends.refreshProfiles();
      },
      child: TickerBuilder(
        builder: (context) => ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: uids.length,
          itemBuilder: (context, i) {
            final uid = uids[i];
            final user = friends.profile(uid);
            final name = user?.name ?? 'Người dùng';
            final entry = locations.entry(uid);
            final iShare = sharing.allows(uid);
            final viaGroups = sharingController.groupsGranting(uid);
            return ListTile(
              leading: UserAvatar(user: user, uid: uid),
              title: Text(name),
              subtitle: Text(_locationLabel(entry)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: iShare ? 'Bạn đang chia sẻ vị trí với $name' : 'Bạn không chia sẻ với $name',
                    child: Icon(
                      iShare ? Icons.visibility : Icons.visibility_off_outlined,
                      size: 20,
                      color: iShare
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) => _onMenu(context, value, uid, name, sharing),
                    itemBuilder: (_) => [
                      if (entry.status == FriendLocationStatus.available)
                        const PopupMenuItem(value: 'map', child: Text('Xem trên bản đồ')),
                      if (sharing.mode == SharingMode.selected && viaGroups.isNotEmpty)
                        PopupMenuItem(
                          enabled: false,
                          child: Text('Được xem qua nhóm: ${viaGroups.join(', ')}'),
                        )
                      else if (sharing.mode == SharingMode.selected)
                        PopupMenuItem(
                          value: 'toggle',
                          child: Text(sharing.selectedUids.contains(uid)
                              ? 'Không cho xem vị trí của tôi'
                              : 'Cho xem vị trí của tôi'),
                        ),
                      const PopupMenuItem(value: 'unfriend', child: Text('Hủy kết bạn')),
                      const PopupMenuItem(value: 'block', child: Text('Chặn')),
                    ],
                  ),
                ],
              ),
              onTap: entry.status == FriendLocationStatus.available
                  ? () => context.go('/map?focus=$uid')
                  : null,
            );
          },
        ),
      ),
    );
  }

  static String _locationLabel(FriendLocationEntry entry) {
    switch (entry.status) {
      case FriendLocationStatus.loading:
        return 'Đang tải…';
      case FriendLocationStatus.notShared:
        return 'Không chia sẻ vị trí với bạn';
      case FriendLocationStatus.noData:
        return 'Chưa có dữ liệu vị trí';
      case FriendLocationStatus.available:
        final loc = entry.location!;
        return 'Cập nhật ${formatTimeAgo(loc.capturedAt)} · ${formatAccuracy(loc.accuracy)}';
    }
  }

  Future<void> _onMenu(
    BuildContext context,
    String value,
    String uid,
    String name,
    SharingSettings sharing,
  ) async {
    switch (value) {
      case 'map':
        context.go('/map?focus=$uid');
      case 'toggle':
        final allow = !sharing.selectedUids.contains(uid);
        await context.runGuarded(
          () => context.read<SharingController>().setViewerAllowed(uid, allow),
          success: allow ? '$name có thể xem vị trí của bạn' : 'Đã thu hồi quyền xem của $name',
        );
      case 'unfriend':
        await FriendActions.unfriend(context, uid, name);
      case 'block':
        await FriendActions.block(context, uid, name);
    }
  }
}

class _IncomingTab extends StatelessWidget {
  const _IncomingTab();

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendsController>();
    if (friends.incoming.isEmpty) {
      return const EmptyState(icon: Icons.mail_outline, title: 'Không có lời mời nào');
    }
    return ListView(
      children: [
        for (final r in friends.incoming) _IncomingTile(request: r),
      ],
    );
  }
}

class _IncomingTile extends StatefulWidget {
  const _IncomingTile({required this.request});

  final FriendRequest request;

  @override
  State<_IncomingTile> createState() => _IncomingTileState();
}

class _IncomingTileState extends State<_IncomingTile> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    await context.runGuarded(action, success: success);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final friends = context.read<FriendsController>();
    final user = context.watch<FriendsController>().profile(widget.request.fromUid);
    final name = user?.name ?? 'Người dùng';
    return ListTile(
      leading: UserAvatar(user: user, uid: widget.request.fromUid),
      title: Text(name),
      subtitle: Text([
        if (user != null) '@${user.username}',
        if (widget.request.updatedAt != null) formatTimeAgo(widget.request.updatedAt!),
      ].join(' · ')),
      trailing: _busy
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Từ chối',
                  icon: const Icon(Icons.close),
                  onPressed: () => _run(() => friends.decline(widget.request), 'Đã từ chối lời mời'),
                ),
                IconButton.filled(
                  tooltip: 'Chấp nhận',
                  // ListTile ghi đè màu icon ở trailing → đặt màu tương phản rõ ràng.
                  icon: Icon(Icons.check, color: Theme.of(context).colorScheme.onPrimary),
                  onPressed: () => _run(
                    () => friends.accept(widget.request),
                    'Bạn và $name đã là bạn bè',
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (_) => FriendActions.block(context, widget.request.fromUid, name),
                  itemBuilder: (_) => const [PopupMenuItem(value: 'block', child: Text('Chặn'))],
                ),
              ],
            ),
    );
  }
}

class _OutgoingTab extends StatelessWidget {
  const _OutgoingTab();

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendsController>();
    if (friends.outgoing.isEmpty) {
      return const EmptyState(icon: Icons.outbox_outlined, title: 'Chưa gửi lời mời nào');
    }
    return ListView(
      children: [
        for (final r in friends.outgoing)
          Builder(builder: (context) {
            final user = friends.profile(r.toUid);
            return ListTile(
              leading: UserAvatar(user: user, uid: r.toUid),
              title: Text(user?.name ?? 'Người dùng'),
              subtitle: Text('Đang chờ chấp nhận${r.updatedAt != null ? ' · ${formatTimeAgo(r.updatedAt!)}' : ''}'),
              trailing: OutlinedButton(
                onPressed: () => context.runGuarded(
                  () => friends.cancel(r),
                  success: 'Đã hủy lời mời',
                ),
                child: const Text('Hủy'),
              ),
            );
          }),
      ],
    );
  }
}
