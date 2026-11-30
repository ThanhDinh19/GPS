import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/utils/logger.dart';
import '../../../data/models/app_user.dart';
import '../../../data/repositories/user_repository.dart';
import '../data/auth_repository.dart';

enum SessionStatus {
  /// Đang kiểm tra phiên đăng nhập / tải hồ sơ.
  initializing,
  signedOut,

  /// Đã đăng nhập nhưng chưa tạo hồ sơ (username, tên hiển thị).
  needsProfile,
  ready,
}

typedef SignOutHook = Future<void> Function(String uid);

/// Trạng thái đăng nhập + hồ sơ của người dùng hiện tại. Router dựa vào đây để điều hướng.
class SessionController extends ChangeNotifier {
  SessionController({required AuthRepository auth, required UserRepository users})
      : _auth = auth,
        _users = users {
    _authSub = _auth.authStateChanges().listen(_onAuthChanged);
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final List<SignOutHook> _beforeSignOut = [];

  StreamSubscription<String?>? _authSub;
  StreamSubscription<AppUser?>? _profileSub;

  SessionStatus _status = SessionStatus.initializing;
  String? _uid;
  AppUser? _user;
  Object? _profileError;

  SessionStatus get status => _status;
  String? get uid => _uid;
  AppUser? get user => _user;
  String? get email => _auth.currentEmail;
  bool get isReady => _status == SessionStatus.ready;
  Object? get profileError => _profileError;

  /// uid chỉ khi đã sẵn sàng (đăng nhập + có hồ sơ).
  String? get readyUid => isReady ? _uid : null;

  /// Các tác vụ cần chạy khi vẫn còn đăng nhập (vd: gỡ FCM token).
  void addBeforeSignOutHook(SignOutHook hook) => _beforeSignOut.add(hook);

  void _onAuthChanged(String? uid) {
    if (uid == _uid && _status != SessionStatus.initializing) return;
    _profileSub?.cancel();
    _uid = uid;
    _user = null;
    _profileError = null;
    _deletingAccount = false;
    _latestProfileMissing = false;

    if (uid == null) {
      _users.clearCache();
      _setStatus(SessionStatus.signedOut);
      return;
    }

    _setStatus(SessionStatus.initializing);
    var touched = false;
    _profileSub = _users.watchUser(uid).listen(
      (user) {
        _latestProfileMissing = user == null;
        // Đang xóa tài khoản: bỏ qua sự kiện "hồ sơ bị xóa" để không nhảy sang màn tạo hồ sơ.
        if (user == null && _deletingAccount) return;
        _user = user;
        _profileError = null;
        if (user != null && !touched) {
          touched = true;
          _users.touchLastSeen(uid).catchError((Object e) {
            AppLogger.warn('Session', 'Không cập nhật được lastSeenAt', e);
          });
        }
        _setStatus(user == null ? SessionStatus.needsProfile : SessionStatus.ready);
      },
      onError: (Object e, StackTrace st) {
        AppLogger.error('Session', 'Lỗi tải hồ sơ', e, st);
        _profileError = e;
        notifyListeners();
      },
    );
  }

  bool _deletingAccount = false;
  bool _latestProfileMissing = false;

  /// Gọi trước khi xóa dữ liệu tài khoản.
  void markDeletingAccount() => _deletingAccount = true;

  /// Gọi khi xóa tài khoản thất bại giữa chừng — đồng bộ lại trạng thái hồ sơ.
  void cancelDeletingAccount() {
    _deletingAccount = false;
    if (_latestProfileMissing && _uid != null) {
      _user = null;
      _setStatus(SessionStatus.needsProfile);
    }
  }

  void _setStatus(SessionStatus status) {
    _status = status;
    notifyListeners();
  }

  Future<void> signOut() async {
    final uid = _uid;
    if (uid != null) {
      for (final hook in _beforeSignOut) {
        try {
          await hook(uid).timeout(const Duration(seconds: 5));
        } catch (e) {
          AppLogger.warn('Session', 'Hook trước khi đăng xuất bị lỗi', e);
        }
      }
    }
    await _auth.signOut();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _profileSub?.cancel();
    super.dispose();
  }
}
