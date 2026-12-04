import '../firebase/firestore_ids.dart';

/// Ghi chú nhanh của người dùng — `notes/{uid}/items/{noteId}`.
class Note {
  const Note({
    required this.id,
    required this.text,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String text;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory Note.fromMap(String id, Map<String, dynamic> data) {
    return Note(
      id: id,
      text: (data['text'] as String?) ?? '',
      createdAt: readDate(data['createdAt']),
      updatedAt: readDate(data['updatedAt']),
    );
  }

  /// Dòng đầu tiên, dùng làm tiêu đề hiển thị.
  String get title {
    for (final line in text.split('\n')) {
      final t = line.trim();
      if (t.isNotEmpty) return t;
    }
    return '(Ghi chú trống)';
  }

  /// Phần nội dung sau dòng tiêu đề, để xem trước.
  String get preview {
    final lines = text.split('\n');
    var started = false;
    final rest = <String>[];
    for (final line in lines) {
      if (!started) {
        if (line.trim().isNotEmpty) started = true;
        continue;
      }
      rest.add(line);
    }
    return rest.join('\n').trim();
  }
}
