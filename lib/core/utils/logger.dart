import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Logging đơn giản. Không log tọa độ chi tiết ở bản release để giảm rò rỉ dữ liệu nhạy cảm.
class AppLogger {
  AppLogger._();

  static void info(String tag, String message) {
    if (kReleaseMode) return;
    developer.log(message, name: tag);
  }

  static void warn(String tag, String message, [Object? error]) {
    developer.log(message, name: tag, level: 900, error: error);
  }

  static void error(String tag, String message, Object error, [StackTrace? st]) {
    developer.log(message, name: tag, level: 1000, error: error, stackTrace: st);
  }
}
