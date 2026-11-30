import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/time_format.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../location_sharing/application/location_tracking_controller.dart';
import '../../location_sharing/application/permission_controller.dart';
import '../../location_sharing/application/sharing_controller.dart';
import '../../location_sharing/presentation/sharing_flows.dart';

/// Thẻ trạng thái chia sẻ của chính mình — luôn minh bạch: đang chia sẻ hay không,
/// gửi lần cuối lúc nào, độ chính xác, đang chờ mạng, thiếu quyền, GPS tắt.
class MyStatusCard extends StatelessWidget {
  const MyStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    final sharing = context.watch<SharingController>();
    final tracking = context.watch<LocationTrackingController>();
    final permissions = context.watch<PermissionController>();

    if (!sharing.loaded) return const SizedBox.shrink();

    if (!sharing.sharingEnabled) {
      return InfoBanner(
        icon: Icons.location_off_outlined,
        title: 'Bạn đang không chia sẻ vị trí',
        message: 'Bạn bè sẽ không thấy vị trí của bạn.',
        actions: [
          FilledButton.tonal(
            onPressed: () => SharingFlows.enableSharing(context),
            child: const Text('Bật chia sẻ'),
          ),
        ],
      );
    }

    switch (tracking.state) {
      case TrackingState.permissionNeeded:
        final forever = permissions.access == LocationAccess.deniedForever;
        return InfoBanner(
          icon: Icons.gps_off,
          tone: BannerTone.warning,
          title: 'Thiếu quyền vị trí',
          message: 'Vị trí của bạn đang KHÔNG được cập nhật. Bạn bè chỉ thấy vị trí cũ.',
          actions: [
            TextButton(
              onPressed: () => SharingFlows.disableSharing(context),
              child: const Text('Tắt chia sẻ'),
            ),
            FilledButton.tonal(
              onPressed: () => forever
                  ? permissions.openAppSettings()
                  : SharingFlows.ensureForegroundPermission(context)
                      .then((_) => tracking.evaluate()),
              child: Text(forever ? 'Mở cài đặt' : 'Cấp quyền'),
            ),
          ],
        );
      case TrackingState.serviceDisabled:
        return InfoBanner(
          icon: Icons.location_disabled,
          tone: BannerTone.warning,
          title: 'GPS đang tắt',
          message: 'Bật dịch vụ vị trí để tiếp tục chia sẻ.',
          actions: [
            FilledButton.tonal(
              onPressed: permissions.openLocationSettings,
              child: const Text('Bật GPS'),
            ),
          ],
        );
      case TrackingState.error:
        return InfoBanner(
          icon: Icons.error_outline,
          tone: BannerTone.error,
          title: 'Không lấy được vị trí',
          message: tracking.lastError ?? 'Đã có lỗi xảy ra.',
          actions: [
            FilledButton.tonal(onPressed: tracking.evaluate, child: const Text('Thử lại')),
          ],
        );
      case TrackingState.off:
      case TrackingState.starting:
      case TrackingState.active:
      case TrackingState.pausedInBackground:
        return _ActiveCard(
          tracking: tracking,
          backgroundWanted: sharing.backgroundEnabled,
          hasBackgroundPermission: permissions.hasBackground,
        );
    }
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({
    required this.tracking,
    required this.backgroundWanted,
    required this.hasBackgroundPermission,
  });

  final LocationTrackingController tracking;
  final bool backgroundWanted;
  final bool hasBackgroundPermission;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/settings/sharing'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: TickerBuilder(builder: (context) {
            final uploaded = tracking.lastUploaded;
            final lines = <String>[
              if (uploaded == null)
                'Đang lấy vị trí…'
              else
                'Gửi lần cuối ${formatClock(uploaded.timestamp)} (${formatTimeAgo(uploaded.timestamp)}) · ${formatAccuracy(uploaded.accuracy)}',
              if (tracking.pendingWrites > 0) 'Đang chờ mạng để đồng bộ…',
              if (backgroundWanted && !hasBackgroundPermission)
                'Chế độ nền cần quyền "Cho phép mọi lúc"',
            ];
            return Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: tracking.state == TrackingState.active
                        ? const Color(0xFF2E7D32)
                        : const Color(0xFFF9A825),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Đang chia sẻ vị trí',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      for (final line in lines) Text(line, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                if (tracking.runningInBackgroundMode)
                  const Tooltip(
                    message: 'Tiếp tục cập nhật khi chạy nền',
                    child: Chip(
                      label: Text('Nền'),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(Icons.nightlight_round, size: 16),
                    ),
                  ),
                const Icon(Icons.chevron_right),
              ],
            );
          }),
        ),
      ),
    );
  }
}
