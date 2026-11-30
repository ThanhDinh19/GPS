import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps/data/models/app_user.dart';
import 'package:gps/data/models/friend_request.dart';
import 'package:gps/data/models/sharing_settings.dart';
import 'package:gps/features/friends/application/friends_controller.dart';
import 'package:gps/features/friends/presentation/friends_screen.dart';
import 'package:gps/features/location_sharing/application/location_tracking_controller.dart';
import 'package:gps/features/location_sharing/application/permission_controller.dart';
import 'package:gps/features/location_sharing/application/sharing_controller.dart';
import 'package:gps/features/map/application/friend_locations_controller.dart';
import 'package:gps/features/map/presentation/my_status_card.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

void main() {
  const me = 'me';
  const bobUser = AppUser(uid: 'bob', username: 'bob', displayName: 'Bob Trần');

  late FakeFriendRepository friendRepo;
  late FakeLocationRepository locationRepo;
  late FriendsController friends;
  late SharingController sharing;
  late FakePermissionController permissions;
  late LocationTrackingController tracking;
  late FriendLocationsController friendLocations;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    friendRepo = FakeFriendRepository();
    locationRepo = FakeLocationRepository();
    friends = FriendsController(friendRepo, FakeUserRepository({'bob': bobUser}));
    sharing = SharingController(locationRepo, prefs);
    permissions = FakePermissionController();
    tracking = LocationTrackingController(repository: locationRepo, permissions: permissions);
    friendLocations = FriendLocationsController(locationRepo);
  });

  tearDown(() {
    tracking.dispose();
    friendLocations.dispose();
  });

  Widget wrap(Widget child) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: friends),
          ChangeNotifierProvider.value(value: sharing),
          ChangeNotifierProvider<PermissionController>.value(value: permissions),
          ChangeNotifierProvider.value(value: tracking),
          ChangeNotifierProvider.value(value: friendLocations),
        ],
        child: MaterialApp(home: Scaffold(body: child)),
      );

  group('FriendsScreen', () {
    testWidgets('hiện lời mời đến và chấp nhận được', (tester) async {
      friends.bindUser(me);
      sharing.bindUser(me);
      await tester.pumpWidget(wrap(const FriendsScreen(initialTab: 'requests')));

      final request = FriendRequest(
        id: 'bob_me',
        fromUid: 'bob',
        toUid: me,
        status: FriendRequestStatus.pending,
        updatedAt: DateTime.now(),
      );
      friendRepo.incoming.add([request]);
      friendRepo.friendships.add([]);
      await tester.pumpAndSettle();

      expect(find.text('Bob Trần'), findsOneWidget);
      expect(find.text('1'), findsOneWidget); // badge số lời mời

      await tester.tap(find.byTooltip('Chấp nhận'));
      await tester.pumpAndSettle();
      expect(friendRepo.accepted.single.id, 'bob_me');
    });

    testWidgets('chưa có bạn bè thì hiện trạng thái rỗng', (tester) async {
      friends.bindUser(me);
      sharing.bindUser(me);
      await tester.pumpWidget(wrap(const FriendsScreen()));
      friendRepo.friendships.add([]);
      await tester.pumpAndSettle();

      expect(find.text('Chưa có bạn bè'), findsOneWidget);
    });
  });

  group('MyStatusCard', () {
    testWidgets('đang tắt chia sẻ thì hiện nút "Bật chia sẻ"', (tester) async {
      sharing.bindUser(me);
      await tester.pumpWidget(wrap(const MyStatusCard()));
      locationRepo.sharing.add(SharingSettings.initial);
      await tester.pumpAndSettle();

      expect(find.text('Bạn đang không chia sẻ vị trí'), findsOneWidget);
      expect(find.text('Bật chia sẻ'), findsOneWidget);
    });

    testWidgets('bật chia sẻ nhưng không có quyền vị trí → cảnh báo, KHÔNG gửi vị trí', (tester) async {
      permissions.fakeAccess = LocationAccess.denied;
      sharing.bindUser(me);
      await tester.pumpWidget(wrap(const MyStatusCard()));
      locationRepo.sharing.add(const SharingSettings(
        sharingEnabled: true,
        mode: SharingMode.all,
        allowedViewerUids: [],
      ));
      await tester.pump();
      tracking.configure(uid: me, sharingEnabled: sharing.sharingEnabled, backgroundEnabled: false);
      await tester.pumpAndSettle();

      expect(tracking.state, TrackingState.permissionNeeded);
      expect(find.text('Thiếu quyền vị trí'), findsOneWidget);
      expect(find.text('Cấp quyền'), findsOneWidget);
      expect(locationRepo.uploads, isEmpty);
    });

    testWidgets('GPS tắt → hiện cảnh báo "GPS đang tắt"', (tester) async {
      permissions
        ..fakeAccess = LocationAccess.whileInUse
        ..fakeService = false;
      sharing.bindUser(me);
      await tester.pumpWidget(wrap(const MyStatusCard()));
      locationRepo.sharing.add(const SharingSettings(
        sharingEnabled: true,
        mode: SharingMode.all,
        allowedViewerUids: [],
      ));
      await tester.pump();
      tracking.configure(uid: me, sharingEnabled: sharing.sharingEnabled, backgroundEnabled: false);
      await tester.pumpAndSettle();

      expect(tracking.state, TrackingState.serviceDisabled);
      expect(find.text('GPS đang tắt'), findsOneWidget);
    });

    testWidgets('tắt chia sẻ thì lưu cấu hình và xóa vị trí trên server', (tester) async {
      sharing.bindUser(me);
      locationRepo.sharing.add(const SharingSettings(
        sharingEnabled: true,
        mode: SharingMode.all,
        allowedViewerUids: [],
      ));
      await tester.pump();
      final synced = await sharing.setSharingEnabled(false);

      expect(synced, isTrue);
      expect(locationRepo.saved.last.sharingEnabled, isFalse);
      expect(locationRepo.deletes, 1);
    });
  });
}
