import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../models/note.dart';

/// Ghi chú riêng tư của từng người — `notes/{uid}/items/{noteId}` (chỉ chủ sở hữu).
class NotesRepository {
  NotesRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _items(String uid) =>
      _db.collection(Collections.notes).doc(uid).collection(Collections.noteItems);

  Stream<List<Note>> watchNotes(String uid) {
    return _items(uid).orderBy('updatedAt', descending: true).snapshots().map(
          (snap) => snap.docs.map((d) => Note.fromMap(d.id, d.data())).toList(),
        );
  }

  Future<String> addNote(String uid, String text) async {
    final ref = await _items(uid).add({
      'text': text,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> updateNote(String uid, String id, String text) {
    return _items(uid).doc(id).update({
      'text': text,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteNote(String uid, String id) => _items(uid).doc(id).delete();
}
