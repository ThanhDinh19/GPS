import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../data/repositories/account_repository.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_repository.dart';

/// Xóa tài khoản: xác thực lại → xóa dữ liệu Firestore/Storage → xóa tài khoản Auth.
class DeleteAccountFlow {
  DeleteAccountFlow._();

  static Future<void> start(BuildContext context) async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _ConfirmDeleteDialog(),
    );
    if (password == null || !context.mounted) return;

    final session = context.read<SessionController>();
    final auth = context.read<AuthRepository>();
    final account = context.read<AccountRepository>();
    final uid = session.uid;
    if (uid == null) return;

    final messenger = ScaffoldMessenger.of(context);
    // Giữ tham chiếu tới chính route của hộp thoại để đóng chính xác nó,
    // bất kể hộp thoại đã kịp build hay chưa (lỗi xảy ra tức thì).
    final progressRoute = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Expanded(child: Text('Đang xóa tài khoản…')),
            ],
          ),
        ),
      ),
    );
    Navigator.of(context, rootNavigator: true).push(progressRoute);

    String? error;
    try {
      await auth.reauthenticate(password);
      session.markDeletingAccount();
      await account.deleteUserData(uid: uid, username: session.user?.username);
      await auth.deleteCurrentUser();
    } catch (e, st) {
      AppLogger.error('DeleteAccount', 'Xóa tài khoản thất bại', e, st);
      session.cancelDeletingAccount();
      error = describeError(e);
    }

    // Khi xóa thành công, router đã tự chuyển sang /login và gỡ luôn hộp thoại này.
    // Chỉ đóng hộp thoại nếu nó CÒN hiển thị — tuyệt đối không pop() mù trên
    // navigator gốc (sẽ gỡ mất trang cuối cùng → màn hình đen).
    if (progressRoute.isActive) progressRoute.navigator?.removeRoute(progressRoute);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
  }
}

class _ConfirmDeleteDialog extends StatefulWidget {
  const _ConfirmDeleteDialog();

  @override
  State<_ConfirmDeleteDialog> createState() => _ConfirmDeleteDialogState();
}

class _ConfirmDeleteDialogState extends State<_ConfirmDeleteDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Xóa tài khoản vĩnh viễn?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Thao tác này không thể hoàn tác. Sẽ bị xóa:\n'
              '• Hồ sơ, username và ảnh đại diện\n'
              '• Vị trí và cấu hình chia sẻ\n'
              '• Danh sách bạn bè, lời mời và danh sách chặn',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _password,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Nhập mật khẩu để xác nhận'),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: scheme.error),
          onPressed: _password.text.isEmpty ? null : () => Navigator.pop(context, _password.text),
          child: const Text('Xóa vĩnh viễn'),
        ),
      ],
    );
  }
}
