import 'dart:async';

import 'package:flutter/foundation.dart';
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
import '../application/route_controller.dart';
import '../data/route_service.dart';
import 'friend_marker.dart';
import 'friends_sheet.dart';
import 'my_status_card.dart';
import 'route_card.dart';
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

  /// Khi đang chỉ đường mà chưa bật chia sẻ, cứ mỗi khoảng này lấy lại vị trí của mình.
  static const _routeLocateInterval = Duration(seconds: 15);

  final _map = MapController();
  bool _mapReady = false;
  late final FriendLocationsController _locations;
  late final LocationTrackingController _tracking;
  late final PermissionController _permissions;
  late final RouteController _route;
  Timer? _freshnessTimer;
  String? _pendingFocus;
  String? _selected;

  /// Vị trí của tôi lấy riêng (khi chưa bật chia sẻ nên không có luồng GPS liên tục).
  LatLng? _fetchedMe;

  /// Thời điểm đo của [_fetchedMe]; null = không rõ (coi như cũ hơn vị trí từ luồng chia sẻ).
  DateTime? _fetchedAt;

  /// Lấy lại vị trí định kỳ trong lúc chỉ đường mà không bật chia sẻ.
  Timer? _routeLocateTimer;
  bool _locating = false;

  /// App đang hiển thị trên màn hình (không chạy nền).
  bool _visible = true;

  /// Tab bản đồ đang được xem (các tab khác vẫn giữ MapScreen sống nhưng tắt TickerMode).
  ValueListenable<bool>? _tabActive;

  /// Tự tải lại ô bản đồ bị lỗi (mở app lúc mất mạng / mạng chập chờn).
  final _tileRetry = TileRetry();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: _tileRetry.retryNow,
      onShow: () {
        _visible = true;
        _syncRoute();
      },
      onHide: () {
        _visible = false;
        _syncRouteLocating();
      },
    );
    _locations = context.read<FriendLocationsController>()..addListener(_onLocationsChanged);
    _tracking = context.read<LocationTrackingController>()..addListener(_syncRoute);
    _permissions = context.read<PermissionController>()..addListener(_syncRoute);
    _route = RouteController(context.read<RouteService>())..addListener(_onRouteChanged);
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabActive = TickerMode.getNotifier(context);
    if (tabActive != _tabActive) {
      _tabActive?.removeListener(_syncRouteLocating);
      _tabActive = tabActive..addListener(_syncRouteLocating);
    }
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
    _tracking.removeListener(_syncRoute);
    _permissions.removeListener(_syncRoute);
    _route
      ..removeListener(_onRouteChanged)
      ..dispose();
    _tabActive?.removeListener(_syncRouteLocating);
    _routeLocateTimer?.cancel();
    _freshnessTimer?.cancel();
    _tileRetry.dispose();
    _lifecycle.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onLocationsChanged() {
    final focus = _pendingFocus;
    if (focus != null) _focusFriend(focus);
    _syncRoute();
  }

  /// Vùng bị che bởi các thẻ phía trên và danh sách bạn bè (dưới) — tránh khi căn camera.
  EdgeInsets get _fitPadding => EdgeInsets.fromLTRB(48, _route.active ? 330 : 200, 48, 240);

  /// Vị trí mới nhất của mình: từ luồng chia sẻ hoặc lấy riêng, cái nào mới hơn.
  LatLng? _currentMe() {
    if (!_permissions.hasForeground) return null;
    final sample = _tracking.lastSample;
    final fetched = _fetchedMe;
    if (sample == null) return fetched;
    final fetchedAt = _fetchedAt;
    if (fetched != null && fetchedAt != null && fetchedAt.isAfter(sample.timestamp)) return fetched;
    return LatLng(sample.latitude, sample.longitude);
  }

  LatLng? _friendPoint(String uid) {
    final loc = _locations.entry(uid).location;
    return loc == null ? null : LatLng(loc.latitude, loc.longitude);
  }

  /// Chọn (hoặc bỏ chọn khi [uid] null) một người bạn: hiện bong bóng thông tin và chỉ đường.
  void _select(String? uid) {
    if (uid == _selected) {
      if (uid != null) _fitRoute();
      return;
    }
    setState(() => _selected = uid);
    if (uid == null) {
      _route.clear();
    } else {
      _route.show(uid);
    }
    _syncRoute();
  }

  /// Đưa vị trí mới nhất của hai đầu cho [RouteController]; bật/tắt việc lấy vị trí định kỳ.
  void _syncRoute({bool immediate = false}) {
    if (!mounted) return;
    final uid = _selected;
    if (uid != null) {
      final friend = _friendPoint(uid);
      if (friend == null) {
        // Người bạn ngừng chia sẻ / hủy kết bạn → bỏ chọn.
        _select(null);
        return;
      }
      _route.updateEndpoints(_currentMe(), friend, immediate: immediate);
    }
    _syncRouteLocating();
  }

  void _syncRouteLocating() {
    final want = _selected != null &&
        _visible &&
        (_tabActive?.value ?? true) &&
        _permissions.hasForeground &&
        _tracking.state != TrackingState.active;
    if (!want) {
      _routeLocateTimer?.cancel();
      _routeLocateTimer = null;
      return;
    }
    if (_routeLocateTimer != null) return;
    _routeLocateTimer = Timer.periodic(_routeLocateInterval, (_) => _locateForRoute());
    _locateForRoute(first: true);
  }

  /// Lấy vị trí hiện tại cho tuyến đường. Lần đầu: tìm lại đường ngay nếu vị trí khác xa
  /// vị trí đã dùng (vị trí đã biết có thể từ lâu).
  Future<void> _locateForRoute({bool first = false}) async {
    if (_locating) return;
    _locating = true;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (!mounted) return;
      setState(() {
        _fetchedMe = LatLng(p.latitude, p.longitude);
        _fetchedAt = p.timestamp;
      });
      _syncRoute(immediate: first);
    } catch (e) {
      AppLogger.warn('Map', 'Không lấy được vị trí để chỉ đường', e);
    } finally {
      _locating = false;
    }
  }

  void _onRouteChanged() {
    if (!mounted) return;
    setState(() {});
    if (_route.takeFitRequest()) _fitRoute();
  }

  /// Căn camera vừa toàn bộ tuyến đường (hoặc vừa mình + bạn nếu chưa có tuyến).
  void _fitRoute() {
    final uid = _selected;
    if (!_mapReady || uid == null) return;
    final friend = _friendPoint(uid);
    final me = _currentMe();
    final points = [
      ...?_route.route?.points,
      if (me != null) me,
      if (friend != null) friend,
    ];
    if (points.length < 2) {
      if (friend != null) _map.move(friend, 16);
      return;
    }
    _map.fitCamera(CameraFit.coordinates(coordinates: points, padding: _fitPadding, maxZoom: 17));
  }

  Future<void> _requestLocationForRoute() async {
    if (!await SharingFlows.ensureForegroundPermission(context)) return;
    _syncRoute(immediate: true);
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
    _select(uid);
    // Thấy ngay cả mình và bạn; khi có tuyến đường sẽ căn lại theo tuyến.
    _fitRoute();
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
    setState(() {
      _fetchedMe = target;
      _fetchedAt = null;
    });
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
    setState(() {
      _fetchedMe = me;
      _fetchedAt = null;
    });
    _map.move(me, 14);
  }

  @override
  Widget build(BuildContext context) {
    final permissions = context.watch<PermissionController>();
    final locations = context.watch<FriendLocationsController>();
    final friends = context.watch<FriendsController>();
    context.watch<LocationTrackingController>();
    final now = DateTime.now();

    final me = _currentMe();
    final selected = _selected;
    final routeLines = _routeLines(me, selected == null ? null : _friendPoint(selected));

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
          onTap: () => _select(entry.uid),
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
              onTap: (_, _) => _select(null),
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
              if (routeLines.isNotEmpty) PolylineLayer(polylines: routeLines),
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
                  if (_route.active && selected != null) ...[
                    const SizedBox(height: 8),
                    RouteCard(
                      controller: _route,
                      friendName: friends.profile(selected)?.name ?? 'bạn bè',
                      hasLocationPermission: permissions.hasForeground,
                      onClose: () => _select(null),
                      onRequestLocation: _requestLocationForRoute,
                      onShowWholeRoute: _fitRoute,
                    ),
                  ],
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

  /// Đường nối từ mình tới người bạn đang chọn.
  ///
  /// Có tuyến theo phố: vẽ tuyến liền, cộng nét chấm nối vị trí thật với đầu/cuối tuyến (tuyến
  /// bám vào mặt đường gần nhất; hai đầu cũng có thể vừa dịch chuyển). Chưa có tuyến (đang tìm /
  /// không tìm được): vẽ đường thẳng nét đứt.
  List<Polyline> _routeLines(LatLng? me, LatLng? friend) {
    if (!_route.active || me == null || friend == null) return const [];
    final route = _route.route;
    if (route == null) {
      return [
        Polyline(
          points: [me, friend],
          strokeWidth: 3,
          color: RouteColors.line.withAlpha(200),
          pattern: StrokePattern.dashed(segments: const [12, 8]),
        ),
      ];
    }
    const distance = Distance();
    Polyline connector(LatLng a, LatLng b) => Polyline(
          points: [a, b],
          strokeWidth: 4,
          color: RouteColors.line.withAlpha(170),
          pattern: const StrokePattern.dotted(),
        );
    return [
      Polyline(
        points: route.points,
        strokeWidth: 6,
        color: RouteColors.line,
        borderStrokeWidth: 1.5,
        borderColor: RouteColors.border,
        strokeCap: StrokeCap.round,
        strokeJoin: StrokeJoin.round,
      ),
      if (distance(me, route.points.first) > 5) connector(me, route.points.first),
      if (distance(route.points.last, friend) > 5) connector(route.points.last, friend),
    ];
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
