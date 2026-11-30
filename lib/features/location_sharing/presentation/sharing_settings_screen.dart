import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/time_format.dart';
import '../../../data/models/sharing_settings.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../friends/application/friends_controller.dart';
import '../application/location_tracking_controller.dart';
import '../application/permission_controller.dart';
import '../application/sharing_controller.dart';
import 'sharing_flows.dart';

/// Quản lý chia sẻ: bật/tắt, ai được xem, cập nhật nền, trạng thái quyền & GPS.
class SharingSettingsScreen extends StatefulWidget {
  const SharingSettingsScreen({super.key});

  @override
  State<SharingSettingsScreen> createState() => _SharingSettingsScreenState();
}

class _SharingSettingsScreenState extends State<SharingSettingsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PermissionController>().refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Người dùng có thể vừa đổi quyền trong Cài đặt hệ thống.
    if (state == AppLifecycleState.resumed) {
      context.read<PermissionController>().refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final sharing = context.watch<SharingController>();
    final permissions = context.watch<PermissionController>();
    final tracking = context.watch<LocationTrackingController>();
    final friends = context.watch<FriendsController>();
    final settings = sharing.settings;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Chia sẻ vị trí')),
      body: !sharing.loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                SwitchListTile(
                  key: const Key('sharing_switch'),
                  secondary: const Icon(Icons.share_location),
                  title: const Text('Chia sẻ vị trí của tôi'),
                  subtitle: Text(settings.sharingEnabled
                      ? 'Bạn bè được phép đang xem được vị trí mới nhất của bạn'
                      : 'Không ai xem được vị trí của bạn'),
                  value: settings.sharingEnabled,
                  onChanged: (v) =>
                      v ? SharingFlows.enableSharing(context) : SharingFlows.disableSharing(context),
                ),
                const Divider(),
                _SectionTitle('Ai được xem vị trí của tôi'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: SegmentedButton<SharingMode>(
                    segments: const [
                      ButtonSegment(
                        value: SharingMode.all,
                        label: Text('Tất cả bạn bè'),
                        icon: Icon(Icons.groups),
                      ),
                      ButtonSegment(
                        value: SharingMode.selected,
                        label: Text('Chỉ người được chọn'),
                        icon: Icon(Icons.checklist),
                      ),
                    ],
                    selected: {settings.mode},
                    onSelectionChanged: (s) =>
                        context.runGuarded(() => sharing.setMode(s.first)),
                  ),
                ),
                if (settings.mode == SharingMode.selected) ...[
                  _SubTitle(
                    'Theo nhóm',
                    action: TextButton.icon(
                      onPressed: () => context.push('/settings/groups'),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Quản lý nhóm'),
                    ),
                  ),
                  if (sharing.groups.isEmpty)
                    ListTile(
                      leading: const Icon(Icons.groups_outlined),
                      title: const Text('Chưa có nhóm nào'),
                      subtitle: const Text('Tạo nhóm như "Gia đình" để chia sẻ cho cả nhóm một lần'),
                      onTap: () => context.push('/settings/groups/edit'),
                    )
                  else
                    for (final g in sharing.groups)
                      CheckboxListTile(
                        key: Key('group_${g.id}'),
                        secondary: const Icon(Icons.groups),
                        title: Text(g.name),
                        subtitle: Text(
                          '${g.members.where(friends.friendUids.contains).length} thành viên',
                        ),
                        value: settings.selectedGroupIds.contains(g.id),
                        onChanged: (v) => context.runGuarded(
                          () => sharing.setGroupSelected(g.id, v ?? false),
                        ),
                      ),
                  const _SubTitle('Từng người'),
                  if (friends.friendUids.isEmpty)
                    const ListTile(title: Text('Bạn chưa có bạn bè nào.'))
                  else
                    for (final uid in friends.sortedFriendUids)
                      Builder(builder: (context) {
                        final viaGroups = sharing.groupsGranting(uid);
                        return CheckboxListTile(
                          secondary: UserAvatar(user: friends.profile(uid), uid: uid, radius: 18),
                          title: Text(friends.profile(uid)?.name ?? 'Người dùng'),
                          subtitle: viaGroups.isEmpty
                              ? null
                              : Text('Được xem qua nhóm: ${viaGroups.join(', ')}'),
                          value: settings.selectedUids.contains(uid) || viaGroups.isNotEmpty,
                          // Đã được xem qua nhóm → bỏ chọn nhóm (hoặc xóa khỏi nhóm) để thu hồi.
                          onChanged: viaGroups.isNotEmpty
                              ? null
                              : (v) => context.runGuarded(
                                    () => sharing.setViewerAllowed(uid, v ?? false),
                                  ),
                        );
                      }),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    'Chỉ bạn bè đã chấp nhận mới có thể được xem. Hủy kết bạn hoặc chặn sẽ thu hồi quyền xem ngay lập tức.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const Divider(),
                _SectionTitle('Cập nhật khi chạy nền'),
                SwitchListTile(
                  key: const Key('background_switch'),
                  secondary: const Icon(Icons.nightlight_round),
                  title: const Text('Cập nhật khi chạy nền / khóa màn hình'),
                  subtitle: Text(_backgroundSubtitle(sharing, permissions)),
                  value: sharing.backgroundEnabled && permissions.hasBackground,
                  onChanged: (v) => v
                      ? SharingFlows.enableBackground(context)
                      : SharingFlows.disableBackground(context),
                ),
                if (sharing.backgroundEnabled && !permissions.hasBackground)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: InfoBanner(
                      icon: Icons.warning_amber,
                      tone: BannerTone.warning,
                      message:
                          'Quyền "Cho phép mọi lúc" đã bị thu hồi. Vị trí chỉ được cập nhật khi app đang mở.',
                      actions: [
                        TextButton(
                          onPressed: () => SharingFlows.enableBackground(context),
                          child: const Text('Cấp lại quyền'),
                        ),
                      ],
                    ),
                  ),
                const Divider(),
                _SectionTitle('Trạng thái'),
                TickerBuilder(
                  builder: (context) => Column(
                    children: [
                      _StatusRow(
                        icon: Icons.location_on_outlined,
                        label: 'Quyền vị trí',
                        value: _accessLabel(permissions.access),
                        ok: permissions.hasForeground,
                      ),
                      _StatusRow(
                        icon: Icons.gps_fixed,
                        label: 'GPS',
                        value: permissions.serviceEnabled ? 'Đang bật' : 'Đang tắt',
                        ok: permissions.serviceEnabled,
                        action: permissions.serviceEnabled
                            ? null
                            : TextButton(
                                onPressed: permissions.openLocationSettings,
                                child: const Text('Bật'),
                              ),
                      ),
                      _StatusRow(
                        icon: Icons.notifications_outlined,
                        label: 'Thông báo',
                        value: permissions.notificationsGranted ? 'Được phép' : 'Bị tắt',
                        ok: permissions.notificationsGranted,
                      ),
                      _StatusRow(
                        icon: Icons.sync,
                        label: 'Cập nhật vị trí',
                        value: _trackingLabel(tracking),
                        ok: tracking.state == TrackingState.active,
                      ),
                      if (tracking.lastUploaded != null)
                        _StatusRow(
                          icon: Icons.schedule,
                          label: 'Gửi lần cuối',
                          value:
                              '${formatClock(tracking.lastUploaded!.timestamp)} (${formatTimeAgo(tracking.lastUploaded!.timestamp)}) · ${formatAccuracy(tracking.lastUploaded!.accuracy)}',
                          ok: true,
                        ),
                      if (tracking.pendingWrites > 0)
                        const _StatusRow(
                          icon: Icons.cloud_upload_outlined,
                          label: 'Đồng bộ',
                          value: 'Đang chờ mạng — vị trí sẽ được gửi khi có kết nối',
                          ok: false,
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: permissions.openAppSettings,
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Mở cài đặt ứng dụng'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: InfoBanner(
                    icon: Icons.battery_alert_outlined,
                    title: 'Lưu ý về chạy nền',
                    message: '• Một số điện thoại (Xiaomi, Oppo, Vivo, Samsung…) có thể dừng app chạy nền '
                        'để tiết kiệm pin. Nếu vị trí ngừng cập nhật, hãy tắt "Tối ưu hóa pin" cho FriendMap.\n'
                        '• FriendMap KHÔNG thể cập nhật sau khi bạn buộc dừng (force stop) app, tắt GPS, '
                        'mất mạng hoặc tắt máy — bạn bè sẽ thấy thời điểm cập nhật cuối cùng.',
                  ),
                ),
              ],
            ),
    );
  }

  static String _backgroundSubtitle(SharingController sharing, PermissionController p) {
    final platformNote = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? 'Hiển thị thông báo cố định khi đang chia sẻ ở chế độ nền'
        : 'iOS hiển thị biểu tượng vị trí khi đang dùng ở chế độ nền';
    if (sharing.backgroundEnabled && p.hasBackground) return 'Đang bật. $platformNote.';
    return 'Tắt: chỉ cập nhật khi app đang mở. Cần quyền "Cho phép mọi lúc".';
  }

  static String _accessLabel(LocationAccess a) => switch (a) {
        LocationAccess.always => 'Cho phép mọi lúc',
        LocationAccess.whileInUse => 'Khi đang dùng app',
        LocationAccess.denied => 'Chưa cấp',
        LocationAccess.deniedForever => 'Bị chặn (mở Cài đặt để cấp)',
        LocationAccess.unknown => 'Không xác định',
      };

  static String _trackingLabel(LocationTrackingController t) => switch (t.state) {
        TrackingState.off => 'Tắt',
        TrackingState.starting => 'Đang khởi động GPS…',
        TrackingState.active =>
          t.runningInBackgroundMode ? 'Đang hoạt động (kể cả khi chạy nền)' : 'Đang hoạt động khi mở app',
        TrackingState.pausedInBackground => 'Tạm dừng (app đang chạy nền)',
        TrackingState.permissionNeeded => 'Dừng — thiếu quyền vị trí',
        TrackingState.serviceDisabled => 'Dừng — GPS đang tắt',
        TrackingState.error => 'Lỗi: ${t.lastError ?? ''}',
      };
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _SubTitle extends StatelessWidget {
  const _SubTitle(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.labelLarge)),
          if (action != null) action!,
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.ok,
    this.action,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool ok;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: Icon(icon, color: ok ? scheme.primary : scheme.error),
      title: Text(label),
      subtitle: Text(value),
      trailing: action,
    );
  }
}
