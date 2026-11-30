import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../data/models/user_location.dart';
import '../../../data/repositories/location_repository.dart';

enum FriendLocationStatus {
  loading,

  /// Có vị trí.
  available,

  /// Được phép xem nhưng chưa có dữ liệu vị trí.
  noData,

  /// Người bạn không chia sẻ cho mình (Security Rules từ chối) hoặc đã tắt chia sẻ.
  notShared,
}

class FriendLocationEntry {
  const FriendLocationEntry(this.uid, this.status, [this.location]);

  final String uid;
  final FriendLocationStatus status;
  final UserLocation? location;
}

/// Lắng nghe realtime vị trí mới nhất của từng người bạn.
///
/// Mỗi bạn bè là một listener `locations/{uid}` riêng (không bao giờ đọc cả collection).
/// Khi bị từ chối quyền, thử lại định kỳ vì người bạn có thể bật chia sẻ sau đó.
/// Tạm ngắt listener khi app chạy nền để tiết kiệm pin và lượt đọc Firestore.
class FriendLocationsController extends ChangeNotifier with WidgetsBindingObserver {
  FriendLocationsController(this._repo) {
    WidgetsBinding.instance.addObserver(this);
  }

  static const retryDelay = Duration(seconds: 60);

  final LocationRepository _repo;

  String? _myUid;
  Set<String> _friendUids = {};
  final Map<String, StreamSubscription<UserLocation?>> _subs = {};
  final Map<String, Timer> _retryTimers = {};
  final Map<String, FriendLocationEntry> _entries = {};
  bool _active = true;

  FriendLocationEntry entry(String uid) =>
      _entries[uid] ?? FriendLocationEntry(uid, FriendLocationStatus.loading);

  /// Các bạn bè hiện đang có vị trí để hiển thị trên bản đồ.
  List<FriendLocationEntry> get available => _entries.values
      .where((e) => e.status == FriendLocationStatus.available && e.location != null)
      .toList();

  void update({required String? myUid, required List<String> friendUids}) {
    if (myUid != _myUid) {
      _cancelAll();
      _entries.clear();
      _myUid = myUid;
      _friendUids = {};
    }
    final next = myUid == null ? <String>{} : friendUids.toSet();
    final removed = _friendUids.difference(next);
    final added = next.difference(_friendUids);
    _friendUids = next;

    for (final uid in removed) {
      _cancel(uid);
      _entries.remove(uid);
    }
    if (_active) {
      for (final uid in added) {
        _subscribe(uid);
      }
    }
    if (removed.isNotEmpty || added.isNotEmpty) notifyListeners();
  }

  /// Kéo để làm mới: đăng ký lại tất cả listener.
  void refresh() {
    _cancelAll();
    if (_active) _friendUids.forEach(_subscribe);
  }

  void _subscribe(String uid) {
    _retryTimers.remove(uid)?.cancel();
    _subs[uid]?.cancel();
    _subs[uid] = _repo.watchLocation(uid).listen(
      (location) {
        _entries[uid] = location == null
            ? FriendLocationEntry(uid, FriendLocationStatus.noData)
            : FriendLocationEntry(uid, FriendLocationStatus.available, location);
        notifyListeners();
      },
      onError: (Object e) {
        if (!isPermissionDenied(e)) {
          AppLogger.warn('FriendLocations', 'Lỗi listener vị trí $uid', e);
        }
        // Bị từ chối (không được chia sẻ / đã thu hồi quyền) → xóa vị trí đang hiển thị.
        _entries[uid] = FriendLocationEntry(uid, FriendLocationStatus.notShared);
        _subs.remove(uid)?.cancel();
        notifyListeners();
        if (_active && _friendUids.contains(uid)) {
          _retryTimers[uid] = Timer(retryDelay, () => _subscribe(uid));
        }
      },
    );
  }

  void _cancel(String uid) {
    _subs.remove(uid)?.cancel();
    _retryTimers.remove(uid)?.cancel();
  }

  void _cancelAll() {
    for (final s in _subs.values) {
      s.cancel();
    }
    for (final t in _retryTimers.values) {
      t.cancel();
    }
    _subs.clear();
    _retryTimers.clear();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _active = false;
      _cancelAll();
    } else if (state == AppLifecycleState.resumed && !_active) {
      _active = true;
      _friendUids.forEach(_subscribe);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelAll();
    super.dispose();
  }
}
