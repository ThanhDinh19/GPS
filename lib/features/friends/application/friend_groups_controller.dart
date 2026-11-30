import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../data/models/friend_group.dart';
import '../../../data/repositories/group_repository.dart';

/// Nhóm bạn của người dùng hiện tại (realtime).
class FriendGroupsController extends ChangeNotifier {
  FriendGroupsController(this._repo);

  final GroupRepository _repo;

  String? _uid;
  StreamSubscription<List<FriendGroup>>? _sub;
  List<FriendGroup> _groups = const [];
  bool _loaded = false;

  List<FriendGroup> get groups => _groups;
  bool get loaded => _loaded;

  FriendGroup? byId(String id) {
    for (final g in _groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  void bindUser(String? uid) {
    if (uid == _uid) return;
    _sub?.cancel();
    _uid = uid;
    _groups = const [];
    _loaded = false;
    notifyListeners();
    if (uid == null) return;
    _sub = _repo.watchGroups(uid).listen((groups) {
      _groups = groups..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _loaded = true;
      notifyListeners();
    }, onError: (Object e, StackTrace st) {
      AppLogger.error('Groups', 'Lỗi tải nhóm bạn', e, st);
    });
  }

  String get _me {
    final uid = _uid;
    if (uid == null) throw StateError('Chưa đăng nhập');
    return uid;
  }

  static String? validateName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Vui lòng nhập tên nhóm';
    if (v.length > 40) return 'Tên nhóm tối đa 40 ký tự';
    return null;
  }

  Future<void> createGroup(String name, List<String> members) async {
    if (_groups.length >= FriendGroup.maxGroups) {
      throw const AppException('Bạn chỉ có thể tạo tối đa ${FriendGroup.maxGroups} nhóm.');
    }
    final group = FriendGroup(id: FriendGroup.newId(), name: name.trim(), members: members);
    await _repo.saveGroups(_me, [..._groups, group]);
  }

  Future<void> updateGroup(FriendGroup group) async {
    await _repo.saveGroups(_me, [
      for (final g in _groups) g.id == group.id ? group : g,
    ]);
  }

  Future<void> deleteGroup(String id) async {
    await _repo.saveGroups(_me, _groups.where((g) => g.id != id).toList());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
