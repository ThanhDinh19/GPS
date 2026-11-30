import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../data/repositories/location_repository.dart';
import '../domain/location_sample.dart';
import '../domain/upload_policy.dart';
import 'permission_controller.dart';

enum TrackingState {
  /// Không chia sẻ (hoặc chưa đăng nhập).
  off,

  /// Đang khởi động GPS.
  starting,

  /// Đang lấy vị trí và gửi theo quy tắc cập nhật.
  active,

  /// App đang chạy nền nhưng không bật / không có quyền cập nhật nền.
  pausedInBackground,

  /// Thiếu quyền vị trí (bị từ chối hoặc bị thu hồi).
  permissionNeeded,

  /// GPS / dịch vụ vị trí của thiết bị đang tắt.
  serviceDisabled,

  error,
}

/// Lấy vị trí từ GPS và gửi lên Firestore khi người dùng bật chia sẻ.
///
/// - Foreground: stream vị trí thường.
/// - Background (Android): foreground service loại `location` kèm thông báo cố định,
///   giữ cập nhật khi app chạy nền / khóa màn hình. iOS: `allowBackgroundLocationUpdates`.
/// - Không bảo đảm chạy sau khi người dùng force-stop app hoặc hệ điều hành dừng tiến trình.
class LocationTrackingController extends ChangeNotifier with WidgetsBindingObserver {
  LocationTrackingController({
    required LocationRepository repository,
    required PermissionController permissions,
    UploadPolicy policy = const UploadPolicy(),
  })  : _repo = repository,
        _permissions = permissions,
        _policy = policy {
    WidgetsBinding.instance.addObserver(this);
  }

  final LocationRepository _repo;
  final PermissionController _permissions;
  final UploadPolicy _policy;

  String? _uid;
  bool _sharingEnabled = false;
  bool _backgroundEnabled = false;
  bool _inForeground = true;

  StreamSubscription<Position>? _positionSub;
  StreamSubscription<ServiceStatus>? _serviceSub;
  bool? _streamIsBackground;

  bool _evaluating = false;
  bool _needsReevaluate = false;

  TrackingState _state = TrackingState.off;
  LocationSample? _lastSample;
  LocationSample? _lastUploaded;
  DateTime? _lastAckAt;
  int _pendingWrites = 0;
  String? _lastError;

  TrackingState get state => _state;

  /// Vị trí GPS mới nhất trên thiết bị (kể cả khi không gửi).
  LocationSample? get lastSample => _lastSample;

  /// Vị trí mới nhất đã gửi (có thể còn nằm trong hàng đợi offline).
  LocationSample? get lastUploaded => _lastUploaded;

  /// Thời điểm server xác nhận lần ghi gần nhất.
  DateTime? get lastAckAt => _lastAckAt;

  /// Số lệnh ghi chưa được server xác nhận (thường do mất mạng).
  int get pendingWrites => _pendingWrites;
  String? get lastError => _lastError;

  /// Stream hiện tại có chạy chế độ nền không.
  bool get runningInBackgroundMode => _positionSub != null && (_streamIsBackground ?? false);

  /// Cập nhật cấu hình; tự bật/tắt GPS cho phù hợp.
  void configure({
    required String? uid,
    required bool sharingEnabled,
    required bool backgroundEnabled,
  }) {
    if (uid == _uid &&
        sharingEnabled == _sharingEnabled &&
        backgroundEnabled == _backgroundEnabled) {
      return;
    }
    if (uid != _uid) {
      _lastUploaded = null;
      _lastSample = null;
      _lastAckAt = null;
      _pendingWrites = 0;
    }
    if (!sharingEnabled) _lastUploaded = null;
    _uid = uid;
    _sharingEnabled = sharingEnabled;
    _backgroundEnabled = backgroundEnabled;
    evaluate();
  }

  /// Kiểm tra lại toàn bộ điều kiện (quyền, GPS, vòng đời app) rồi bật/tắt stream.
  Future<void> evaluate() async {
    if (_evaluating) {
      _needsReevaluate = true;
      return;
    }
    _evaluating = true;
    try {
      do {
        _needsReevaluate = false;
        await _evaluateOnce();
      } while (_needsReevaluate);
    } finally {
      _evaluating = false;
    }
  }

  Future<void> _evaluateOnce() async {
    if (_uid == null || !_sharingEnabled) {
      await _stopStream();
      _setState(TrackingState.off);
      return;
    }

    await _permissions.refresh();
    _watchServiceStatus();

    if (!_permissions.serviceEnabled) {
      await _stopStream();
      _setState(TrackingState.serviceDisabled);
      return;
    }
    if (!_permissions.hasForeground) {
      await _stopStream();
      _setState(TrackingState.permissionNeeded);
      return;
    }

    final wantBackground = _backgroundEnabled && _permissions.hasBackground;
    if (!_inForeground && !wantBackground) {
      await _stopStream();
      _setState(TrackingState.pausedInBackground);
      return;
    }

    if (_positionSub != null && _streamIsBackground == wantBackground) {
      if (_state != TrackingState.active) _setState(TrackingState.active);
      return;
    }
    // Android không cho khởi động foreground service khi app đang ở nền.
    if (!_inForeground) return;

    await _stopStream();
    _startStream(background: wantBackground);
  }

  void _startStream({required bool background}) {
    _setState(TrackingState.starting);
    _streamIsBackground = background;
    AppLogger.info('Tracking', 'Bắt đầu stream vị trí (background=$background)');
    _positionSub = Geolocator.getPositionStream(
      locationSettings: _buildSettings(background),
    ).listen(_onPosition, onError: _onStreamError);
  }

  LocationSettings _buildSettings(bool background) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        intervalDuration: TrackingConfig.gpsInterval,
        foregroundNotificationConfig: background
            ? const ForegroundNotificationConfig(
                notificationTitle: 'FriendMap đang chia sẻ vị trí',
                notificationText:
                    'Bạn bè được phép có thể xem vị trí mới nhất của bạn. Tắt trong mục Chia sẻ vị trí.',
                notificationChannelName: 'Chia sẻ vị trí',
                notificationIcon: AndroidResource(name: 'ic_stat_location'),
                setOngoing: true,
              )
            : null,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        activityType: ActivityType.other,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: background,
        showBackgroundLocationIndicator: background,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 0);
  }

  void _onPosition(Position p) {
    final sample = LocationSample(
      latitude: p.latitude,
      longitude: p.longitude,
      accuracy: p.accuracy,
      // geolocator trả về timestamp UTC → đổi sang giờ địa phương để hiển thị.
      timestamp: p.timestamp.toLocal(),
    );
    _lastSample = sample;
    if (_state != TrackingState.active) _state = TrackingState.active;

    final uid = _uid;
    if (uid != null && _sharingEnabled) {
      final decision = _policy.evaluate(candidate: sample, lastUploaded: _lastUploaded);
      if (decision.shouldUpload) {
        AppLogger.info('Tracking', 'Gửi vị trí: $decision');
        _upload(uid, sample);
      }
    }
    notifyListeners();
  }

  void _upload(String uid, LocationSample sample) {
    _lastUploaded = sample;
    _pendingWrites++;
    _repo.uploadLocation(uid, sample).then((_) {
      _lastAckAt = DateTime.now();
      _lastError = null;
    }).catchError((Object e) {
      AppLogger.warn('Tracking', 'Gửi vị trí thất bại', e);
      _lastError = describeError(e);
      // Nếu server từ chối (vd: chia sẻ đã tắt ở thiết bị khác) → thử lại ở lần sau.
      if (identical(_lastUploaded, sample)) _lastUploaded = null;
    }).whenComplete(() {
      _pendingWrites = (_pendingWrites - 1).clamp(0, 1 << 30);
      notifyListeners();
    });
  }

  void _onStreamError(Object e) {
    AppLogger.warn('Tracking', 'Lỗi stream vị trí', e);
    _positionSub?.cancel();
    _positionSub = null;
    _streamIsBackground = null;
    if (e is LocationServiceDisabledException) {
      _setState(TrackingState.serviceDisabled);
    } else if (e is PermissionDeniedException) {
      _setState(TrackingState.permissionNeeded);
    } else {
      _lastError = e.toString();
      _setState(TrackingState.error);
    }
  }

  void _watchServiceStatus() {
    if (_serviceSub != null || kIsWeb) return;
    try {
      _serviceSub = Geolocator.getServiceStatusStream().listen(
        (_) => evaluate(),
        onError: (Object e) => AppLogger.warn('Tracking', 'Service status stream lỗi', e),
      );
    } catch (e) {
      AppLogger.warn('Tracking', 'Không theo dõi được trạng thái GPS', e);
    }
  }

  Future<void> _stopStream() async {
    final sub = _positionSub;
    _positionSub = null;
    _streamIsBackground = null;
    if (sub != null) {
      AppLogger.info('Tracking', 'Dừng stream vị trí');
      await sub.cancel();
    }
  }

  void _setState(TrackingState s) {
    _state = s;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _inForeground = true;
        evaluate();
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _inForeground = false;
        evaluate();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positionSub?.cancel();
    _serviceSub?.cancel();
    super.dispose();
  }
}
