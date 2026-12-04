import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../data/repositories/friend_repository.dart';
import '../data/repositories/group_repository.dart';
import '../data/repositories/location_repository.dart';
import '../data/repositories/notes_repository.dart';
import '../data/repositories/user_repository.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/friends/application/friend_groups_controller.dart';
import '../features/friends/application/friends_controller.dart';
import '../features/location_sharing/application/location_tracking_controller.dart';
import '../features/location_sharing/application/permission_controller.dart';
import '../features/location_sharing/application/sharing_controller.dart';
import '../features/map/application/friend_locations_controller.dart';
import '../features/map/data/route_service.dart';
import '../features/notes/application/notes_controller.dart';
import '../features/notifications/notification_service.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// Gốc ứng dụng: khởi tạo repository/controller và nối chúng với nhau theo phiên đăng nhập.
class NotesApp extends StatefulWidget {
  const NotesApp({super.key, required this.prefs});

  final SharedPreferences prefs;

  @override
  State<NotesApp> createState() => _NotesAppState();
}

class _NotesAppState extends State<NotesApp> {
  final _rootKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  late final AuthRepository _authRepo = FirebaseAuthRepository(FirebaseAuth.instance);
  late final UserRepository _userRepo =
      UserRepository(FirebaseFirestore.instance, FirebaseStorage.instance);
  late final FriendRepository _friendRepo = FriendRepository(FirebaseFirestore.instance);
  late final LocationRepository _locationRepo = LocationRepository(FirebaseFirestore.instance);
  late final GroupRepository _groupRepo = GroupRepository(FirebaseFirestore.instance);
  late final NotesRepository _notesRepo = NotesRepository(FirebaseFirestore.instance);

  late final SessionController _session = SessionController(auth: _authRepo, users: _userRepo);
  late final PermissionController _permissions = PermissionController();
  late final FriendsController _friends = FriendsController(_friendRepo, _userRepo);
  late final SharingController _sharing = SharingController(_locationRepo, widget.prefs);
  late final FriendGroupsController _groups = FriendGroupsController(_groupRepo);
  late final NotesController _notes = NotesController(_notesRepo);
  late final LocationTrackingController _tracking = LocationTrackingController(
    repository: _locationRepo,
    permissions: _permissions,
  );
  late final FriendLocationsController _friendLocations = FriendLocationsController(_locationRepo);
  final RouteService _routes = OsrmRouteService();
  late final GoRouter _router = createRouter(_session, _rootKey);
  late final NotificationService _notifications = NotificationService(
    users: _userRepo,
    messengerKey: _messengerKey,
    navigate: (location) => _router.go(location),
  );

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    _sharing.addListener(_syncTracking);
    _friends.addListener(_syncFriendLocations);
    _groups.addListener(_syncGroups);
    _session.addBeforeSignOutHook((uid) async {
      // Dừng gửi vị trí từ thiết bị này và gỡ FCM token trước khi mất quyền ghi.
      _tracking.configure(uid: null, sharingEnabled: false, backgroundEnabled: false);
      await _notifications.unregister(uid);
    });
    _permissions.refresh();
    _onSessionChanged();
  }

  void _onSessionChanged() {
    final uid = _session.readyUid;
    _friends.bindUser(uid);
    _sharing.bindUser(uid);
    _groups.bindUser(uid);
    _notes.bindUser(uid);
    _notifications.bindUser(uid);
    _syncTracking();
    _syncFriendLocations();
  }

  void _syncTracking() {
    _tracking.configure(
      uid: _session.readyUid,
      sharingEnabled: _sharing.sharingEnabled,
      backgroundEnabled: _sharing.backgroundEnabled,
    );
  }

  /// Nhóm thay đổi → tính lại danh sách người được xem vị trí.
  void _syncGroups() {
    _sharing.updateGroups(_groups.groups, loaded: _groups.loaded);
  }

  void _syncFriendLocations() {
    _friendLocations.update(myUid: _session.readyUid, friendUids: _friends.friendUids);
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _sharing.removeListener(_syncTracking);
    _friends.removeListener(_syncFriendLocations);
    _groups.removeListener(_syncGroups);
    _router.dispose();
    _notes.dispose();
    _groups.dispose();
    _tracking.dispose();
    _friendLocations.dispose();
    _friends.dispose();
    _sharing.dispose();
    _permissions.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: _authRepo),
        Provider<UserRepository>.value(value: _userRepo),
        Provider<FriendRepository>.value(value: _friendRepo),
        Provider<LocationRepository>.value(value: _locationRepo),
        Provider<RouteService>.value(value: _routes),
        ChangeNotifierProvider<SessionController>.value(value: _session),
        ChangeNotifierProvider<PermissionController>.value(value: _permissions),
        ChangeNotifierProvider<FriendsController>.value(value: _friends),
        ChangeNotifierProvider<SharingController>.value(value: _sharing),
        ChangeNotifierProvider<FriendGroupsController>.value(value: _groups),
        ChangeNotifierProvider<NotesController>.value(value: _notes),
        ChangeNotifierProvider<LocationTrackingController>.value(value: _tracking),
        ChangeNotifierProvider<FriendLocationsController>.value(value: _friendLocations),
      ],
      child: MaterialApp.router(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messengerKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        routerConfig: _router,
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    );
  }
}
