import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../data/models/app_user.dart';
import '../../../data/repositories/user_repository.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../application/friends_controller.dart';
import 'friend_actions.dart';

class SearchUsersScreen extends StatefulWidget {
  const SearchUsersScreen({super.key});

  @override
  State<SearchUsersScreen> createState() => _SearchUsersScreenState();
}

class _SearchUsersScreenState extends State<SearchUsersScreen> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<AppUser> _results = [];
  bool _searching = false;
  String? _error;
  int _seq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(value));
  }

  Future<void> _search(String value) async {
    final q = value.trim();
    final seq = ++_seq;
    if (q.length < 2) {
      setState(() {
        _results = [];
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await context.read<UserRepository>().searchByUsername(q);
      if (!mounted || seq != _seq) return;
      final friends = context.read<FriendsController>();
      for (final u in results) {
        friends.rememberProfile(u);
      }
      setState(() => _results = results);
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = describeError(e));
    } finally {
      if (mounted && seq == _seq) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendsController>();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _query,
          autofocus: true,
          autocorrect: false,
          decoration: const InputDecoration(
            hintText: 'Tìm theo username…',
            border: InputBorder.none,
            prefixText: '@',
          ),
          onChanged: _onChanged,
          onSubmitted: _search,
        ),
      ),
      body: Column(
        children: [
          if (_searching) const LinearProgressIndicator(),
          Expanded(child: _buildBody(friends)),
        ],
      ),
    );
  }

  Widget _buildBody(FriendsController friends) {
    if (_error != null) {
      return EmptyState(icon: Icons.error_outline, title: 'Lỗi tìm kiếm', message: _error);
    }
    if (_query.text.trim().length < 2) {
      return const EmptyState(
        icon: Icons.search,
        title: 'Tìm bạn bè',
        message: 'Nhập ít nhất 2 ký tự của username.',
      );
    }
    if (_results.isEmpty && !_searching) {
      return const EmptyState(icon: Icons.person_search, title: 'Không tìm thấy người dùng');
    }
    return ListView(
      children: [
        for (final user in _results)
          ListTile(
            leading: UserAvatar(user: user),
            title: Text(user.name),
            subtitle: Text('@${user.username}'),
            trailing: _action(friends, user),
          ),
      ],
    );
  }

  Widget _action(FriendsController friends, AppUser user) {
    switch (friends.relationTo(user.uid)) {
      case Relation.self:
        return const Chip(label: Text('Bạn'));
      case Relation.friend:
        return const Chip(avatar: Icon(Icons.check, size: 16), label: Text('Bạn bè'));
      case Relation.blocked:
        return OutlinedButton(
          onPressed: () => context.runGuarded(
            () => friends.unblock(user.uid),
            success: 'Đã bỏ chặn ${user.name}',
          ),
          child: const Text('Bỏ chặn'),
        );
      case Relation.outgoingPending:
        return OutlinedButton(
          onPressed: () {
            final r = friends.outgoingTo(user.uid);
            if (r != null) context.runGuarded(() => friends.cancel(r), success: 'Đã hủy lời mời');
          },
          child: const Text('Hủy lời mời'),
        );
      case Relation.incomingPending:
        return FilledButton(
          onPressed: () {
            final r = friends.incomingFrom(user.uid);
            if (r != null) {
              context.runGuarded(
                () => friends.accept(r),
                success: 'Bạn và ${user.name} đã là bạn bè',
              );
            }
          },
          child: const Text('Chấp nhận'),
        );
      case Relation.none:
        return FilledButton.tonal(
          onPressed: () => FriendActions.sendRequest(context, user.uid),
          child: const Text('Kết bạn'),
        );
    }
  }
}
