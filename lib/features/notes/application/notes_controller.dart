import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/utils/logger.dart';
import '../../../data/models/note.dart';
import '../../../data/repositories/notes_repository.dart';

/// Ghi chú nhanh của người dùng hiện tại (realtime).
class NotesController extends ChangeNotifier {
  NotesController(this._repo);

  final NotesRepository _repo;

  String? _uid;
  StreamSubscription<List<Note>>? _sub;
  List<Note> _notes = const [];
  bool _loaded = false;
  Object? _error;

  List<Note> get notes => _notes;
  bool get loaded => _loaded;
  Object? get error => _error;

  Note? byId(String id) {
    for (final n in _notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  void bindUser(String? uid) {
    if (uid == _uid) return;
    _sub?.cancel();
    _uid = uid;
    _notes = const [];
    _loaded = false;
    _error = null;
    notifyListeners();
    if (uid == null) return;
    _sub = _repo.watchNotes(uid).listen((notes) {
      _notes = notes;
      _loaded = true;
      _error = null;
      notifyListeners();
    }, onError: (Object e, StackTrace st) {
      AppLogger.error('Notes', 'Lỗi tải ghi chú', e, st);
      _error = e;
      _loaded = true;
      notifyListeners();
    });
  }

  String get _me {
    final uid = _uid;
    if (uid == null) throw StateError('Chưa đăng nhập');
    return uid;
  }

  Future<String> add(String text) => _repo.addNote(_me, text.trim());
  Future<void> update(String id, String text) => _repo.updateNote(_me, id, text.trim());
  Future<void> delete(String id) => _repo.deleteNote(_me, id);

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
