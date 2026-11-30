import 'package:intl/intl.dart';

/// Định dạng thời gian tương đối: "vừa xong", "5 phút trước", ...
String formatTimeAgo(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  var diff = current.difference(time);
  // Đồng hồ thiết bị có thể lệch nhẹ → coi thời điểm "tương lai" là vừa xong.
  if (diff.isNegative) diff = Duration.zero;

  if (diff.inSeconds < 60) return 'vừa xong';
  if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
  if (diff.inHours < 24) return '${diff.inHours} giờ trước';
  if (diff.inDays < 7) return '${diff.inDays} ngày trước';
  return DateFormat('dd/MM/yyyy').format(time);
}

/// "14:05" nếu cùng ngày, ngược lại "14:05 03/11" — luôn theo giờ địa phương
/// (vị trí từ GPS có thể mang timestamp UTC).
String formatClock(DateTime time, {DateTime? now}) {
  final local = time.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final sameDay = current.year == local.year &&
      current.month == local.month &&
      current.day == local.day;
  return DateFormat(sameDay ? 'HH:mm' : 'HH:mm dd/MM').format(local);
}

/// "±12 m" hoặc "±1,2 km".
String formatAccuracy(double meters) {
  if (meters >= 1000) {
    return '±${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }
  return '±${meters.round()} m';
}
