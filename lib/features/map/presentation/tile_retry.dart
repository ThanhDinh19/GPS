import 'dart:async';

/// Hẹn tải lại các ô bản đồ bị lỗi (mở app lúc mất mạng, mạng chập chờn…).
///
/// flutter_map mặc định KHÔNG thử lại ô đã lỗi → bản đồ xám mãi cho tới khi người dùng
/// kéo sang chỗ khác. Thời gian chờ giãn dần (5 s → 10 s → … → tối đa 2 phút) để không dội
/// yêu cầu vào máy chủ bản đồ khi lỗi kéo dài.
///
/// Dùng cùng `TileLayer`:
/// ```dart
/// TileLayer(
///   errorTileCallback: (_, _, _) => retry.onTileError(),
///   reset: retry.resets,
///   evictErrorTileStrategy: EvictErrorTileStrategy.dispose, // bắt buộc
/// )
/// ```
/// Thiếu `EvictErrorTileStrategy.dispose` thì ảnh lỗi nằm lại trong bộ nhớ đệm và lần tải
/// lại vẫn dùng ảnh lỗi đó.
class TileRetry {
  TileRetry({
    this.minDelay = const Duration(seconds: 5),
    this.maxDelay = const Duration(minutes: 2),
  }) : _delay = minDelay;

  final Duration minDelay;
  final Duration maxDelay;

  final _resets = StreamController<void>.broadcast();
  Timer? _timer;
  Duration _delay;

  /// Phát sự kiện khi cần tải lại toàn bộ ô đang hiển thị.
  Stream<void> get resets => _resets.stream;

  /// Đang hẹn tải lại.
  bool get pending => _timer != null;

  /// Gọi mỗi khi một ô tải lỗi; nhiều lỗi liên tiếp chỉ tạo một lần hẹn.
  void onTileError() {
    if (_timer != null || _resets.isClosed) return;
    final delay = _delay;
    _delay = delay * 2 > maxDelay ? maxDelay : delay * 2;
    _timer = Timer(delay, _fire);
  }

  /// Thử lại ngay nếu đang chờ (vd: người dùng quay lại app — thường là đã có mạng).
  void retryNow() {
    if (_timer == null) return;
    _delay = minDelay;
    _fire();
  }

  void _fire() {
    _timer?.cancel();
    _timer = null;
    if (!_resets.isClosed) _resets.add(null);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _resets.close();
  }
}
