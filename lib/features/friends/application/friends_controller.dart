import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/utils/logger.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/friend_request.dart';
import '../../../data/models/friendship.dart';
import '../../../data/repositories/friend_repository.dart';
import '../../../data/repositories/user_repository.dart';

/// Quan hệ giữa mình và một người dùng khác (dùng cho màn hình tìm kiếm).
enum Relation { self, friend, outgoingPending, incomingPending, blocked, none }

/// Danh sách bạn bè, lời mời đến/đi và danh sách chặn của người dùng hiện tại (realtime).
class FriendsController extends ChangeNotifier {
  FriendsController(this._repo, this._users);

  final FriendRepository _repo;
  final UserRepository _users;

  String? _uid;
  final List<StreamSubscription<dynamic>> _subs = [];

  List<Friendship> _friendships = [];
  List<FriendRequest> _incoming = [];
  List<FriendRequest> _outgoing = [];
  Set<String> _blocked = {};
  final Map<String, AppUser> _profiles = {};
  bool _loading = false;
  Object? _error;

  String? get uid => _uid;
  bool get loading => _loading;
  Object? get error => _error;
  List<FriendRequest> get incoming => _incoming;
  List<FriendRequest> get outgoing => _outgoing;
  Set<String> get blocked => _blocked;

  List<String> get friendUids =>
      _uid == null ? const [] : _friendships.map((f) => f.otherUid(_uid!)).toList();

  /// Bạn bè sắp xếp theo tên.
  List<String> get sortedFriendUids {
    final list = friendUids.toList();
    list.sort((a, b) => (profile(a)?.name.toLowerCase() ?? a)
        .compareTo(profile(b)?.name.toLowerCase() ?? b));
    return list;
  }

  AppUser? profile(String uid) => _profiles[uid] ?? _users.cached(uid);

  void bindUser(String? uid) {
    if (uid == _uid) return;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _uid = uid;
    _friendships = [];
    _incoming = [];
    _outgoing = [];
    _blocked = {};
    _profiles.clear();
    _error = null;
    _loading = uid != null;
    notifyListeners();
    if (uid == null) return;

    _subs.add(_repo.watchFriendships(uid).listen((list) {
      _friendships = list;
      _loading = false;
      _loadProfiles(list.map((f) => f.otherUid(uid)));
      notifyListeners();
    }, onError: _onError));
    _subs.add(_repo.watchIncoming(uid).listen((list) {
      _incoming = list;
      _loadProfiles(list.map((r) => r.fromUid));
      notifyListeners();
    }, onError: _onError));
    _subs.add(_repo.watchOutgoing(uid).listen((list) {
      _outgoing = list;
      _loadProfiles(list.map((r) => r.toUid));
      notifyListeners();
    }, onError: _onError));
    _subs.add(_repo.watchBlocked(uid).listen((list) {
      _blocked = list.toSet();
      _loadProfiles(list);
      notifyListeners();
    }, onError: _onError));
  }

  void _onError(Object e, StackTrace st) {
    AppLogger.error('Friends', 'Lỗi tải dữ liệu bạn bè', e, st);
    _error = e;
    _loading = false;
    notifyListeners();
  }

  Future<void> _loadProfiles(Iterable<String> uids, {bool force = false}) async {
    final missing = uids.where((u) => force || !_profiles.containsKey(u)).toSet();
    if (missing.isEmpty) return;
    if (force) {
      for (final u in missing) {
        await _users.getUser(u, forceRefresh: true).catchError((_) => null);
      }
    }
    final loaded = await _users.getUsers(missing);
    _profiles.addAll(loaded);
    notifyListeners();
  }

  /// Kéo để làm mới: tải lại hồ sơ (tên, avatar) của bạn bè.
  Future<void> refreshProfiles() async {
    await _loadProfiles({
      ...friendUids,
      ..._incoming.map((r) => r.fromUid),
      ..._outgoing.map((r) => r.toUid),
    }, force: true);
  }

  void rememberProfile(AppUser user) {
    _profiles[user.uid] = user;
  }

  Relation relationTo(String other) {
    if (other == _uid) return Relation.self;
    if (_blocked.contains(other)) return Relation.blocked;
    if (friendUids.contains(other)) return Relation.friend;
    if (_outgoing.any((r) => r.toUid == other)) return Relation.outgoingPending;
    if (_incoming.any((r) => r.fromUid == other)) return Relation.incomingPending;
    return Relation.none;
  }

  FriendRequest? incomingFrom(String other) {
    for (final r in _incoming) {
      if (r.fromUid == other) return r;
    }
    return null;
  }

  FriendRequest? outgoingTo(String other) {
    for (final r in _outgoing) {
      if (r.toUid == other) return r;
    }
    return null;
  }

  // ---------------- Hành động ----------------

  String get _me {
    final uid = _uid;
    if (uid == null) throw StateError('Chưa đăng nhập');
    return uid;
  }

  Future<SendRequestResult> sendRequest(String other) =>
      _repo.sendRequest(me: _me, other: other);

  Future<void> accept(FriendRequest request) =>
      _repo.acceptRequest(me: _me, request: request);

  Future<void> decline(FriendRequest request) => _repo.declineRequest(request);

  Future<void> cancel(FriendRequest request) => _repo.cancelRequest(request);

  Future<void> unfriend(String other) => _repo.unfriend(me: _me, other: other);

  Future<void> block(String other) => _repo.block(me: _me, other: other);

  Future<void> unblock(String other) => _repo.unblock(me: _me, other: other);

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
