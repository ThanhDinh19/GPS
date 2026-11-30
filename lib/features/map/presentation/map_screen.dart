import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/logger.dart';
import '../../../core/utils/time_format.dart';
import '../../../data/models/user_location.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../friends/application/friends_controller.dart';
import '../../location_sharing/application/location_tracking_controller.dart';
import '../../location_sharing/application/permission_controller.dart';
import '../../location_sharing/presentation/sharing_flows.dart';
import '../application/friend_locations_controller.dart';
import 'friend_marker.dart';
import 'friends_sheet.dart';
import 'my_status_card.dart';
import 'tile_retry.dart';

/// Nguồn bản đồ nền.
///
/// Máy chủ công cộng của OpenStreetMap chỉ dành cho lượng dùng nhỏ
/// (https://operations.osmfoundation.org/policies/tiles). Khi phát hành rộng, đổi
/// [urlTemplate] sang nhà cung cấp khác (MapTiler, Stadia, Thunderforest…) và cập nhật
/// [attribution] theo yêu cầu của họ.
abstract final class MapTiles {
  static const urlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const attribution = '© OpenStreetMap contributors';
  static const maxNativeZoom = 19;

  /// Chính sách OSM yêu cầu User-Agent định danh ứng dụng.
  static const userAgentPackageName = 'com.friendmap.app';
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.focusUid});

  /// Uid người bạn cần đưa camera tới (từ màn hình Bạn bè).
  final String? focusUid;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  /// Toàn cảnh Việt Nam khi chưa có vị trí.
  static const _vietnam = LatLng(16.0, 106.0);

  /// Vùng bị che bởi thẻ trạng thái (trên) và danh sách bạn bè (dưới) — tránh khi căn camera.
  static const _fitPadding = EdgeInsets.fromLTRB(48, 200, 48, 240);

  final _map = MapController();
  bool _mapReady = false;
  late final FriendLocationsController _locations;
  Timer? _freshnessTimer;
  String? _pendingFocus;
  String? _selected;

  /// Vị trí của tôi lấy một lần (khi chưa bật chia sẻ nên không có luồng GPS liên tục).
  LatLng? _fetchedMe;

  /// Tự tải lại ô bản đồ bị lỗi (mở app lúc mất mạng / mạng chập chờn).
  final _tileRetry = TileRetry();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _tileRetry.retryNow);
    _locations = context.read<FriendLocationsController>()..addListener(_onLocationsChanged);
    // Cập nhật nhãn "x phút trước" và màu độ mới.
    _freshnessTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    _pendingFocus = widget.focusUid;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<PermissionController>().refresh();
    });
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final focus = widget.focusUid;
    if (focus != null && focus != oldWidget.focusUid) {
      // Không di chuyển camera giữa lúc build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusFriend(focus);
      });
    }
  }

  @override
  void dispose() {
    _locations.removeListener(_onLocationsChanged);
    _freshnessTimer?.cancel();
    _tileRetry.dispose();
    _lifecycle.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onLocationsChanged() {
    final focus = _pendingFocus;
    if (focus != null) _focusFriend(focus);
  }

  static String _freshnessLabel(UserLocation loc, DateTime now) {
    switch (loc.freshness(now)) {
      case LocationFreshness.live:
        return 'Đang cập nhật (${formatTimeAgo(loc.capturedAt, now: now)})';
      case LocationFreshness.recent:
        return 'Cập nhật ${formatTimeAgo(loc.capturedAt, now: now)}';
      case LocationFreshness.stale:
        return 'Vị trí cũ — ${formatTimeAgo(loc.capturedAt, now: now)}';
    }
  }

  void _focusFriend(String uid) {
    final loc = _locations.entry(uid).location;
    if (loc == null || !_mapReady) {
      _pendingFocus = uid;
      return;
    }
    _pendingFocus = null;
    _map.move(LatLng(loc.latitude, loc.longitude), 16);
    setState(() => _selected = uid);
  }

  Future<LatLng?> _myPosition({bool allowRequest = true}) async {
    final sample = context.read<LocationTrackingController>().lastSample;
    if (sample != null) return LatLng(sample.latitude, sample.longitude);
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return LatLng(last.latitude, last.longitude);
      if (!allowRequest) return null;
      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return LatLng(current.latitude, current.longitude);
    } catch (e) {
      AppLogger.warn('Map', 'Không lấy được vị trí hiện tại', e);
      return null;
    }
  }

  Future<void> _goToMe() async {
    if (!await SharingFlows.ensureForegroundPermission(context)) return;
    final target = await _myPosition();
    if (!mounted) return;
    if (target == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa lấy được vị trí. Hãy kiểm tra GPS và thử lại.')),
      );
      return;
    }
    setState(() => _fetchedMe = target);
    if (_mapReady) _map.move(target, 16);
  }

  /// Thu phóng để thấy tất cả bạn bè (và mình).
  Future<void> _fitAll() async {
    final points = [
      for (final e in _locations.available) LatLng(e.location!.latitude, e.location!.longitude),
    ];
    final hasPermission = context.read<PermissionController>().hasForeground;
    final me = hasPermission ? await _myPosition(allowRequest: false) : null;
    if (me != null) points.add(me);
    if (points.isEmpty || !_mapReady || !mounted) return;
    if (points.length == 1) {
      _map.move(points.first, 15);
      return;
    }
    _map.fitCamera(CameraFit.coordinates(coordinates: points, padding: _fitPadding, maxZoom: 16));
  }

  Future<void> _onMapReady() async {
    _mapReady = true;
    final focus = _pendingFocus;
    if (focus != null) {
      _focusFriend(focus);
      return;
    }
    // Không tự xin quyền ở đây — chỉ dùng vị trí nếu đã được cấp.
    if (!context.read<PermissionController>().hasForeground) return;
    final me = await _myPosition(allowRequest: false);
    if (me == null || !mounted) return;
    setState(() => _fetchedMe = me);
    _map.move(me, 14);
  }

  @override
  Widget build(BuildContext context) {
    final permissions = context.watch<PermissionController>();
    final locations = context.watch<FriendLocationsController>();
    final friends = context.watch<FriendsController>();
    final sample = context.watch<LocationTrackingController>().lastSample;
    final now = DateTime.now();

    final me = !permissions.hasForeground
        ? null
        : sample != null
            ? LatLng(sample.latitude, sample.longitude)
            : _fetchedMe;

    // Vị trí mới nhất vẽ sau cùng (nằm trên).
    final entries = [...locations.available]
      ..sort((a, b) => b.location!.freshness(now).index.compareTo(a.location!.freshness(now).index));

    final circles = <CircleMarker>[];
    final markers = <Marker>[];
    Marker? bubble;
    for (final entry in entries) {
      final loc = entry.location!;
      final user = friends.profile(entry.uid);
      final color = UserAvatar.colorFor(entry.uid);
      final point = LatLng(loc.latitude, loc.longitude);
      circles.add(CircleMarker(
        point: point,
        radius: loc.accuracy.clamp(5, 5000).toDouble(),
        useRadiusInMeter: true,
        color: color.withAlpha(28),
        borderColor: color.withAlpha(140),
        borderStrokeWidth: 1,
      ));
      markers.add(Marker(
        key: ValueKey('friend-${entry.uid}'),
        point: point,
        width: FriendMarker.size,
        height: FriendMarker.size,
        child: GestureDetector(
          onTap: () => setState(() => _selected = entry.uid),
          child: FriendMarker(
            initials: user?.initials ?? '?',
            color: color,
            freshness: loc.freshness(now),
          ),
        ),
      ));
      if (entry.uid == _selected) {
        bubble = Marker(
          point: point,
          width: MarkerInfoBubble.width,
          height: MarkerInfoBubble.height,
          alignment: Alignment.topCenter,
          child: MarkerInfoBubble(
            title: user?.name ?? 'Bạn bè',
            subtitle: '${_freshnessLabel(loc, now)} · ${formatAccuracy(loc.accuracy)}',
          ),
        );
      }
    }

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _vietnam,
              initialZoom: 5.5,
              minZoom: 3,
              maxZoom: 19,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: _onMapReady,
              onTap: (_, _) {
                if (_selected != null) setState(() => _selected = null);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: MapTiles.urlTemplate,
                userAgentPackageName: MapTiles.userAgentPackageName,
                maxNativeZoom: MapTiles.maxNativeZoom,
                errorTileCallback: (_, _, _) => _tileRetry.onTileError(),
                reset: _tileRetry.resets,
                // Bỏ ảnh lỗi khỏi bộ nhớ đệm khi tải lại — nếu không sẽ dùng lại ảnh lỗi.
                evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
              ),
              CircleLayer(circles: circles),
              MarkerLayer(markers: [
                if (me != null)
                  Marker(
                    point: me,
                    width: MyLocationDot.size,
                    height: MyLocationDot.size,
                    child: const MyLocationDot(),
                  ),
                ...markers,
              ]),
              if (bubble != null) MarkerLayer(markers: [bubble]),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const MyStatusCard(),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Attribution(),
                      const Spacer(),
                      Column(
                        children: [
                          FloatingActionButton.small(
                            heroTag: 'fit_all',
                            tooltip: 'Xem tất cả',
                            onPressed: _fitAll,
                            child: const Icon(Icons.zoom_out_map),
                          ),
                          FloatingActionButton.small(
                            heroTag: 'my_location',
                            tooltip: 'Vị trí của tôi',
                            onPressed: _goToMe,
                            child: const Icon(Icons.my_location),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          FriendsSheet(
            onFriendTap: _focusFriend,
            onFindFriends: () => context.go('/friends'),
          ),
        ],
      ),
    );
  }
}

/// Ghi công bắt buộc của OpenStreetMap — luôn hiển thị (không bị danh sách bạn bè che).
class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(210),
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        MapTiles.attribution,
        style: TextStyle(fontSize: 11, color: Colors.black87),
      ),
    );
  }
}
