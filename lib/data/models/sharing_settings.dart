import '../firebase/firestore_ids.dart';
import 'friend_group.dart';

enum SharingMode {
  /// Tất cả bạn bè đã chấp nhận.
  all,

  /// Chỉ những người được chọn — từng người và/hoặc theo nhóm.
  selected;

  static SharingMode parse(Object? value) =>
      value == SharingMode.selected.name ? SharingMode.selected : SharingMode.all;
}

/// Cấu hình chia sẻ — `locationSharing/{uid}` (chỉ chủ sở hữu đọc/ghi).
///
/// - [selectedUids]: người được chọn lẻ.
/// - [selectedGroupIds]: nhóm được chọn (thành viên nhóm được xem).
/// - [allowedViewerUids]: danh sách HIỆU LỰC = [selectedUids] ∪ thành viên các nhóm đã chọn.
///   Security Rules chỉ kiểm tra trường này, nên nó luôn được tính lại khi nhóm/lựa chọn thay đổi.
class SharingSettings {
  const SharingSettings({
    required this.sharingEnabled,
    required this.mode,
    required this.allowedViewerUids,
    this.selectedUids = const [],
    this.selectedGroupIds = const [],
    this.updatedAt,
  });

  /// Placeholder rỗng (tắt) — dùng trước khi tải xong cấu hình.
  static const initial = SharingSettings(
    sharingEnabled: false,
    mode: SharingMode.all,
    allowedViewerUids: [],
  );

  /// Mặc định cho tài khoản CHƯA từng cấu hình: BẬT sẵn chia sẻ cho mọi bạn bè,
  /// để người dùng không phải tự vào bật. Controller tạo bản này khi chưa có document.
  static const defaultOn = SharingSettings(
    sharingEnabled: true,
    mode: SharingMode.all,
    allowedViewerUids: [],
  );

  final bool sharingEnabled;
  final SharingMode mode;
  final List<String> allowedViewerUids;
  final List<String> selectedUids;
  final List<String> selectedGroupIds;
  final DateTime? updatedAt;

  /// [viewerUid] (đã là bạn bè) có được xem vị trí không — logic giống Security Rules.
  bool allows(String viewerUid) {
    if (!sharingEnabled) return false;
    return mode == SharingMode.all || allowedViewerUids.contains(viewerUid);
  }

  /// Danh sách người xem hiệu lực (đã sắp xếp, không trùng).
  static List<String> effectiveViewers({
    required Iterable<String> selectedUids,
    required Iterable<String> selectedGroupIds,
    required Iterable<FriendGroup> groups,
  }) {
    final groupIds = selectedGroupIds.toSet();
    final result = <String>{...selectedUids};
    for (final g in groups) {
      if (groupIds.contains(g.id)) result.addAll(g.members);
    }
    return result.toList()..sort();
  }

  /// Bản sao với lựa chọn mới và [allowedViewerUids] được tính lại theo [groups].
  /// Nhóm đã bị xóa sẽ được loại khỏi [selectedGroupIds].
  SharingSettings withSelection({
    List<String>? selectedUids,
    List<String>? selectedGroupIds,
    required List<FriendGroup> groups,
  }) {
    final existing = groups.map((g) => g.id).toSet();
    final uids = (selectedUids ?? this.selectedUids).toSet().toList()..sort();
    final gids = (selectedGroupIds ?? this.selectedGroupIds)
        .where(existing.contains)
        .toSet()
        .toList()
      ..sort();
    return SharingSettings(
      sharingEnabled: sharingEnabled,
      mode: mode,
      selectedUids: uids,
      selectedGroupIds: gids,
      allowedViewerUids:
          effectiveViewers(selectedUids: uids, selectedGroupIds: gids, groups: groups),
      updatedAt: updatedAt,
    );
  }

  /// `true` nếu dữ liệu đã lưu khớp với kết quả tính lại theo [groups].
  bool isConsistentWith(List<FriendGroup> groups) {
    final recomputed = withSelection(groups: groups);
    return _sameSet(recomputed.allowedViewerUids, allowedViewerUids) &&
        _sameSet(recomputed.selectedGroupIds, selectedGroupIds);
  }

  static bool _sameSet(List<String> a, List<String> b) {
    final sa = a.toSet(), sb = b.toSet();
    return sa.length == sb.length && sa.containsAll(sb);
  }

  factory SharingSettings.fromMap(Map<String, dynamic> data) {
    final allowed = List<String>.from(data['allowedViewerUids'] as List? ?? const []);
    return SharingSettings(
      sharingEnabled: data['sharingEnabled'] == true,
      mode: SharingMode.parse(data['mode']),
      allowedViewerUids: allowed,
      // Dữ liệu cũ (trước khi có nhóm): mọi người trong allowedViewerUids là chọn lẻ.
      selectedUids: data.containsKey('selectedUids')
          ? List<String>.from(data['selectedUids'] as List? ?? const [])
          : allowed,
      selectedGroupIds: List<String>.from(data['selectedGroupIds'] as List? ?? const []),
      updatedAt: readDate(data['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'sharingEnabled': sharingEnabled,
        'mode': mode.name,
        'allowedViewerUids': allowedViewerUids,
        'selectedUids': selectedUids,
        'selectedGroupIds': selectedGroupIds,
      };

  SharingSettings copyWith({bool? sharingEnabled, SharingMode? mode}) {
    return SharingSettings(
      sharingEnabled: sharingEnabled ?? this.sharingEnabled,
      mode: mode ?? this.mode,
      allowedViewerUids: allowedViewerUids,
      selectedUids: selectedUids,
      selectedGroupIds: selectedGroupIds,
      updatedAt: updatedAt,
    );
  }
}
