import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gps/data/models/app_user.dart';
import 'package:gps/data/repositories/account_repository.dart';
import 'package:gps/features/auth/application/session_controller.dart';
import 'package:gps/features/auth/data/auth_repository.dart';
import 'package:gps/features/settings/presentation/delete_account_flow.dart';
import 'package:provider/provider.dart';

import 'support/fakes.dart';

void main() {
  late FakeAuthRepository auth;
  late SessionController session;
  late FakeAccountRepository account;
  late GoRouter router;

  Future<void> pumpApp(WidgetTester tester) async {
    auth = FakeAuthRepository();
    session = SessionController(
      auth: auth,
      users: FakeUserRepository({
        'u1': const AppUser(uid: 'u1', username: 'xoa.thu', displayName: 'Xoa Thu'),
      }),
    );
    account = FakeAccountRepository();
    router = GoRouter(
      initialLocation: '/settings',
      refreshListenable: session,
      redirect: (_, state) =>
          session.status == SessionStatus.signedOut && state.matchedLocation != '/login'
              ? '/login'
              : null,
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const Scaffold(body: Text('LOGIN'))),
        GoRoute(
          path: '/settings',
          builder: (_, _) => Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => DeleteAccountFlow.start(ctx),
                child: const Text('DELETE'),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    auth.emit('u1');
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionController>.value(value: session),
        Provider<AuthRepository>.value(value: auth),
        Provider<AccountRepository>.value(value: account),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    expect(session.status, SessionStatus.ready);
  }

  Future<void> confirmDelete(WidgetTester tester) async {
    await tester.tap(find.text('DELETE'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'matkhau123');
    await tester.pump();
    await tester.tap(find.text('Xóa vĩnh viễn'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  testWidgets(
    'xóa thành công → về màn đăng nhập, không pop mất trang cuối (màn hình đen)',
    (tester) async {
      await pumpApp(tester);
      await confirmDelete(tester);

      expect(account.deletedUids, ['u1']);
      expect(auth.deleted, isTrue);
      expect(tester.takeException(), isNull);
      expect(find.text('LOGIN'), findsOneWidget);
      expect(find.text('Đang xóa tài khoản…'), findsNothing);
    },
  );

  testWidgets('sai mật khẩu → đóng hộp thoại, báo lỗi, KHÔNG xóa dữ liệu', (tester) async {
    await pumpApp(tester);
    auth.reauthError = FirebaseAuthException(code: 'wrong-password');
    await confirmDelete(tester);

    expect(account.deletedUids, isEmpty);
    expect(auth.deleted, isFalse);
    expect(tester.takeException(), isNull);
    expect(find.text('Đang xóa tài khoản…'), findsNothing);
    expect(find.text('DELETE'), findsOneWidget);
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
  });
}
