import 'dart:async';

import 'package:gps/data/models/app_user.dart';
import 'package:gps/data/models/friend_request.dart';
import 'package:gps/data/models/friendship.dart';
import 'package:gps/data/models/sharing_settings.dart';
import 'package:gps/data/models/user_location.dart';
import 'package:gps/data/repositories/account_repository.dart';
import 'package:gps/data/repositories/friend_repository.dart';
import 'package:gps/data/repositories/location_repository.dart';
import 'package:gps/data/repositories/user_repository.dart';
import 'package:gps/features/auth/data/auth_repository.dart';
import 'package:gps/features/location_sharing/application/permission_controller.dart';
import 'package:gps/features/location_sharing/domain/location_sample.dart';

/// Quyền giả — tránh gọi plugin thật (platform channel không phản hồi trong widget test).
class FakePermissionController extends PermissionController {
  FakePermissionController({this.fakeAccess = LocationAccess.denied, this.fakeService = true});

  LocationAccess fakeAccess;
  bool fakeService;

  @override
  LocationAccess get access => fakeAccess;

  @override
  bool get serviceEnabled => fakeService;

  @override
  bool get notificationsGranted => true;

  @override
  bool get hasForeground =>
      fakeAccess == LocationAccess.whileInUse || fakeAccess == LocationAccess.always;

  @override
  bool get hasBackground => fakeAccess == LocationAccess.always;

  @override
  Future<void> refresh() async => notifyListeners();
}

/// Repository giả dùng cho widget test — không cần Firebase.
class FakeAuthRepository implements AuthRepository {
  final _controller = StreamController<String?>.broadcast();
  String? uid;
  final signInCalls = <(String, String)>[];
  Object? signInError;

  @override
  Stream<String?> authStateChanges() => _controller.stream;

  @override
  String? get currentUid => uid;

  @override
  String? get currentEmail => uid == null ? null : '$uid@test.vn';

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls.add((email, password));
    if (signInError != null) throw signInError!;
  }

  @override
  Future<void> register({required String email, required String password}) async {}

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> signOut() async => _controller.add(uid = null);

  Object? reauthError;

  @override
  Future<void> reauthenticate(String password) async {
    if (reauthError != null) throw reauthError!;
  }

  bool deleted = false;

  /// Giống thiết bị thật: phát sự kiện "đã đăng xuất" rồi mới hoàn tất (độ trễ mạng),
  /// nên router kịp chuyển trang TRƯỚC khi luồng xóa tài khoản chạy tiếp.
  @override
  Future<void> deleteCurrentUser() async {
    deleted = true;
    _controller.add(uid = null);
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  void emit(String? newUid) => _controller.add(uid = newUid);
}

class FakeAccountRepository implements AccountRepository {
  final deletedUids = <String>[];

  @override
  Future<void> deleteUserData({required String uid, required String? username}) async {
    deletedUids.add(uid);
  }
}

class FakeUserRepository implements UserRepository {
  FakeUserRepository(this.users);

  final Map<String, AppUser> users;

  @override
  AppUser? cached(String uid) => users[uid];

  @override
  Stream<AppUser?> watchUser(String uid) => Stream.value(users[uid]);

  @override
  Future<void> touchLastSeen(String uid) async {}

  @override
  void clearCache() {}

  @override
  Future<AppUser?> getUser(String uid, {bool forceRefresh = false}) async => users[uid];

  @override
  Future<Map<String, AppUser>> getUsers(Iterable<String> uids) async => {
        for (final u in uids)
          if (users[u] != null) u: users[u]!,
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeFriendRepository implements FriendRepository {
  final friendships = StreamController<List<Friendship>>.broadcast();
  final incoming = StreamController<List<FriendRequest>>.broadcast();
  final outgoing = StreamController<List<FriendRequest>>.broadcast();
  final blocked = StreamController<List<String>>.broadcast();
  final accepted = <FriendRequest>[];

  @override
  Stream<List<Friendship>> watchFriendships(String uid) => friendships.stream;

  @override
  Stream<List<FriendRequest>> watchIncoming(String uid) => incoming.stream;

  @override
  Stream<List<FriendRequest>> watchOutgoing(String uid) => outgoing.stream;

  @override
  Stream<List<String>> watchBlocked(String uid) => blocked.stream;

  @override
  Future<void> acceptRequest({required String me, required FriendRequest request}) async {
    accepted.add(request);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeLocationRepository implements LocationRepository {
  final sharing = StreamController<SharingSettings>.broadcast();
  final saved = <SharingSettings>[];
  final uploads = <LocationSample>[];
  int deletes = 0;

  @override
  Stream<SharingSettings> watchSharing(String uid) => sharing.stream;

  @override
  Future<void> saveSharing(String uid, SharingSettings settings) async {
    saved.add(settings);
    sharing.add(settings);
  }

  @override
  Future<void> deleteLocation(String uid) async => deletes++;

  @override
  Future<void> uploadLocation(String uid, LocationSample sample) async => uploads.add(sample);

  @override
  Stream<UserLocation?> watchLocation(String uid) => const Stream.empty();
}
