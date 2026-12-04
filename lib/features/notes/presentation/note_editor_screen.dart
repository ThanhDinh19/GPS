import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../application/notes_controller.dart';

/// Soạn / sửa một ghi chú. Tự lưu khi rời màn hình.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, this.noteId});

  final String? noteId;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final TextEditingController _controller;
  late final String _initial;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final notes = context.read<NotesController>();
    final existing = widget.noteId == null ? null : notes.byId(widget.noteId!);
    _initial = existing?.text ?? '';
    _controller = TextEditingController(text: _initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    final text = _controller.text.trim();
    final notes = context.read<NotesController>();
    final id = widget.noteId;
    if (id == null) {
      if (text.isNotEmpty) await notes.add(text);
    } else if (text != _initial.trim()) {
      if (text.isEmpty) {
        await notes.delete(id);
      } else {
        await notes.update(id, text);
      }
    }
  }

  Future<void> _delete() async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notes = context.read<NotesController>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xóa ghi chú?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final id = widget.noteId;
    if (id != null) {
      _saving = true; // chặn _save() chạy lại khi pop
      await notes.delete(id);
    }
    messenger.showSnackBar(const SnackBar(content: Text('Đã xóa ghi chú')));
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.noteId == null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        await _save();
        if (nav.canPop()) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(isNew ? 'Ghi chú mới' : 'Sửa ghi chú'),
          actions: [
            if (!isNew)
              IconButton(
                tooltip: 'Xóa',
                icon: const Icon(Icons.delete_outline),
                onPressed: _delete,
              ),
            IconButton(
              tooltip: 'Xong',
              icon: const Icon(Icons.check),
              onPressed: () async {
                final nav = Navigator.of(context);
                await _save();
                if (nav.canPop()) nav.pop();
              },
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _controller,
            autofocus: isNew,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              border: InputBorder.none,
              hintText: 'Nhập ghi chú…',
            ),
          ),
        ),
      ),
    );
  }
}
