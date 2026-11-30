import 'package:flutter_test/flutter_test.dart';
import 'package:gps/features/location_sharing/domain/location_sample.dart';
import 'package:gps/features/location_sharing/domain/upload_policy.dart';

void main() {
  const policy = UploadPolicy(
    minInterval: Duration(seconds: 15),
    stationaryInterval: Duration(minutes: 2),
    movingDistance: 25,
    maxGoodAccuracy: 100,
    poorAccuracyFallback: Duration(minutes: 5),
  );
  final t0 = DateTime.utc(2026, 1, 1, 8);

  LocationSample sample({
    double lat = 10.7769,
    double lng = 106.7009,
    double accuracy = 10,
    Duration after = Duration.zero,
  }) {
    return LocationSample(latitude: lat, longitude: lng, accuracy: accuracy, timestamp: t0.add(after));
  }

  // ~0.0003 độ vĩ ≈ 33 m
  const moveLat = 10.7769 + 0.0003;

  test('lần đầu luôn gửi', () {
    final d = policy.evaluate(candidate: sample());
    expect(d.shouldUpload, isTrue);
    expect(d.reason, UploadReason.first);
  });

  test('không gửi dày hơn minInterval dù đã di chuyển', () {
    final d = policy.evaluate(
      candidate: sample(lat: moveLat, after: const Duration(seconds: 5)),
      lastUploaded: sample(),
    );
    expect(d.shouldUpload, isFalse);
    expect(d.skipReason, SkipReason.tooSoon);
  });

  test('di chuyển đủ xa sau minInterval thì gửi', () {
    final d = policy.evaluate(
      candidate: sample(lat: moveLat, after: const Duration(seconds: 20)),
      lastUploaded: sample(),
    );
    expect(d.reason, UploadReason.moved);
  });

  test('đứng yên: không gửi trước stationaryInterval, gửi nhịp tim sau đó', () {
    final notYet = policy.evaluate(
      candidate: sample(after: const Duration(seconds: 60)),
      lastUploaded: sample(),
    );
    expect(notYet.skipReason, SkipReason.notMoved);

    final heartbeat = policy.evaluate(
      candidate: sample(after: const Duration(minutes: 2)),
      lastUploaded: sample(),
    );
    expect(heartbeat.reason, UploadReason.heartbeat);
  });

  test('bỏ qua vị trí kém chính xác, nhưng gửi nếu quá lâu không có vị trí tốt', () {
    final skipped = policy.evaluate(
      candidate: sample(lat: moveLat, accuracy: 500, after: const Duration(minutes: 1)),
      lastUploaded: sample(),
    );
    expect(skipped.skipReason, SkipReason.poorAccuracy);

    final fallback = policy.evaluate(
      candidate: sample(accuracy: 500, after: const Duration(minutes: 6)),
      lastUploaded: sample(),
    );
    expect(fallback.reason, UploadReason.poorAccuracyFallback);
  });

  test('distanceTo xấp xỉ đúng (Haversine)', () {
    // Hà Nội → TP.HCM ≈ 1.140 km theo đường chim bay
    final hanoi = LocationSample(latitude: 21.0285, longitude: 105.8542, accuracy: 0, timestamp: t0);
    final hcm = LocationSample(latitude: 10.7769, longitude: 106.7009, accuracy: 0, timestamp: t0);
    expect(hanoi.distanceTo(hcm) / 1000, closeTo(1140, 15));
    expect(sample().distanceTo(sample(lat: moveLat)), closeTo(33, 2));
  });

  test('toJson/fromJson khứ hồi', () {
    final s = sample(accuracy: 12.5);
    final back = LocationSample.fromJson(s.toJson());
    expect(back, isNotNull);
    expect(back!.latitude, s.latitude);
    expect(back.accuracy, 12.5);
    expect(back.timestamp.millisecondsSinceEpoch, s.timestamp.millisecondsSinceEpoch);
    expect(LocationSample.fromJson({'lat': 'x'}), isNull);
  });
}
