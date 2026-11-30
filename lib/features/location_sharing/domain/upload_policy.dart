import '../../../core/constants/app_constants.dart';
import 'location_sample.dart';

enum UploadReason { first, moved, heartbeat, poorAccuracyFallback }

enum SkipReason { tooSoon, poorAccuracy, notMoved }

/// Kết quả quyết định có gửi vị trí lên server hay không.
class UploadDecision {
  const UploadDecision.upload(UploadReason this.reason) : skipReason = null;
  const UploadDecision.skip(SkipReason this.skipReason) : reason = null;

  final UploadReason? reason;
  final SkipReason? skipReason;

  bool get shouldUpload => reason != null;

  @override
  String toString() => shouldUpload ? 'upload(${reason!.name})' : 'skip(${skipReason!.name})';
}

/// Quy tắc cập nhật vị trí (mục 8 kế hoạch):
/// - Di chuyển: gửi khi đi được >= [movingDistance] và cách lần trước >= [minInterval].
/// - Đứng yên: gửi "nhịp tim" mỗi [stationaryInterval].
/// - Bỏ qua vị trí kém chính xác, trừ khi đã quá [poorAccuracyFallback] không gửi được.
class UploadPolicy {
  const UploadPolicy({
    this.minInterval = TrackingConfig.minUploadInterval,
    this.stationaryInterval = TrackingConfig.stationaryUploadInterval,
    this.movingDistance = TrackingConfig.movingDistanceMeters,
    this.maxGoodAccuracy = TrackingConfig.maxGoodAccuracyMeters,
    this.poorAccuracyFallback = TrackingConfig.poorAccuracyFallback,
  });

  final Duration minInterval;
  final Duration stationaryInterval;
  final double movingDistance;
  final double maxGoodAccuracy;
  final Duration poorAccuracyFallback;

  UploadDecision evaluate({required LocationSample candidate, LocationSample? lastUploaded}) {
    if (lastUploaded == null) return const UploadDecision.upload(UploadReason.first);

    final elapsed = candidate.timestamp.difference(lastUploaded.timestamp);
    if (elapsed < minInterval) return const UploadDecision.skip(SkipReason.tooSoon);

    final poor = candidate.accuracy > maxGoodAccuracy;
    if (poor) {
      return elapsed >= poorAccuracyFallback
          ? const UploadDecision.upload(UploadReason.poorAccuracyFallback)
          : const UploadDecision.skip(SkipReason.poorAccuracy);
    }

    if (candidate.distanceTo(lastUploaded) >= movingDistance) {
      return const UploadDecision.upload(UploadReason.moved);
    }
    if (elapsed >= stationaryInterval) {
      return const UploadDecision.upload(UploadReason.heartbeat);
    }
    return const UploadDecision.skip(SkipReason.notMoved);
  }
}
