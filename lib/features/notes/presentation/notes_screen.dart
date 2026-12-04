import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../data/models/note.dart';
import '../application/notes_controller.dart';

/// Danh sách ghi chú nhanh của người dùng.
class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final notes = context.watch<NotesController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Ghi chú')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/notes/edit'),
        icon: const Icon(Icons.add),
        label: const Text('Ghi chú'),
      ),
      body: _body(context, notes),
    );
  }

  Widget _body(BuildContext context, NotesController notes) {
    if (!notes.loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (notes.error != null) {
      return _Centered(
        icon: Icons.error_outline,
        title: 'Không tải được ghi chú',
        subtitle: 'Kiểm tra kết nối mạng rồi thử lại.',
      );
    }
    if (notes.notes.isEmpty) {
      return const _Centered(
        icon: Icons.sticky_note_2_outlined,
        title: 'Chưa có ghi chú',
        subtitle: 'Nhấn nút "Ghi chú" để thêm ghi chú nhanh.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      itemCount: notes.notes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) => _NoteCard(note: notes.notes[i]),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = note.preview;
    return Dismissible(
      key: ValueKey(note.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete_outline, color: theme.colorScheme.onErrorContainer),
      ),
      confirmDismiss: (_) async {
        return await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('Xóa ghi chú?'),
                content: Text(note.title),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Hủy'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Xóa'),
                  ),
                ],
              ),
            ) ??
            false;
      },
      onDismissed: (_) => context.read<NotesController>().delete(note.id),
      child: Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          title: Text(
            note.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (preview.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              const SizedBox(height: 4),
              Text(
                _formatTime(note.updatedAt),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
              ),
            ],
          ),
          onTap: () => context.push('/notes/edit?id=${note.id}'),
        ),
      ),
    );
  }
}

String _formatTime(DateTime? dt) {
  if (dt == null) return 'Đang lưu…';
  final now = DateTime.now();
  final sameDay = now.year == dt.year && now.month == dt.month && now.day == dt.day;
  return sameDay ? DateFormat('HH:mm').format(dt) : DateFormat('dd/MM/yyyy HH:mm').format(dt);
}

class _Centered extends StatelessWidget {
  const _Centered({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: theme.hintColor),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
