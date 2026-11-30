/// Validation cho form. Trả về `null` nếu hợp lệ, ngược lại là thông điệp lỗi.
class Validators {
  Validators._();

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Username: 3–20 ký tự, chữ thường a–z, số, dấu chấm, gạch dưới.
  /// Phải khớp với Security Rules (`firestore.rules`).
  static final usernameRegex = RegExp(r'^[a-z0-9._]{3,20}$');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Vui lòng nhập email';
    if (!_emailRegex.hasMatch(v)) return 'Email không hợp lệ';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Vui lòng nhập mật khẩu';
    if (v.length < 6) return 'Mật khẩu tối thiểu 6 ký tự';
    return null;
  }

  static String? Function(String?) confirmPassword(String Function() original) {
    return (value) {
      if ((value ?? '').isEmpty) return 'Vui lòng nhập lại mật khẩu';
      if (value != original()) return 'Mật khẩu nhập lại không khớp';
      return null;
    };
  }

  static String normalizeUsername(String value) => value.trim().toLowerCase();

  static String? username(String? value) {
    final v = normalizeUsername(value ?? '');
    if (v.isEmpty) return 'Vui lòng nhập username';
    if (v.length < 3) return 'Username tối thiểu 3 ký tự';
    if (v.length > 20) return 'Username tối đa 20 ký tự';
    if (!usernameRegex.hasMatch(v)) {
      return 'Chỉ dùng chữ thường không dấu, số, dấu chấm và gạch dưới';
    }
    return null;
  }

  static String? displayName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Vui lòng nhập tên hiển thị';
    if (v.length > 50) return 'Tên hiển thị tối đa 50 ký tự';
    return null;
  }
}
