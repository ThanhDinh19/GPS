import 'package:flutter/material.dart';

/// Chính sách quyền riêng tư & điều khoản (bản nháp — cần rà soát pháp lý trước khi phát hành).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const _sections = <(String, String)>[
    (
      '1. Dữ liệu chúng tôi thu thập',
      '• Tài khoản: email, username, tên hiển thị, ảnh đại diện (nếu bạn tải lên).\n'
          '• Quan hệ bạn bè: lời mời kết bạn, danh sách bạn bè, danh sách chặn.\n'
          '• Vị trí: CHỈ khi bạn bật "Chia sẻ vị trí" — gồm vĩ độ, kinh độ, độ chính xác ước tính và thời điểm đo.\n'
          '• Mã thiết bị nhận thông báo đẩy (FCM token) để gửi thông báo lời mời kết bạn.\n'
          '• Bản đồ nền được tải từ máy chủ OpenStreetMap: máy chủ này nhận địa chỉ IP và khu vực bản đồ '
          'bạn đang xem (không nhận tài khoản, danh sách bạn bè hay vị trí đã chia sẻ). '
          'Ảnh bản đồ được lưu tạm trên máy để giảm số lần tải.\n'
          '• Chỉ đường: khi bạn chọn một người bạn trên bản đồ, vị trí của bạn và vị trí người đó được gửi tới '
          'máy chủ chỉ đường OSRM (routing.openstreetmap.de, do FOSSGIS vận hành) để tính đường đi. '
          'Máy chủ này nhận địa chỉ IP và hai vị trí đó, có thể lưu trong nhật ký, nhưng không nhận tài khoản '
          'hay danh sách bạn bè.',
    ),
    (
      '2. Mục đích sử dụng',
      'Vị trí chỉ được dùng để hiển thị cho những người bạn mà bạn đã chấp nhận kết bạn và cho phép xem, '
          'và để tính đường đi khi một trong những người bạn đó chọn xem đường tới bạn. '
          'Notes không bán dữ liệu, không dùng vị trí cho quảng cáo và không phân tích hành vi.',
    ),
    (
      '3. Ai xem được vị trí của bạn',
      'Chỉ bạn bè đã được chấp nhận VÀ nằm trong phạm vi bạn chọn ("Tất cả bạn bè" hoặc "Chỉ người được chọn"). '
          'Quyền xem được kiểm tra trên máy chủ (Firestore Security Rules), không chỉ ẩn trên giao diện. '
          'Hủy kết bạn, chặn hoặc bỏ chọn một người sẽ thu hồi quyền xem ngay lập tức.',
    ),
    (
      '4. Lưu trữ và thời hạn',
      '• Chỉ lưu MỘT vị trí mới nhất — không lưu lịch sử di chuyển.\n'
          '• Khi bạn tắt chia sẻ, vị trí đã lưu trên máy chủ bị xóa.\n'
          '• Nếu muốn xóa tài khoản cùng toàn bộ dữ liệu (hồ sơ, vị trí, cấu hình chia sẻ, quan hệ bạn bè, '
          'lời mời và danh sách chặn), hãy liên hệ nhà phát triển (mục 8).',
    ),
    (
      '5. Cập nhật khi chạy nền',
      'Nếu bạn bật "Cập nhật khi chạy nền", ứng dụng tiếp tục gửi vị trí khi chạy nền hoặc khóa màn hình. '
          'Trên Android, một thông báo cố định luôn hiển thị trong thời gian này. Bạn có thể tắt bất cứ lúc nào. '
          'Hệ điều hành có thể tạm dừng ứng dụng; ứng dụng không cập nhật sau khi bị buộc dừng, tắt GPS, mất mạng hoặc hết pin. '
          'Vì vậy vị trí hiển thị luôn kèm thời điểm cập nhật cuối và độ chính xác — đây không phải vị trí thời gian thực tuyệt đối.',
    ),
    (
      '6. Quyền của bạn',
      'Bạn có thể xem và sửa hồ sơ, bật/tắt chia sẻ, chọn người được xem, chặn người dùng, '
          'thu hồi quyền vị trí trong Cài đặt hệ thống và yêu cầu nhà phát triển xóa tài khoản.',
    ),
    (
      '7. Điều khoản sử dụng',
      'Không dùng Notes để theo dõi người khác khi chưa có sự đồng ý. Không giả mạo, quấy rối hoặc gửi lời mời hàng loạt. '
          'Chúng tôi có thể khóa tài khoản vi phạm.',
    ),
    (
      '8. Liên hệ',
      'Mọi câu hỏi về quyền riêng tư, vui lòng liên hệ nhà phát triển qua email hỗ trợ ghi trên trang ứng dụng.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Quyền riêng tư & Điều khoản')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (title, body) in _sections) ...[
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(body, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}
