import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/utils/logger.dart';
import '../data/route_service.dart';

enum RouteStatus {
  /// Chưa chọn ai.
  idle,

  /// Đã chọn bạn bè nhưng chưa có vị trí của mình.
  needMyLocation,

  /// Đang tìm đường lần đầu (chưa có tuyến nào để vẽ).
  loading,

  /// Đã có tuyến đường.
  ready,

  /// Không tìm được đường — chỉ vẽ đường thẳng.
  failed,
}

/// Đường đi từ vị trí của mình tới một người bạn đang được chọn trên bản đồ.
///
/// Màn hình bản đồ gọi [show] khi chọn bạn, rồi [updateEndpoints] mỗi khi vị trí của mình hoặc
/// của bạn thay đổi. Chỉ tìm lại đường khi một đầu dịch chuyển ≥ [rerouteDistanceMeters] và đã qua
/// [rerouteInterval] kể từ lần tìm trước — tránh dội yêu cầu vào máy chủ chỉ đường.
class RouteController extends ChangeNotifier {
  RouteController(
    this._service, {
    this.rerouteDistanceMeters = 150,
    this.rerouteInterval = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const _distance = Distance();

  final RouteService _service;
  final double rerouteDistanceMeters;
  final Duration rerouteInterval;
  final DateTime Function() _now;

  String? _targetUid;
  TravelMode _mode = TravelMode.car;
  RouteStatus _status = RouteStatus.idle;
  RouteResult? _route;
  String? _error;

  LatLng? _from;
  LatLng? _to;
  LatLng? _requestedFrom;
  LatLng? _requestedTo;
  DateTime? _requestedAt;
  bool _inFlight = false;
  bool _immediateAfterFlight = false;
  int _generation = 0;
  Timer? _rerouteTimer;
  bool _fitPending = false;
  bool _disposed = false;

  String? get targetUid => _targetUid;
  TravelMode get mode => _mode;
  RouteStatus get status => _status;
  bool get active => _targetUid != null;

  /// Tuyến đường theo phố (null khi đang tìm lần đầu hoặc không tìm được).
  RouteResult? get route => _route;

  /// Lý do không tìm được đường (khi [status] là [RouteStatus.failed]).
  String? get error => _error;

  /// Vị trí hiện tại của hai đầu (có thể đã lệch chút so với [route] trong lúc chờ tìm lại).
  LatLng? get from => _from;
  LatLng? get to => _to;

  /// Khoảng cách đường chim bay giữa hai đầu, tính bằng mét.
  double? get straightDistanceMeters {
    final a = _from;
    final b = _to;
    return a == null || b == null ? null : _distance(a, b);
  }

  /// Bắt đầu chỉ đường tới [uid].
  void show(String uid) {
    if (uid == _targetUid) return;
    _reset();
    _targetUid = uid;
    _status = RouteStatus.loading;
    _notify();
  }

  void clear() {
    if (_targetUid == null) return;
    _reset();
    _targetUid = null;
    _status = RouteStatus.idle;
    _notify();
  }

  void setMode(TravelMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    if (_targetUid != null) {
      final from = _from;
      final to = _to;
      _reset();
      _from = from;
      _to = to;
      _status = from == null ? RouteStatus.needMyLocation : RouteStatus.loading;
      _maybeFetch();
    }
    _notify();
  }

  /// Tìm lại ngay (nút "Thử lại").
  void retry() {
    if (_targetUid == null || _from == null || _to == null || _inFlight) return;
    _fetch();
  }

  /// Gọi mỗi khi vị trí của mình ([from]) hoặc của người bạn ([to]) thay đổi.
  ///
  /// [immediate]: nếu một đầu đã dịch chuyển xa, tìm lại ngay không chờ [rerouteInterval]
  /// (vd: vừa có vị trí GPS mới, vị trí dùng trước đó có thể đã cũ).
  void updateEndpoints(LatLng? from, LatLng? to, {bool immediate = false}) {
    if (_targetUid == null) return;
    _from = from;
    _to = to;
    if (from == null || to == null) {
      final next = from == null ? RouteStatus.needMyLocation : RouteStatus.loading;
      if (_route == null && _status != next) {
        _status = next;
        _notify();
      }
      return;
    }
    if (_status == RouteStatus.needMyLocation) {
      _status = RouteStatus.loading;
      _notify();
    }
    _maybeFetch(immediate: immediate);
  }

  /// Trả về true đúng một lần sau khi có kết quả đầu tiên cho người bạn / phương tiện đang chọn,
  /// để màn hình căn camera vừa tuyến đường (không căn lại mỗi lần tìm lại do di chuyển).
  bool takeFitRequest() {
    if (!_fitPending || (_status != RouteStatus.ready && _status != RouteStatus.failed)) {
      return false;
    }
    _fitPending = false;
    return true;
  }

  void _maybeFetch({bool immediate = false}) {
    final from = _from;
    final to = _to;
    if (from == null || to == null) return;
    if (_inFlight) {
      _immediateAfterFlight |= immediate;
      return;
    }
    final lastFrom = _requestedFrom;
    final lastTo = _requestedTo;
    final lastAt = _requestedAt;
    if (lastFrom == null || lastTo == null || lastAt == null) {
      _fetch();
      return;
    }
    final moved = math.max(_distance(from, lastFrom), _distance(to, lastTo));
    if (moved < rerouteDistanceMeters) return;
    final wait = rerouteInterval - _now().difference(lastAt);
    if (immediate || wait <= Duration.zero) {
      _fetch();
    } else {
      _rerouteTimer ??= Timer(wait, () {
        _rerouteTimer = null;
        _maybeFetch();
      });
    }
  }

  Future<void> _fetch() async {
    final from = _from!;
    final to = _to!;
    _rerouteTimer?.cancel();
    _rerouteTimer = null;
    final generation = ++_generation;
    _requestedFrom = from;
    _requestedTo = to;
    _requestedAt = _now();
    _inFlight = true;
    if (_route == null && _status != RouteStatus.loading) {
      _status = RouteStatus.loading;
      _notify();
    }

    RouteResult? result;
    String? error;
    try {
      result = await _service.route(from, to, _mode);
    } on RouteException catch (e) {
      error = e.message;
    } catch (e) {
      AppLogger.warn('Route', 'Lỗi tìm đường', e);
      error = 'Không tìm được đường đi';
    }
    // Đã đổi người / phương tiện / hủy trong lúc chờ → bỏ kết quả cũ.
    if (_disposed || generation != _generation) return;
    _inFlight = false;

    if (result != null) {
      _route = result;
      _error = null;
      _status = RouteStatus.ready;
    } else if (_route == null) {
      _error = error;
      _status = RouteStatus.failed;
    }
    // Tìm lại thất bại nhưng đã có tuyến cũ → giữ tuyến cũ.
    _notify();
    // Vị trí có thể đã đổi trong lúc chờ.
    final immediate = _immediateAfterFlight;
    _immediateAfterFlight = false;
    _maybeFetch(immediate: immediate);
  }

  void _reset() {
    _generation++;
    _rerouteTimer?.cancel();
    _rerouteTimer = null;
    _inFlight = false;
    _immediateAfterFlight = false;
    _route = null;
    _error = null;
    _from = null;
    _to = null;
    _requestedFrom = null;
    _requestedTo = null;
    _requestedAt = null;
    _fitPending = true;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _rerouteTimer?.cancel();
    super.dispose();
  }
}
