import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps/features/auth/data/auth_repository.dart';
import 'package:gps/features/auth/presentation/login_screen.dart';
import 'package:provider/provider.dart';

import 'support/fakes.dart';

void main() {
  late FakeAuthRepository auth;

  Future<void> pumpLogin(WidgetTester tester) async {
    await tester.pumpWidget(
      Provider<AuthRepository>.value(
        value: auth,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
  }

  setUp(() => auth = FakeAuthRepository());

  testWidgets('bỏ trống thì hiện lỗi validation và không gọi đăng nhập', (tester) async {
    await pumpLogin(tester);
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pump();

    expect(find.text('Vui lòng nhập email'), findsOneWidget);
    expect(find.text('Vui lòng nhập mật khẩu'), findsOneWidget);
    expect(auth.signInCalls, isEmpty);
  });

  testWidgets('nhập hợp lệ thì gọi đăng nhập với email đã trim', (tester) async {
    await pumpLogin(tester);
    await tester.enterText(find.byKey(const Key('login_email')), '  an@test.vn ');
    await tester.enterText(find.byKey(const Key('login_password')), 'matkhau1');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();

    expect(auth.signInCalls, [('  an@test.vn ', 'matkhau1')]);
    expect(find.byKey(const Key('login_error')), findsNothing);
  });

  testWidgets('sai mật khẩu thì hiện thông báo tiếng Việt', (tester) async {
    auth.signInError = FirebaseAuthException(code: 'invalid-credential');
    await pumpLogin(tester);
    await tester.enterText(find.byKey(const Key('login_email')), 'an@test.vn');
    await tester.enterText(find.byKey(const Key('login_password')), 'sai-mat-khau');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();

    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
  });
}
