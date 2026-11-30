import 'package:flutter/material.dart';

import '../../../data/models/user_location.dart';

/// Marker tròn có chữ cái đầu; viền màu thể hiện độ mới của vị trí.
class FriendMarker extends StatelessWidget {
  const FriendMarker({
    super.key,
    required this.initials,
    required this.color,
    required this.freshness,
  });

  final String initials;
  final Color color;
  final LocationFreshness freshness;

  static const size = 44.0;

  static Color ringColor(LocationFreshness freshness) => switch (freshness) {
        LocationFreshness.live => const Color(0xFF2E7D32),
        LocationFreshness.recent => const Color(0xFFF9A825),
        LocationFreshness.stale => const Color(0xFF9E9E9E),
      };

  @override
  Widget build(BuildContext context) {
    final fill = freshness == LocationFreshness.stale ? Colors.grey.shade500 : color;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: ringColor(freshness), shape: BoxShape.circle),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
          child: Text(
            initials,
            maxLines: 1,
            textScaler: TextScaler.noScaling,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

/// Chấm xanh "vị trí của tôi".
class MyLocationDot extends StatelessWidget {
  const MyLocationDot({super.key});

  static const size = 22.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF1E88E5),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(color: Color(0x551E88E5), blurRadius: 10, spreadRadius: 6),
        ],
      ),
    );
  }
}

/// Bong bóng thông tin hiện phía trên marker đang chọn.
class MarkerInfoBubble extends StatelessWidget {
  const MarkerInfoBubble({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  /// Kích thước vùng marker chứa bong bóng (đặt phía trên điểm, xem `Alignment.topCenter`).
  static const width = 260.0;
  static const height = 120.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Material(
          elevation: 3,
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  subtitle,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        // Chừa chỗ cho marker tròn bên dưới.
        const SizedBox(height: FriendMarker.size / 2 + 6),
      ],
    );
  }
}
