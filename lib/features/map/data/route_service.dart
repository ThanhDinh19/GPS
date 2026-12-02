import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Phương tiện khi tìm đường; [profile] là tên máy chủ OSRM tương ứng.
enum TravelMode {
  car('routed-car', 'Xe'),
  bike('routed-bike', 'Xe đạp'),
  foot('routed-foot', 'Đi bộ');

  const TravelMode(this.profile, this.label);

  final String profile;
  final String label;
}

/// Một tuyến đường: các điểm để vẽ, độ dài và thời gian ước tính.
class RouteResult {
  const RouteResult({required this.points, required this.distanceMeters, required this.duration});

  final List<LatLng> points;
  final double distanceMeters;
  final Duration duration;
}

class RouteException implements Exception {
  const RouteException(this.message);

  /// Thông báo hiển thị cho người dùng.
  final String message;

  @override
  String toString() => 'RouteException: $message';
}

abstract interface class RouteService {
  /// Tìm đường từ [from] tới [to]. Lỗi (mất mạng, không có đường…) ném [RouteException].
  Future<RouteResult> route(LatLng from, LatLng to, TravelMode mode);
}

/// Tìm đường qua máy chủ OSRM công cộng của FOSSGIS — chính là máy chủ openstreetmap.org dùng
/// để chỉ đường. Miễn phí, không cần key.
///
/// Chính sách sử dụng (https://routing.openstreetmap.de/about.html): chỉ cho lượng dùng nhỏ,
/// tối đa 1 yêu cầu/giây, User-Agent định danh app, hiển thị ghi công và liên kết
/// "sửa bản đồ". Khi phát hành rộng, đổi [baseUrl] sang máy chủ OSRM riêng hoặc dịch vụ trả phí.
class OsrmRouteService implements RouteService {
  OsrmRouteService({
    http.Client? client,
    this.baseUrl = 'https://routing.openstreetmap.de',
    this.minInterval = const Duration(seconds: 1),
    this.timeout = const Duration(seconds: 12),
  }) : _client = client ?? http.Client();

  static const userAgent = 'FMap/1.0 (com.friendmap.app)';
  static const attribution = 'Chỉ đường: OSRM · FOSSGIS';
  static final fixTheMapUrl = Uri.parse('https://www.openstreetmap.org/fixthemap');

  final http.Client _client;
  final String baseUrl;

  /// Khoảng cách tối thiểu giữa hai yêu cầu (chính sách: tối đa 1 yêu cầu/giây).
  final Duration minInterval;
  final Duration timeout;

  Future<void> _gate = Future.value();
  DateTime? _lastRequestAt;

  @override
  Future<RouteResult> route(LatLng from, LatLng to, TravelMode mode) async {
    await _waitTurn();
    final uri = Uri.parse('$baseUrl/${mode.profile}/route/v1/driving/'
        '${_coord(from)};${_coord(to)}?overview=full&geometries=geojson');

    final http.Response res;
    try {
      res = await _client.get(uri, headers: {'User-Agent': userAgent}).timeout(timeout);
    } on TimeoutException {
      throw const RouteException('Máy chủ chỉ đường không phản hồi');
    } catch (_) {
      throw const RouteException('Không kết nối được máy chủ chỉ đường');
    }
    return parse(res.statusCode, res.bodyBytes);
  }

  /// Đọc phản hồi OSRM (tách riêng để kiểm thử).
  static RouteResult parse(int statusCode, List<int> bodyBytes) {
    Map<String, dynamic>? body;
    try {
      body = jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      body = null;
    }
    final code = body?['code'];
    if (code == 'NoRoute' || code == 'NoSegment') {
      throw const RouteException('Không tìm được đường đi');
    }
    if (statusCode == 429) {
      throw const RouteException('Máy chủ chỉ đường đang bận, thử lại sau');
    }
    final routes = body?['routes'];
    if (statusCode != 200 || code != 'Ok' || routes is! List || routes.isEmpty) {
      throw RouteException('Máy chủ chỉ đường báo lỗi ($statusCode)');
    }
    try {
      final route = routes.first as Map<String, dynamic>;
      final coords = (route['geometry'] as Map<String, dynamic>)['coordinates'] as List;
      final points = [
        for (final c in coords.cast<List>())
          LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
      ];
      if (points.length < 2) throw const FormatException('route has < 2 points');
      return RouteResult(
        points: points,
        distanceMeters: (route['distance'] as num).toDouble(),
        duration: Duration(seconds: (route['duration'] as num).round()),
      );
    } catch (_) {
      throw const RouteException('Dữ liệu đường đi không hợp lệ');
    }
  }

  /// Xếp hàng các yêu cầu để cách nhau ít nhất [minInterval].
  Future<void> _waitTurn() {
    final turn = _gate.then((_) async {
      final last = _lastRequestAt;
      if (last != null) {
        final wait = minInterval - DateTime.now().difference(last);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
      }
      _lastRequestAt = DateTime.now();
    });
    _gate = turn;
    return turn;
  }

  static String _coord(LatLng p) =>
      '${p.longitude.toStringAsFixed(6)},${p.latitude.toStringAsFixed(6)}';
}
