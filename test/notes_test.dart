import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gps/data/models/note.dart';
import 'package:gps/data/repositories/notes_repository.dart';
import 'package:gps/features/notes/application/notes_controller.dart';

/// Repository giả cho NotesController (không cần Firebase).
class FakeNotesRepository implements NotesRepository {
  final _controller = StreamController<List<Note>>.broadcast();
  final List<Note> notes = [];
  final addCalls = <String>[];
  final updateCalls = <(String, String)>[];
  final deleteCalls = <String>[];
  int _seq = 0;

  void emit() => _controller.add(List.of(notes));

  @override
  Stream<List<Note>> watchNotes(String uid) => _controller.stream;

  @override
  Future<String> addNote(String uid, String text) async {
    addCalls.add(text);
    final id = 'n${_seq++}';
    notes.insert(0, Note(id: id, text: text, updatedAt: DateTime(2026, 1, 1)));
    emit();
    return id;
  }

  @override
  Future<void> updateNote(String uid, String id, String text) async {
    updateCalls.add((id, text));
  }

  @override
  Future<void> deleteNote(String uid, String id) async {
    deleteCalls.add(id);
    notes.removeWhere((n) => n.id == id);
    emit();
  }
}

void main() {
  group('Note model', () {
    test('title = dòng không trống đầu tiên, preview = phần còn lại', () {
      const note = Note(id: '1', text: 'Mua sữa\nvà bánh mì');
      expect(note.title, 'Mua sữa');
      expect(note.preview, 'và bánh mì');
    });

    test('bỏ qua dòng trống ở đầu', () {
      const note = Note(id: '1', text: '   \n\n  Việc cần làm\nchi tiết');
      expect(note.title, 'Việc cần làm');
      expect(note.preview, 'chi tiết');
    });

    test('ghi chú một dòng: preview rỗng', () {
      const note = Note(id: '1', text: 'Chỉ một dòng');
      expect(note.title, 'Chỉ một dòng');
      expect(note.preview, '');
    });

    test('ghi chú rỗng', () {
      const note = Note(id: '1', text: '   ');
      expect(note.title, '(Ghi chú trống)');
      expect(note.preview, '');
    });

    test('fromMap đọc text', () {
      final note = Note.fromMap('abc', {'text': 'xin chào'});
      expect(note.id, 'abc');
      expect(note.text, 'xin chào');
    });
  });

  group('NotesController', () {
    late FakeNotesRepository repo;
    late NotesController controller;

    setUp(() {
      repo = FakeNotesRepository();
      controller = NotesController(repo);
    });

    tearDown(() => controller.dispose());

    test('bindUser nạp ghi chú từ stream', () async {
      controller.bindUser('me');
      expect(controller.loaded, isFalse);
      repo.notes.add(const Note(id: '1', text: 'A'));
      repo.emit();
      await Future<void>.delayed(Duration.zero);
      expect(controller.loaded, isTrue);
      expect(controller.notes.single.text, 'A');
    });

    test('add cắt khoảng trắng và gọi repo', () async {
      controller.bindUser('me');
      await controller.add('  ghi chú  ');
      expect(repo.addCalls, ['ghi chú']);
    });

    test('update và delete chuyển tiếp đến repo', () async {
      controller.bindUser('me');
      await controller.update('1', '  sửa  ');
      await controller.delete('1');
      expect(repo.updateCalls, [('1', 'sửa')]);
      expect(repo.deleteCalls, ['1']);
    });

    test('byId tìm đúng ghi chú', () async {
      controller.bindUser('me');
      repo.notes.add(const Note(id: 'x', text: 'tìm tôi'));
      repo.emit();
      await Future<void>.delayed(Duration.zero);
      expect(controller.byId('x')?.text, 'tìm tôi');
      expect(controller.byId('none'), isNull);
    });

    test('đổi user sẽ reset danh sách', () async {
      controller.bindUser('me');
      repo.notes.add(const Note(id: '1', text: 'A'));
      repo.emit();
      await Future<void>.delayed(Duration.zero);
      expect(controller.notes, isNotEmpty);
      controller.bindUser(null);
      expect(controller.notes, isEmpty);
      expect(controller.loaded, isFalse);
    });
  });
}
