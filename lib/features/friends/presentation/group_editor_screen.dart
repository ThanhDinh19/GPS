import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/models/friend_group.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../application/friend_groups_controller.dart';
import '../application/friends_controller.dart';

/// Tạo mới (khi [groupId] null) hoặc sửa/xóa một nhóm bạn.
class GroupEditorScreen extends StatefulWidget {
  const GroupEditorScreen({super.key, this.groupId});

  final String? groupId;

  @override
  State<GroupEditorScreen> createState() => _GroupEditorScreenState();
}

class _GroupEditorScreenState extends State<GroupEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late Set<String> _members;
  FriendGroup? _original;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final id = widget.groupId;
    _original = id == null ? null : context.read<FriendGroupsController>().byId(id);
    _name = TextEditingController(text: _original?.name ?? '');
    _members = {...?_original?.members};
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final groups = context.read<FriendGroupsController>();
    // Chỉ giữ những người hiện vẫn là bạn bè.
    final friendUids = context.read<FriendsController>().friendUids.toSet();
    final members = _members.where(friendUids.contains).toList();
    setState(() => _saving = true);
    final original = _original;
    final ok = await context.runGuarded(
      () => original == null
          ? groups.createGroup(_name.text, members)
          : groups.updateGroup(original.copyWith(name: _name.text.trim(), members: members)),
      success: original == null ? 'Đã tạo nhóm' : 'Đã lưu nhóm',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).maybePop();
  }

  Future<void> _delete() async {
    final original = _original;
    if (original == null) return;
    final confirmed = await context.confirm(
      title: 'Xóa nhóm "${original.name}"?',
      message: 'Nếu bạn đang chia sẻ vị trí theo nhóm này, các thành viên sẽ không còn được xem '
          '(trừ khi được chọn riêng).',
      confirmText: 'Xóa nhóm',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final ok = await context.runGuarded(
      () => context.read<FriendGroupsController>().deleteGroup(original.id),
      success: 'Đã xóa nhóm',
    );
    if (ok && mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendsController>();
    final uids = friends.sortedFriendUids;
    return Scaffold(
      appBar: AppBar(
        title: Text(_original == null ? 'Tạo nhóm' : 'Sửa nhóm'),
        actions: [
          if (_original != null)
            IconButton(
              tooltip: 'Xóa nhóm',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Tên nhóm',
                  hintText: 'Vd: Gia đình, Đồng nghiệp',
                ),
                validator: FriendGroupsController.validateName,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                'Thành viên (${_members.where(uids.contains).length})',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (uids.isEmpty)
              const ListTile(title: Text('Bạn chưa có bạn bè nào để thêm vào nhóm.'))
            else
              for (final uid in uids)
                CheckboxListTile(
                  secondary: UserAvatar(user: friends.profile(uid), uid: uid, radius: 18),
                  title: Text(friends.profile(uid)?.name ?? 'Người dùng'),
                  value: _members.contains(uid),
                  onChanged: (v) => setState(() {
                    v == true ? _members.add(uid) : _members.remove(uid);
                  }),
                ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: LoadingButton(label: 'Lưu', loading: _saving, onPressed: _save),
            ),
          ],
        ),
      ),
    );
  }
}
