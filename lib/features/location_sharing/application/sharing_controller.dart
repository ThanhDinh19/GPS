import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/logger.dart';
import '../../../data/models/friend_group.dart';
import '../../../data/models/sharing_settings.dart';
import '../../../data/repositories/location_repository.dart';

/// Cấu hình chia sẻ vị trí của người dùng hiện tại.
/// - `locationSharing/{uid}` (Firestore): bật/tắt, ai được xem — áp dụng cho mọi thiết bị.
/// - SharedPreferences: bật cập nhật nền — riêng từng thiết bị.
/// - Nhóm bạn được đưa vào qua [updateGroups] để tính lại danh sách người xem hiệu lực.
class SharingController extends ChangeNotifier {
  SharingController(this._repo, this._prefs);

  final LocationRepository _repo;
  final SharedPreferences _prefs;

  /// Thời gian chờ server xác nhận; quá thời gian thì lệnh ghi vẫn nằm trong
  /// hàng đợi offline của Firestore và tự đồng bộ khi có mạng.
  static const _writeTimeout = Duration(seconds: 8);

  String? _uid;
  StreamSubscription<SharingSettings>? _sub;
  SharingSettings _settings = SharingSettings.initial;
  bool _loaded = false;
  bool _backgroundEnabled = false;
  List<FriendGroup> _groups = const [];
  bool _groupsLoaded = false;
  bool _reconciling = false;

  SharingSettings get settings => _settings;
  bool get loaded => _loaded;
  bool get sharingEnabled => _loaded && _settings.sharingEnabled;
  bool get backgroundEnabled => _backgroundEnabled;
  List<FriendGroup> get groups => _groups;

  String _bgKey(String uid) => 'background_tracking_$uid';

  void bindUser(String? uid) {
    if (uid == _uid) return;
    _sub?.cancel();
    _uid = uid;
    _settings = SharingSettings.initial;
    _loaded = false;
    _groups = const [];
    _groupsLoaded = false;
    _backgroundEnabled = uid != null && (_prefs.getBool(_bgKey(uid)) ?? false);
    notifyListeners();
    if (uid == null) return;
    _sub = _repo.watchSharing(uid).listen((s) {
      _settings = s;
      _loaded = true;
      notifyListeners();
      _reconcile();
    }, onError: (Object e, StackTrace st) {
      AppLogger.error('Sharing', 'Lỗi tải cấu hình chia sẻ', e, st);
    });
    _ensureDefault(uid);
  }

  /// Lần đầu dùng (chưa có cấu hình trên server) → bật sẵn chia sẻ và tạo document,
  /// để Security Rules cho phép gửi vị trí. KHÔNG ghi đè lựa chọn người dùng đã lưu.
  Future<void> _ensureDefault(String uid) async {
    try {
      final existing = await _repo.getSharing(uid);
      if (_uid != uid) return; // đã đổi tài khoản trong lúc chờ
      if (existing == null) {
        await _repo.saveSharing(uid, SharingSettings.defaultOn);
      }
    } catch (e) {
      AppLogger.warn('Sharing', 'Không tạo được cấu hình chia sẻ mặc định', e);
    }
  }

  /// Gọi khi danh sách nhóm thay đổi (từ FriendGroupsController).
  void updateGroups(List<FriendGroup> groups, {required bool loaded}) {
    _groups = groups;
    _groupsLoaded = loaded;
    notifyListeners();
    _reconcile();
  }

  /// Nếu thành viên nhóm thay đổi (hoặc nhóm bị xóa) → tính lại và lưu danh sách người xem.
  /// Chỉ chạy khi CẢ cấu hình và nhóm đã tải xong, tránh xóa nhầm quyền lúc khởi động.
  Future<void> _reconcile() async {
    final uid = _uid;
    if (uid == null || !_loaded || !_groupsLoaded || _reconciling) return;
    if (_settings.isConsistentWith(_groups)) return;
    _reconciling = true;
    try {
      await _repo
          .saveSharing(uid, _settings.withSelection(groups: _groups))
          .timeout(_writeTimeout);
    } catch (e) {
      AppLogger.warn('Sharing', 'Chưa đồng bộ được danh sách người xem', e);
    } finally {
      _reconciling = false;
    }
  }

  String get _me {
    final uid = _uid;
    if (uid == null) throw StateError('Chưa đăng nhập');
    return uid;
  }

  /// Trả về `false` nếu lệnh ghi đang chờ mạng (sẽ tự đồng bộ sau).
  Future<bool> setSharingEnabled(bool enabled) async {
    final uid = _me;
    final writes = <Future<void>>[
      _repo.saveSharing(uid, _settings.copyWith(sharingEnabled: enabled)),
      // Chính sách: tắt chia sẻ thì xóa luôn vị trí đã lưu trên server.
      if (!enabled) _repo.deleteLocation(uid),
    ];
    return _awaitWrites(writes);
  }

  Future<bool> setMode(SharingMode mode) =>
      _awaitWrites([_repo.saveSharing(_me, _settings.copyWith(mode: mode))]);

  /// Chọn / bỏ chọn một người (lẻ).
  Future<bool> setViewerAllowed(String viewerUid, bool allowed) {
    final selected = _settings.selectedUids.toSet();
    allowed ? selected.add(viewerUid) : selected.remove(viewerUid);
    return _awaitWrites([
      _repo.saveSharing(
        _me,
        _settings.withSelection(selectedUids: selected.toList(), groups: _groups),
      ),
    ]);
  }

  /// Chọn / bỏ chọn cả nhóm.
  Future<bool> setGroupSelected(String groupId, bool selected) {
    final ids = _settings.selectedGroupIds.toSet();
    selected ? ids.add(groupId) : ids.remove(groupId);
    return _awaitWrites([
      _repo.saveSharing(
        _me,
        _settings.withSelection(selectedGroupIds: ids.toList(), groups: _groups),
      ),
    ]);
  }

  /// Tên các nhóm ĐANG ĐƯỢC CHỌN có chứa [viewerUid] (lý do người này được xem).
  List<String> groupsGranting(String viewerUid) {
    final selected = _settings.selectedGroupIds.toSet();
    return [
      for (final g in _groups)
        if (selected.contains(g.id) && g.members.contains(viewerUid)) g.name,
    ];
  }

  Future<void> setBackgroundEnabled(bool enabled) async {
    _backgroundEnabled = enabled;
    notifyListeners();
    await _prefs.setBool(_bgKey(_me), enabled);
  }

  Future<bool> _awaitWrites(List<Future<void>> writes) async {
    final all = Future.wait(writes);
    try {
      await all.timeout(_writeTimeout);
      return true;
    } on TimeoutException {
      all.catchError((Object e) {
        AppLogger.warn('Sharing', 'Ghi cấu hình chia sẻ thất bại sau khi chờ mạng', e);
        return <void>[];
      });
      return false;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
