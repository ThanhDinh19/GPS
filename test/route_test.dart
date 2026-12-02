import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps/core/utils/time_format.dart';
import 'package:gps/features/map/application/route_controller.dart';
import 'package:gps/features/map/data/route_service.dart';
import 'package:gps/features/map/presentation/route_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

/// Máy chủ chỉ đường giả: mỗi yêu cầu chờ tới khi test trả kết quả.
class _FakeRoutes implements RouteService {
  final calls = <(LatLng, LatLng, TravelMode)>[];
  final _pending = <Completer<RouteResult>>[];

  @override
  Future<RouteResult> route(LatLng from, LatLng to, TravelMode mode) {
    calls.add((from, to, mode));
    final c = Completer<RouteResult>();
    _pending.add(c);
    return c.future;
  }

  void succeed({double meters = 3900, int seconds = 360}) {
    final (from, to, _) = calls.last;
    _pending.removeAt(0).complete(RouteResult(
      points: [from, LatLng((from.latitude + to.latitude) / 2, from.longitude), to],
      distanceMeters: meters,
      duration: Duration(seconds: seconds),
    ));
  }

  void fail([String message = 'Không kết nối được máy chủ chỉ đường']) =>
      _pending.removeAt(0).completeError(RouteException(message));
}

const _me = LatLng(21.0278, 105.8342);
const _friend = LatLng(21.0285, 105.8521);

/// Dịch về phía bắc khoảng [meters] mét.
LatLng _north(LatLng p, double meters) => LatLng(p.latitude + meters / 111320, p.longitude);

String _osrmJson({String code = 'Ok'}) => jsonEncode({
      'code': code,
      'routes': [
        {
          'distance': 3948.9,
          'duration': 368.6,
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [105.834196, 21.027798],
              [105.84, 21.03],
              [105.852, 21.0284],
            ],
          },
        },
      ],
    });

void main() {
  group('định dạng', () {
    test('formatDistance', () {
      expect(formatDistance(4), '0 m');
      expect(formatDistance(846), '850 m');
      expect(formatDistance(999.6), '1,0 km');
      expect(formatDistance(3948.9), '3,9 km');
      expect(formatDistance(13223315.4), '13.223 km');
    });

    test('formatTravelTime', () {
      expect(formatTravelTime(const Duration(seconds: 20)), '1 phút');
      expect(formatTravelTime(const Duration(seconds: 368)), '6 phút');
      expect(formatTravelTime(const Duration(minutes: 65)), '1 giờ 5 phút');
      expect(formatTravelTime(const Duration(hours: 2)), '2 giờ');
      expect(formatTravelTime(const Duration(seconds: 559781)), '6 ngày 11 giờ');
    });
  });

  group('OsrmRouteService', () {
    test('đọc tuyến: đổi [kinh độ, vĩ độ] sang LatLng, quãng đường, thời gian', () {
      final r = OsrmRouteService.parse(200, utf8.encode(_osrmJson()));
      expect(r.points, hasLength(3));
      expect(r.points.first.latitude, closeTo(21.027798, 1e-9));
      expect(r.points.first.longitude, closeTo(105.834196, 1e-9));
      expect(r.distanceMeters, 3948.9);
      expect(r.duration, const Duration(seconds: 369));
    });

    test('không có đường / lỗi máy chủ / dữ liệu hỏng → RouteException', () {
      expect(
        () => OsrmRouteService.parse(400, utf8.encode('{"code":"NoRoute","message":"x"}')),
        throwsA(isA<RouteException>().having((e) => e.message, 'message', 'Không tìm được đường đi')),
      );
      expect(() => OsrmRouteService.parse(429, utf8.encode('Too many')), throwsA(isA<RouteException>()));
      expect(() => OsrmRouteService.parse(502, utf8.encode('<html>')), throwsA(isA<RouteException>()));
      expect(
        () => OsrmRouteService.parse(200, utf8.encode('{"code":"Ok","routes":[{"geometry":{}}]}')),
        throwsA(isA<RouteException>()),
      );
    });

    test('gửi đúng URL (kinh độ trước), đúng phương tiện và User-Agent', () async {
      late http.Request sent;
      final service = OsrmRouteService(
        client: MockClient((req) async {
          sent = req;
          return http.Response.bytes(utf8.encode(_osrmJson()), 200);
        }),
      );
      final r = await service.route(_me, _friend, TravelMode.foot);
      expect(r.points, hasLength(3));
      expect(
        sent.url.toString(),
        'https://routing.openstreetmap.de/routed-foot/route/v1/driving/'
        '105.834200,21.027800;105.852100,21.028500?overview=full&geometries=geojson',
      );
      expect(sent.headers['User-Agent'], OsrmRouteService.userAgent);
    });

    test('mất mạng → RouteException', () async {
      final service = OsrmRouteService(
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      expect(() => service.route(_me, _friend, TravelMode.car), throwsA(isA<RouteException>()));
    });

    test('các yêu cầu liên tiếp cách nhau ít nhất minInterval', () async {
      final times = <DateTime>[];
      final service = OsrmRouteService(
        minInterval: const Duration(milliseconds: 300),
        client: MockClient((_) async {
          times.add(DateTime.now());
          return http.Response.bytes(utf8.encode(_osrmJson()), 200);
        }),
      );
      await Future.wait([
        service.route(_me, _friend, TravelMode.car),
        service.route(_me, _friend, TravelMode.car),
      ]);
      expect(times[1].difference(times[0]), greaterThanOrEqualTo(const Duration(milliseconds: 290)));
    });
  });

  group('RouteController', () {
    late _FakeRoutes service;
    late DateTime now;
    late RouteController route;

    setUp(() {
      service = _FakeRoutes();
      now = DateTime(2026, 12, 2, 9);
      route = RouteController(service, now: () => now);
    });

    tearDown(() => route.dispose());

    test('chọn bạn → tìm đường → có tuyến; căn camera đúng một lần', () async {
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      expect(route.status, RouteStatus.loading);
      expect(service.calls.single, (_me, _friend, TravelMode.car));
      expect(route.takeFitRequest(), isFalse, reason: 'chưa có kết quả');

      service.succeed();
      await Future<void>.delayed(Duration.zero);
      expect(route.status, RouteStatus.ready);
      expect(route.route!.distanceMeters, 3900);
      expect(route.takeFitRequest(), isTrue);
      expect(route.takeFitRequest(), isFalse);
    });

    test('chưa có vị trí của mình → chờ; có vị trí thì tìm đường', () {
      route.show('ban-a');
      route.updateEndpoints(null, _friend);
      expect(route.status, RouteStatus.needMyLocation);
      expect(service.calls, isEmpty);
      route.updateEndpoints(_me, _friend);
      expect(route.status, RouteStatus.loading);
      expect(service.calls, hasLength(1));
    });

    testWidgets('chỉ tìm lại khi dịch chuyển ≥ 150 m và đã qua 30 s', (tester) async {
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      service.succeed();
      await tester.pump();

      // Dịch chuyển nhỏ → không tìm lại.
      route.updateEndpoints(_north(_me, 50), _friend);
      expect(service.calls, hasLength(1));

      // Dịch chuyển xa nhưng mới qua 10 s → hẹn giờ, chưa gửi.
      now = now.add(const Duration(seconds: 10));
      route.updateEndpoints(_north(_me, 400), _friend);
      expect(service.calls, hasLength(1));

      now = now.add(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 20));
      expect(service.calls, hasLength(2));
      expect(service.calls.last.$1, _north(_me, 400));
      // Trong lúc tìm lại vẫn giữ tuyến cũ để vẽ.
      expect(route.status, RouteStatus.ready);
      service.succeed(meters: 4300);
      await tester.pump();
      expect(route.route!.distanceMeters, 4300);
      expect(route.takeFitRequest(), isTrue, reason: 'lần căn đầu tiên chưa bị lấy');
      expect(route.takeFitRequest(), isFalse, reason: 'tìm lại không căn camera lần nữa');
    });

    test('immediate: tìm lại ngay khi có vị trí GPS mới khác xa', () async {
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      service.succeed();
      await Future<void>.delayed(Duration.zero);

      route.updateEndpoints(_north(_me, 2000), _friend, immediate: true);
      expect(service.calls, hasLength(2));
    });

    test('lỗi → failed + đường thẳng; Thử lại → có tuyến', () async {
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      service.fail();
      await Future<void>.delayed(Duration.zero);
      expect(route.status, RouteStatus.failed);
      expect(route.error, 'Không kết nối được máy chủ chỉ đường');
      expect(route.route, isNull);
      expect(route.straightDistanceMeters, greaterThan(1800));
      expect(route.takeFitRequest(), isTrue, reason: 'vẫn căn camera theo đường thẳng');

      route.retry();
      expect(route.status, RouteStatus.loading);
      service.succeed();
      await Future<void>.delayed(Duration.zero);
      expect(route.status, RouteStatus.ready);
      expect(route.error, isNull);
    });

    test('tìm lại thất bại thì giữ tuyến cũ', () async {
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      service.succeed(meters: 3900);
      await Future<void>.delayed(Duration.zero);

      now = now.add(const Duration(minutes: 1));
      route.updateEndpoints(_north(_me, 500), _friend);
      service.fail();
      await Future<void>.delayed(Duration.zero);
      expect(route.status, RouteStatus.ready);
      expect(route.route!.distanceMeters, 3900);
    });

    test('bỏ chọn trong lúc đang tìm → bỏ qua kết quả trả về muộn', () async {
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      route.clear();
      service.succeed();
      await Future<void>.delayed(Duration.zero);
      expect(route.status, RouteStatus.idle);
      expect(route.route, isNull);
      expect(route.active, isFalse);
    });

    test('đổi phương tiện → tìm lại với phương tiện mới và căn camera lại', () async {
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      service.succeed();
      await Future<void>.delayed(Duration.zero);
      expect(route.takeFitRequest(), isTrue);

      route.setMode(TravelMode.bike);
      expect(route.route, isNull);
      expect(route.status, RouteStatus.loading);
      expect(service.calls.last.$3, TravelMode.bike);
      service.succeed(seconds: 800);
      await Future<void>.delayed(Duration.zero);
      expect(route.route!.duration, const Duration(seconds: 800));
      expect(route.takeFitRequest(), isTrue);
    });
  });

  group('RouteCard', () {
    testWidgets('hiện thời gian + quãng đường; đóng; đổi phương tiện', (tester) async {
      final service = _FakeRoutes();
      final route = RouteController(service);
      addTearDown(route.dispose);
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      service.succeed(meters: 3948.9, seconds: 369);
      await tester.pump();

      var closed = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: ListenableBuilder(
              listenable: route,
              builder: (_, _) => RouteCard(
                controller: route,
                friendName: 'Nguyễn Văn Một Cái Tên Rất Dài Để Thử Tràn Chữ',
                hasLocationPermission: true,
                onClose: () => closed = true,
                onRequestLocation: () {},
                onShowWholeRoute: () {},
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('6 phút · 3,9 km'), findsOneWidget);
      expect(find.textContaining('Đường đến Nguyễn'), findsOneWidget);
      expect(find.text('Sửa bản đồ'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.directions_walk));
      await tester.pump();
      expect(service.calls.last.$3, TravelMode.foot);
      expect(find.textContaining('Đang tìm đường…'), findsOneWidget);

      await tester.tap(find.byTooltip('Đóng chỉ đường'));
      expect(closed, isTrue);
    });

    testWidgets('không tìm được đường → báo lỗi + nút Thử lại', (tester) async {
      final service = _FakeRoutes();
      final route = RouteController(service);
      addTearDown(route.dispose);
      route.show('ban-a');
      route.updateEndpoints(_me, _friend);
      service.fail('Không tìm được đường đi');
      await tester.pump();

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RouteCard(
            controller: route,
            friendName: 'An',
            hasLocationPermission: true,
            onClose: () {},
            onRequestLocation: () {},
            onShowWholeRoute: () {},
          ),
        ),
      ));
      expect(find.textContaining('Không tìm được đường đi · đường chim bay 1,9 km'), findsOneWidget);
      await tester.tap(find.text('Thử lại'));
      expect(service.calls, hasLength(2));
    });
  });
}
