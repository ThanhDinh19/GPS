import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps/data/models/user_location.dart';
import 'package:gps/features/map/presentation/friend_marker.dart';

void main() {
  Widget host(Widget child, {Size size = const Size(400, 400)}) => MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox.fromSize(size: size, child: Center(child: child))),
        ),
      );

  testWidgets('FriendMarker hiện chữ cái đầu, đúng kích thước, màu viền theo độ mới', (tester) async {
    await tester.pumpWidget(host(const FriendMarker(
      initials: 'AN',
      color: Colors.indigo,
      freshness: LocationFreshness.live,
    )));
    expect(find.text('AN'), findsOneWidget);
    expect(tester.getSize(find.byType(FriendMarker)), const Size.square(FriendMarker.size));
    expect(FriendMarker.ringColor(LocationFreshness.live), isNot(FriendMarker.ringColor(LocationFreshness.stale)));
  });

  testWidgets('Bong bóng thông tin vừa khung marker, không tràn với tên dài', (tester) async {
    await tester.pumpWidget(host(
      const SizedBox(
        width: MarkerInfoBubble.width,
        height: MarkerInfoBubble.height,
        child: MarkerInfoBubble(
          title: 'Nguyễn Văn Một Cái Tên Rất Rất Dài Để Thử Tràn Chữ',
          subtitle: 'Vị trí cũ — 3 giờ trước · ±1,5 km',
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Nguyễn Văn'), findsOneWidget);
    expect(find.text('Vị trí cũ — 3 giờ trước · ±1,5 km'), findsOneWidget);
  });
}
