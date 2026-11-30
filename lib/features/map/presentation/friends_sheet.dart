import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/time_format.dart';
import '../../../data/models/user_location.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../friends/application/friends_controller.dart';
import '../application/friend_locations_controller.dart';
import 'friend_marker.dart';

/// Danh sách bạn bè kéo lên được ở cuối bản đồ, kèm trạng thái vị trí của từng người.
class FriendsSheet extends StatelessWidget {
  const FriendsSheet({super.key, required this.onFriendTap, required this.onFindFriends});

  final void Function(String uid) onFriendTap;
  final VoidCallback onFindFriends;

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendsController>();
    final locations = context.watch<FriendLocationsController>();
    final theme = Theme.of(context);

    final uids = friends.sortedFriendUids;
    // Người có vị trí lên trước, mới nhất lên đầu.
    uids.sort((a, b) {
      final la = locations.entry(a).location?.capturedAt;
      final lb = locations.entry(b).location?.capturedAt;
      if (la == null && lb == null) return 0;
      if (la == null) return 1;
      if (lb == null) return -1;
      return lb.compareTo(la);
    });

    return DraggableScrollableSheet(
      initialChildSize: 0.2,
      minChildSize: 0.1,
      maxChildSize: 0.65,
      snap: true,
      builder: (context, scrollController) {
        return Material(
          elevation: 8,
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: TickerBuilder(
            builder: (context) => ListView(
              controller: scrollController,
              padding: EdgeInsets.zero,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text('Bạn bè (${uids.length})', style: theme.textTheme.titleMedium),
                ),
                if (friends.loading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (uids.isEmpty)
                  ListTile(
                    leading: const Icon(Icons.person_add_alt_1),
                    title: const Text('Chưa có bạn bè'),
                    subtitle: const Text('Kết bạn để xem vị trí của nhau'),
                    trailing: FilledButton.tonal(
                      onPressed: onFindFriends,
                      child: const Text('Tìm bạn'),
                    ),
                  )
                else
                  for (final uid in uids) _FriendRow(uid: uid, onTap: onFriendTap),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({required this.uid, required this.onTap});

  final String uid;
  final void Function(String uid) onTap;

  @override
  Widget build(BuildContext context) {
    final user = context.read<FriendsController>().profile(uid);
    final entry = context.read<FriendLocationsController>().entry(uid);
    final loc = entry.location;
    final now = DateTime.now();

    final (String text, Color? dot) = switch (entry.status) {
      FriendLocationStatus.loading => ('Đang tải…', null),
      FriendLocationStatus.notShared => ('Không chia sẻ vị trí với bạn', null),
      FriendLocationStatus.noData => ('Chưa có dữ liệu vị trí', null),
      FriendLocationStatus.available => (
          switch (loc!.freshness(now)) {
            LocationFreshness.live => 'Đang cập nhật · ${formatAccuracy(loc.accuracy)}',
            LocationFreshness.recent =>
              'Cập nhật ${formatTimeAgo(loc.capturedAt, now: now)} · ${formatAccuracy(loc.accuracy)}',
            LocationFreshness.stale =>
              'Vị trí cũ (${formatTimeAgo(loc.capturedAt, now: now)}) — có thể mất mạng hoặc đã tắt máy',
          },
          FriendMarker.ringColor(loc.freshness(now)),
        ),
    };

    return ListTile(
      leading: Badge(
        backgroundColor: dot,
        isLabelVisible: dot != null,
        smallSize: 12,
        alignment: AlignmentDirectional.bottomEnd,
        child: UserAvatar(user: user, uid: uid),
      ),
      title: Text(user?.name ?? 'Người dùng'),
      subtitle: Text(text),
      trailing: loc != null ? const Icon(Icons.place_outlined) : null,
      onTap: loc != null ? () => onTap(uid) : null,
    );
  }
}
