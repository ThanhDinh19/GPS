import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/validators.dart';
import '../../../data/repositories/user_repository.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../auth/application/session_controller.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _displayName;
  bool _saving = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _displayName = TextEditingController(
      text: context.read<SessionController>().user?.displayName ?? '',
    );
  }

  @override
  void dispose() {
    _displayName.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final uid = context.read<SessionController>().uid;
    if (uid == null) return;
    final users = context.read<UserRepository>();
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    await context.runGuarded(() async {
      final bytes = await file.readAsBytes();
      if (bytes.length > 2 * 1024 * 1024) {
        throw const AppException('Ảnh quá lớn (tối đa 2 MB).');
      }
      final url = await users.uploadAvatar(uid, bytes);
      await users.updateProfile(uid, photoUrl: url);
    }, success: 'Đã cập nhật ảnh đại diện');
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final uid = context.read<SessionController>().uid;
    if (uid == null) return;
    setState(() => _saving = true);
    final ok = await context.runGuarded(
      () => context.read<UserRepository>().updateProfile(uid, displayName: _displayName.text),
      success: 'Đã lưu hồ sơ',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    return Scaffold(
      appBar: AppBar(title: const Text('Hồ sơ')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Stack(
                  children: [
                    UserAvatar(user: user, radius: 48),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: IconButton.filled(
                        tooltip: 'Đổi ảnh đại diện',
                        onPressed: _uploading ? null : _pickAvatar,
                        icon: _uploading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.photo_camera_outlined, size: 18),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                initialValue: '@${user?.username ?? ''}',
                enabled: false,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  helperText: 'Username không thể thay đổi',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _displayName,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Tên hiển thị'),
                validator: Validators.displayName,
              ),
              const SizedBox(height: 24),
              LoadingButton(label: 'Lưu', loading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
