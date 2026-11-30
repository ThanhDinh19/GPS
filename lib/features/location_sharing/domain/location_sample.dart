import 'dart:math' as math;

/// Một lần đo vị trí từ GPS (độc lập với plugin để dễ test).
class LocationSample {
  const LocationSample({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.timestamp,
  });

  final double latitude;
  final double longitude;

  /// Bán kính sai số (mét).
  final double accuracy;
  final DateTime timestamp;

  /// Khoảng cách (mét) theo công thức Haversine.
  double distanceTo(LocationSample other) {
    const earthRadius = 6371000.0;
    final dLat = _rad(other.latitude - latitude);
    final dLon = _rad(other.longitude - longitude);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(_rad(latitude)) * math.cos(_rad(other.latitude)) * math.pow(math.sin(dLon / 2), 2);
    return 2 * earthRadius * math.asin(math.min(1.0, math.sqrt(a)));
  }

  static double _rad(double deg) => deg * math.pi / 180;

  Map<String, Object> toJson() => {
        'lat': latitude,
        'lng': longitude,
        'acc': accuracy,
        'ts': timestamp.millisecondsSinceEpoch,
      };

  static LocationSample? fromJson(Map<String, Object?> json) {
    final lat = json['lat'], lng = json['lng'], acc = json['acc'], ts = json['ts'];
    if (lat is! num || lng is! num || acc is! num || ts is! int) return null;
    return LocationSample(
      latitude: lat.toDouble(),
      longitude: lng.toDouble(),
      accuracy: acc.toDouble(),
      timestamp: DateTime.fromMillisecondsSinceEpoch(ts),
    );
  }
}
