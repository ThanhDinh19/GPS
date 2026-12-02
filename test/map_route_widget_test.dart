import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps/data/models/app_user.dart';
import 'package:gps/data/models/friendship.dart';
import 'package:gps/data/models/user_location.dart';
import 'package:gps/features/friends/application/friends_controller.dart';
import 'package:gps/features/location_sharing/application/location_tracking_controller.dart';
import 'package:gps/features/location_sharing/application/permission_controller.dart';
import 'package:gps/features/location_sharing/application/sharing_controller.dart';
import 'package:gps/features/map/application/friend_locations_controller.dart';
import 'package:gps/features/map/data/route_service.dart';
import 'package:gps/features/map/presentation/map_screen.dart';
import 'package:gps/features/map/presentation/route_card.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _me = LatLng(21.0278, 105.8342);
const _bob = LatLng(21.0285, 105.8521);

/// Bob luôn có vị trí.
class _BobLocationRepository extends FakeLocationRepository {
  @override
  Stream<UserLocation?> watchLocation(String uid) => Stream.value(UserLocation(
        uid: uid,
        latitude: _bob.latitude,
        longitude: _bob.longitude,
        accuracy: 12,
        capturedAt: DateTime.now(),
      ));
}

class _InstantRoutes implements RouteService {
  final calls = <TravelMode>[];

  @override
  Future<RouteResult> route(LatLng from, LatLng to, TravelMode mode) async {
    calls.add(mode);
    return RouteResult(
      points: [from, const LatLng(21.031, 105.84), to],
      distanceMeters: 3948.9,
      duration: const Duration(seconds: 369),
    );
  }
}

void main() {
  const bobUser = AppUser(uid: 'bob', username: 'bob', displayName: 'Bob Trần');

  /// GPS giả: vị trí của mình luôn là [_me].
  void mockGps() {
    Future<Object?> handler(MethodCall call) async {
      if (call.method == 'getLastKnownPosition' || call.method == 'getCurrentPosition') {
        return {
          'latitude': _me.latitude,
          'longitude': _me.longitude,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'accuracy': 8.0,
          'altitude': 0.0,
          'altitude_accuracy': 0.0,
          'heading': 0.0,
          'heading_accuracy': 0.0,
          'speed': 0.0,
          'speed_accuracy': 0.0,
        };
      }
      return null;
    }

    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in ['flutter.baseflow.com/geolocator', 'flutter.baseflow.com/geolocator_android']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), handler);
    }
  }

  testWidgets('chạm vào bạn bè → vẽ đường đi + thẻ chỉ đường; đóng thì mất', (tester) async {
    mockGps();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final friendRepo = FakeFriendRepository();
    final locationRepo = _BobLocationRepository();
    final friends = FriendsController(friendRepo, FakeUserRepository({'bob': bobUser}));
    final sharing = SharingController(locationRepo, prefs);
    final permissions = FakePermissionController(fakeAccess: LocationAccess.whileInUse);
    final tracking = LocationTrackingController(repository: locationRepo, permissions: permissions);
    final friendLocations = FriendLocationsController(locationRepo);
    final routes = _InstantRoutes();

    friends.bindUser('me');
    sharing.bindUser('me');

    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<RouteService>.value(value: routes),
        ChangeNotifierProvider.value(value: friends),
        ChangeNotifierProvider.value(value: sharing),
        ChangeNotifierProvider<PermissionController>.value(value: permissions),
        ChangeNotifierProvider.value(value: tracking),
        ChangeNotifierProvider.value(value: friendLocations),
      ],
      child: const MaterialApp(home: MapScreen()),
    ));
    friendRepo.friendships.add([
      const Friendship(id: 'bob_me', members: ['bob', 'me']),
    ]);
    await tester.pump();
    friendLocations.update(myUid: 'me', friendUids: friends.friendUids);
    await tester.pump();
    await tester.pump();

    expect(find.byType(RouteCard), findsNothing);
    expect(find.byType(PolylineLayer), findsNothing);

    // Chạm vào Bob trong danh sách bạn bè.
    await tester.tap(find.text('Bob Trần'));
    await tester.pump();
    await tester.pump();

    expect(routes.calls, [TravelMode.car]);
    expect(find.byType(RouteCard), findsOneWidget);
    expect(find.text('Đường đến Bob Trần'), findsOneWidget);
    expect(find.text('6 phút · 3,9 km'), findsOneWidget);
    final layer = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
    final line = layer.polylines.first;
    expect(line.points.first, _me);
    expect(line.points.last, _bob);
    expect(line.color, RouteColors.line);

    // Đổi sang đi bộ.
    await tester.tap(find.byIcon(Icons.directions_walk));
    await tester.pump();
    await tester.pump();
    expect(routes.calls.last, TravelMode.foot);

    // Đóng chỉ đường.
    await tester.tap(find.byTooltip('Đóng chỉ đường'));
    await tester.pump();
    expect(find.byType(RouteCard), findsNothing);
    expect(find.byType(PolylineLayer), findsNothing);

    // Gỡ màn hình để hủy các bộ hẹn giờ (tải lại ô bản đồ, đồng hồ "x phút trước").
    await tester.pumpWidget(const SizedBox());
    tracking.dispose();
    friendLocations.dispose();
  });
}
