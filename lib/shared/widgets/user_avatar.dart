import 'package:flutter/material.dart';

import '../../data/models/app_user.dart';

/// Avatar: ảnh nếu có, ngược lại là chữ cái đầu trên nền màu sinh từ uid.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, this.radius = 20, this.uid});

  final AppUser? user;
  final String? uid;
  final double radius;

  static const _palette = [
    Color(0xFF1E88E5),
    Color(0xFF43A047),
    Color(0xFFE53935),
    Color(0xFF8E24AA),
    Color(0xFFFB8C00),
    Color(0xFF00897B),
    Color(0xFF3949AB),
    Color(0xFFD81B60),
  ];

  static Color colorFor(String uid) =>
      _palette[uid.codeUnits.fold<int>(0, (a, b) => a + b) % _palette.length];

  @override
  Widget build(BuildContext context) {
    final id = user?.uid ?? uid ?? '';
    final photo = user?.photoUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: colorFor(id),
      foregroundImage: photo != null && photo.isNotEmpty ? NetworkImage(photo) : null,
      child: Text(
        user?.initials ?? '?',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: radius * 0.75,
        ),
      ),
    );
  }
}
