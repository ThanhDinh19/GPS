import 'package:flutter/material.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/logger.dart';

extension ContextUi on BuildContext {
  void showSnack(String message, {bool error = false}) {
    final messenger = ScaffoldMessenger.maybeOf(this);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: error ? Theme.of(this).colorScheme.error : null,
      ));
  }

  /// Chạy một tác vụ, hiển thị lỗi thân thiện nếu thất bại. Trả về `true` nếu thành công.
  Future<bool> runGuarded(Future<void> Function() action, {String? success}) async {
    try {
      await action();
      if (success != null && mounted) showSnack(success);
      return true;
    } catch (e, st) {
      AppLogger.error('UI', 'Thao tác thất bại', e, st);
      if (mounted) showSnack(describeError(e), error: true);
      return false;
    }
  }

  Future<bool> confirm({
    required String title,
    required String message,
    String confirmText = 'Đồng ý',
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: this,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error)
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmText),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}
