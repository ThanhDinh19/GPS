import 'package:firebase_auth/firebase_auth.dart';

/// Trừu tượng hóa xác thực để có thể thay bằng bản giả khi viết test.
abstract class AuthRepository {
  /// Phát ra uid khi đăng nhập, `null` khi đăng xuất.
  Stream<String?> authStateChanges();

  String? get currentUid;
  String? get currentEmail;

  Future<void> signIn({required String email, required String password});
  Future<void> register({required String email, required String password});
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();

  /// Xác thực lại trước thao tác nhạy cảm (xóa tài khoản).
  Future<void> reauthenticate(String password);
  Future<void> deleteCurrentUser();
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth);

  final FirebaseAuth _auth;

  @override
  Stream<String?> authStateChanges() => _auth.authStateChanges().map((u) => u?.uid);

  @override
  String? get currentUid => _auth.currentUser?.uid;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  Future<void> signIn({required String email, required String password}) async {
    await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
  }

  @override
  Future<void> register({required String email, required String password}) async {
    await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
  }

  @override
  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> reauthenticate(String password) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw FirebaseAuthException(code: 'requires-recent-login');
    }
    final credential = EmailAuthProvider.credential(email: email, password: password);
    await user.reauthenticateWithCredential(credential);
  }

  @override
  Future<void> deleteCurrentUser() async {
    await _auth.currentUser?.delete();
  }
}
