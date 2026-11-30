import 'package:flutter_test/flutter_test.dart';
import 'package:gps/core/utils/time_format.dart';
import 'package:gps/core/utils/validators.dart';

void main() {
  group('Validators', () {
    test('email', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('abc'), isNotNull);
      expect(Validators.email(' a@b.vn '), isNull);
    });

    test('password & confirm', () {
      expect(Validators.password('12345'), isNotNull);
      expect(Validators.password('123456'), isNull);
      final confirm = Validators.confirmPassword(() => 'secret1');
      expect(confirm('secret2'), isNotNull);
      expect(confirm('secret1'), isNull);
    });

    test('username: chuẩn hóa chữ thường, chỉ ký tự cho phép', () {
      expect(Validators.username('ab'), isNotNull);
      expect(Validators.username('Nguyen.An'), isNull); // được chuẩn hóa thành nguyen.an
      expect(Validators.normalizeUsername('  Nguyen.An '), 'nguyen.an');
      expect(Validators.username('nguyễn'), isNotNull);
      expect(Validators.username('has space'), isNotNull);
      expect(Validators.username('a' * 21), isNotNull);
    });

    test('displayName', () {
      expect(Validators.displayName('   '), isNotNull);
      expect(Validators.displayName('An'), isNull);
      expect(Validators.displayName('x' * 51), isNotNull);
    });
  });

  group('time_format', () {
    final now = DateTime(2026, 3, 10, 14, 30);

    test('formatTimeAgo', () {
      expect(formatTimeAgo(now.subtract(const Duration(seconds: 20)), now: now), 'vừa xong');
      expect(formatTimeAgo(now.subtract(const Duration(minutes: 5)), now: now), '5 phút trước');
      expect(formatTimeAgo(now.subtract(const Duration(hours: 3)), now: now), '3 giờ trước');
      expect(formatTimeAgo(now.subtract(const Duration(days: 2)), now: now), '2 ngày trước');
      expect(formatTimeAgo(DateTime(2026, 1, 2), now: now), '02/01/2026');
      // Đồng hồ lệch → thời điểm tương lai coi như vừa xong.
      expect(formatTimeAgo(now.add(const Duration(seconds: 30)), now: now), 'vừa xong');
    });

    test('formatClock', () {
      expect(formatClock(DateTime(2026, 3, 10, 9, 5), now: now), '09:05');
      expect(formatClock(DateTime(2026, 3, 9, 9, 5), now: now), '09:05 09/03');
    });

    test('formatClock đổi timestamp UTC (từ GPS) sang giờ địa phương', () {
      final local = DateTime(2026, 3, 10, 11, 0);
      expect(formatClock(local.toUtc(), now: now), '11:00');
    });

    test('formatAccuracy', () {
      expect(formatAccuracy(12.4), '±12 m');
      expect(formatAccuracy(1500), '±1,5 km');
    });
  });
}
