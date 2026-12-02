import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/logger.dart';
import '../../../core/utils/time_format.dart';
import '../application/route_controller.dart';
import '../data/route_service.dart';

/// Màu tuyến đường trên bản đồ (cùng tông với chấm "vị trí của tôi").
abstract final class RouteColors {
  static const line = Color(0xFF1E88E5);
  static const border = Color(0xFF1565C0);
}

/// Thẻ chỉ đường tới người bạn đang chọn: thời gian, quãng đường, chọn phương tiện.
class RouteCard extends StatelessWidget {
  const RouteCard({
    super.key,
    required this.controller,
    required this.friendName,
    required this.hasLocationPermission,
    required this.onClose,
    required this.onRequestLocation,
    required this.onShowWholeRoute,
  });

  final RouteController controller;
  final String friendName;
  final bool hasLocationPermission;
  final VoidCallback onClose;
  final VoidCallback onRequestLocation;
  final VoidCallback onShowWholeRoute;

  static IconData iconFor(TravelMode mode) => switch (mode) {
        TravelMode.car => Icons.directions_car,
        TravelMode.bike => Icons.directions_bike,
        TravelMode.foot => Icons.directions_walk,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final straight = controller.straightDistanceMeters;
    final straightText = straight == null ? '' : ' · đường chim bay ${formatDistance(straight)}';

    final Widget summary = switch (controller.status) {
      RouteStatus.ready => Text.rich(
          TextSpan(children: [
            TextSpan(
              text: formatTravelTime(controller.route!.duration),
              style: TextStyle(fontWeight: FontWeight.bold, color: scheme.primary),
            ),
            TextSpan(text: ' · ${formatDistance(controller.route!.distanceMeters)}'),
          ]),
          style: theme.textTheme.bodyLarge,
        ),
      RouteStatus.needMyLocation => Text(
          hasLocationPermission ? 'Đang lấy vị trí của bạn…' : 'Cần quyền vị trí để chỉ đường',
          style: theme.textTheme.bodyMedium,
        ),
      RouteStatus.failed => Text(
          '${controller.error ?? 'Không tìm được đường đi'}$straightText',
          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
        ),
      RouteStatus.loading || RouteStatus.idle => Text(
          'Đang tìm đường…$straightText',
          style: theme.textTheme.bodyMedium,
        ),
    };

    return Material(
      elevation: 3,
      color: scheme.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onShowWholeRoute,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.directions, color: RouteColors.line),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Đường đến $friendName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        summary,
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng chỉ đường',
                    icon: const Icon(Icons.close),
                    onPressed: onClose,
                  ),
                ],
              ),
              Row(
                children: [
                  SegmentedButton<TravelMode>(
                    segments: [
                      for (final mode in TravelMode.values)
                        ButtonSegment(value: mode, icon: Icon(iconFor(mode)), tooltip: mode.label),
                    ],
                    selected: {controller.mode},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => controller.setMode(s.first),
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  const Spacer(),
                  if (controller.status == RouteStatus.failed)
                    TextButton(onPressed: controller.retry, child: const Text('Thử lại'))
                  else if (controller.status == RouteStatus.needMyLocation && !hasLocationPermission)
                    TextButton(onPressed: onRequestLocation, child: const Text('Cho phép')),
                ],
              ),
              const SizedBox(height: 2),
              const _RouteAttribution(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ghi công nguồn chỉ đường + liên kết "sửa bản đồ" (yêu cầu của máy chủ FOSSGIS).
class _RouteAttribution extends StatelessWidget {
  const _RouteAttribution();

  Future<void> _openFixTheMap() async {
    try {
      await launchUrl(OsrmRouteService.fixTheMapUrl, mode: LaunchMode.externalApplication);
    } catch (e) {
      AppLogger.warn('Route', 'Không mở được trang sửa bản đồ', e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Row(
      children: [
        Flexible(
          child: Text(
            '${OsrmRouteService.attribution} · © OpenStreetMap',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        InkWell(
          onTap: _openFixTheMap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(
              'Sửa bản đồ',
              style: style?.copyWith(
                color: theme.colorScheme.primary,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
