import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/logger.dart';
import '../../data/repositories/user_repository.dart';

/// Thông báo đẩy (FCM): lời mời kết bạn và chấp nhận kết bạn.
///
/// Thông báo được gửi bởi Cloud Functions (`functions/index.js`) khi có thay đổi
/// trong `friendRequests`. App chỉ cần đăng ký token và xử lý khi người dùng bấm vào.
class NotificationService {
  NotificationService({
    required UserRepository users,
    required GlobalKey<ScaffoldMessengerState> messengerKey,
    required void Function(String location) navigate,
  })  : _users = users,
        _messengerKey = messengerKey,
        _navigate = navigate;

  final UserRepository _users;
  final GlobalKey<ScaffoldMessengerState> _messengerKey;
  final void Function(String location) _navigate;

  String? _uid;
  String? _token;
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _handledInitialMessage = false;

  /// FCM không chạy trên Firebase Emulator.
  bool get _enabled => !AppConstants.useEmulator;

  Future<void> bindUser(String? uid) async {
    if (uid == _uid) return;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _uid = uid;
    _token = null;
    if (uid == null || !_enabled) return;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      // Cloud Functions gửi thông báo bằng registration token (Admin SDK
      // `sendEachForMulticast`). firebase_messaging 17 đánh dấu getToken là
      // deprecated để chuyển sang register()/onRegistered (FID) — chuyển khi
      // backend hỗ trợ gửi theo FID.
      // ignore: deprecated_member_use
      _token = await messaging.getToken();
      if (_token != null) await _users.saveFcmToken(uid, _token!);

      // ignore: deprecated_member_use
      _subs.add(messaging.onTokenRefresh.listen((token) async {
        _token = token;
        if (_uid != null) await _users.saveFcmToken(_uid!, token);
      }));
      _subs.add(FirebaseMessaging.onMessage.listen(_onForegroundMessage));
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(_onOpened));

      if (!_handledInitialMessage) {
        _handledInitialMessage = true;
        final initial = await messaging.getInitialMessage();
        if (initial != null) _onOpened(initial);
      }
    } catch (e) {
      AppLogger.warn('FCM', 'Không đăng ký được thông báo đẩy', e);
    }
  }

  /// Gỡ token khỏi tài khoản trước khi đăng xuất để thiết bị không nhận thông báo của tài khoản cũ.
  Future<void> unregister(String uid) async {
    final token = _token;
    if (token == null || !_enabled) return;
    await _users.removeFcmToken(uid, token);
  }

  void _onForegroundMessage(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(notification.body ?? notification.title ?? ''),
        action: SnackBarAction(label: 'Xem', onPressed: () => _onOpened(message)),
      ),
    );
  }

  void _onOpened(RemoteMessage message) {
    switch (message.data['type']) {
      case 'friend_request':
        _navigate('/friends?tab=requests');
      case 'friend_accepted':
        _navigate('/friends');
    }
  }
}
