import 'package:firebase_auth/firebase_auth.dart';

/// Lỗi nghiệp vụ có thông điệp thân thiện (tiếng Việt) để hiển thị cho người dùng.
class AppException implements Exception {
  const AppException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => 'AppException($code): $message';
}

/// Chuyển mọi lỗi (Firebase, mạng, ...) thành thông điệp tiếng Việt.
String describeError(Object error) {
  if (error is AppException) return error.message;
  if (error is FirebaseAuthException) return _authMessage(error.code);
  if (error is FirebaseException) return _firebaseMessage(error.code);
  return 'Đã có lỗi xảy ra. Vui lòng thử lại.';
}

String _authMessage(String code) {
  switch (code) {
    case 'invalid-email':
      return 'Email không hợp lệ.';
    case 'user-disabled':
      return 'Tài khoản đã bị vô hiệu hóa.';
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
    case 'INVALID_LOGIN_CREDENTIALS':
      return 'Email hoặc mật khẩu không đúng.';
    case 'email-already-in-use':
      return 'Email này đã được dùng cho tài khoản khác.';
    case 'weak-password':
      return 'Mật khẩu quá yếu (tối thiểu 6 ký tự).';
    case 'too-many-requests':
      return 'Bạn thao tác quá nhiều lần. Vui lòng thử lại sau.';
    case 'network-request-failed':
      return 'Không có kết nối mạng. Kiểm tra mạng và thử lại.';
    case 'requires-recent-login':
      return 'Vì lý do bảo mật, vui lòng đăng nhập lại rồi thử lại.';
    case 'operation-not-allowed':
      return 'Phương thức đăng nhập Email/Mật khẩu chưa được bật trong Firebase.';
    default:
      return 'Lỗi xác thực ($code).';
  }
}

String _firebaseMessage(String code) {
  switch (code) {
    case 'permission-denied':
      return 'Bạn không có quyền thực hiện thao tác này.';
    case 'unavailable':
    case 'deadline-exceeded':
      return 'Máy chủ không phản hồi. Kiểm tra mạng và thử lại.';
    case 'not-found':
      return 'Không tìm thấy dữ liệu.';
    case 'already-exists':
      return 'Dữ liệu đã tồn tại.';
    case 'unauthenticated':
      return 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
    // Cloud Storage (ảnh đại diện)
    case 'unauthorized':
      return 'Bạn không có quyền tải tệp này lên.';
    case 'object-not-found':
      return 'Không tìm thấy tệp.';
    case 'no-default-bucket':
    case 'bucket-not-found':
    case 'project-not-found':
      return 'Máy chủ chưa bật lưu trữ ảnh (Cloud Storage). Tạm thời chưa đổi được ảnh đại diện.';
    case 'quota-exceeded':
      return 'Đã vượt hạn mức lưu trữ. Vui lòng thử lại sau.';
    default:
      return 'Lỗi máy chủ ($code).';
  }
}

/// `true` nếu lỗi là do Security Rules từ chối truy cập.
bool isPermissionDenied(Object error) =>
    error is FirebaseException && error.code == 'permission-denied';
