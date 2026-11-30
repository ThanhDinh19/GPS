import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps/features/map/presentation/tile_retry.dart';
import 'package:latlong2/latlong.dart';

/// Nguồn ô bản đồ luôn lỗi (giả lập mất mạng); đếm số lần THỰC SỰ tải từng ô.
class _OfflineTileProvider extends TileProvider {
  final attempts = <String, int>{};

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _OfflineImage('${coordinates.z}/${coordinates.x}/${coordinates.y}', attempts);
}

class _OfflineImage extends ImageProvider<_OfflineImage> {
  _OfflineImage(this.id, this.attempts);

  final String id;
  final Map<String, int> attempts;

  @override
  Future<_OfflineImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_OfflineImage>(this);

  @override
  ImageStreamCompleter loadImage(_OfflineImage key, ImageDecoderCallback decode) {
    attempts[id] = (attempts[id] ?? 0) + 1;
    return OneFrameImageStreamCompleter(Future<ImageInfo>.error(Exception('offline')));
  }

  // Cùng ô → cùng khóa bộ nhớ đệm ảnh (giống NetworkTileProvider khóa theo URL).
  @override
  bool operator ==(Object other) => other is _OfflineImage && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

void main() {
  Future<_OfflineTileProvider> pumpMap(
    WidgetTester tester,
    TileRetry retry, {
    EvictErrorTileStrategy evict = EvictErrorTileStrategy.dispose,
  }) async {
    final provider = _OfflineTileProvider();
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 256,
          height: 256,
          child: FlutterMap(
            options: const MapOptions(initialCenter: LatLng(0, 0), initialZoom: 2),
            children: [
              TileLayer(
                urlTemplate: 'offline/{z}/{x}/{y}',
                tileProvider: provider,
                errorTileCallback: (_, _, _) => retry.onTileError(),
                reset: retry.resets,
                evictErrorTileStrategy: evict,
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();
    return provider;
  }

  testWidgets('ô bản đồ lỗi được tự tải lại, thời gian chờ giãn dần (5 s, 10 s…)', (tester) async {
    final retry = TileRetry();
    final provider = await pumpMap(tester, retry);
    Set<int> counts() => provider.attempts.values.toSet();

    expect(provider.attempts, isNotEmpty);
    expect(counts(), {1});
    expect(retry.pending, isTrue);

    await tester.pump(const Duration(seconds: 4));
    expect(counts(), {1}, reason: 'chưa tới 5 s');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(counts(), {2}, reason: 'sau 5 s: tải lại mọi ô đang hiển thị');

    await tester.pump(const Duration(seconds: 9));
    expect(counts(), {2}, reason: 'lần sau phải chờ 10 s');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(counts(), {3});

    // Quay lại app → thử lại ngay, không chờ hết 20 s.
    retry.retryNow();
    await tester.pump();
    expect(counts(), {4});

    expect(tester.takeException(), isNull);
    retry.dispose(); // hủy lần hẹn còn lại (nguồn giả vẫn "mất mạng")
  });

  testWidgets('thời gian chờ không vượt quá maxDelay', (tester) async {
    final retry = TileRetry(minDelay: const Duration(seconds: 5), maxDelay: const Duration(seconds: 12));
    final provider = await pumpMap(tester, retry);
    Set<int> counts() => provider.attempts.values.toSet();

    await tester.pump(const Duration(seconds: 5)); // 5 s
    await tester.pump();
    await tester.pump(const Duration(seconds: 10)); // 10 s
    await tester.pump();
    expect(counts(), {3});
    await tester.pump(const Duration(seconds: 12)); // 20 s bị chặn còn 12 s
    await tester.pump();
    expect(counts(), {4});
    retry.dispose();
  });
}
