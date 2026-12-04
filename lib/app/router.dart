import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/application/session_controller.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/friends/presentation/blocked_users_screen.dart';
import '../features/friends/presentation/friends_screen.dart';
import '../features/friends/presentation/group_editor_screen.dart';
import '../features/friends/presentation/groups_screen.dart';
import '../features/friends/presentation/search_users_screen.dart';
import '../features/location_sharing/presentation/sharing_settings_screen.dart';
import '../features/map/presentation/map_screen.dart';
import '../features/notes/presentation/note_editor_screen.dart';
import '../features/notes/presentation/notes_screen.dart';
import '../features/permissions/presentation/permissions_screen.dart';
import '../features/permissions/tab_access.dart';
import '../features/profile/presentation/edit_profile_screen.dart';
import '../features/profile/presentation/setup_profile_screen.dart';
import '../features/settings/presentation/privacy_policy_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import 'home_shell.dart';

const _authRoutes = {'/login', '/register', '/forgot-password'};

/// Tab đầu tiên tài khoản hiện tại được phép xem.
String _firstTabLocation(SessionController session) {
  final tabs = visibleTabs(allowedKeys: session.allowedTabs, isAdmin: session.isAdmin);
  return tabs.first.location;
}

/// Điều hướng theo trạng thái phiên:
/// - Đang kiểm tra → /splash
/// - Chưa đăng nhập → /login, /register, /forgot-password
/// - Đã đăng nhập, chưa có hồ sơ → /setup-profile
/// - Sẵn sàng → các tab chính (/map, /friends, /notes, /settings) theo quyền được cấp
/// `/privacy` truy cập được ở mọi trạng thái.
GoRouter createRouter(SessionController session, GlobalKey<NavigatorState> rootKey) {
  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: '/map',
    refreshListenable: session,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (loc == '/privacy') return null;
      switch (session.status) {
        case SessionStatus.initializing:
          return loc == '/splash' ? null : '/splash';
        case SessionStatus.signedOut:
          return _authRoutes.contains(loc) ? null : '/login';
        case SessionStatus.needsProfile:
          return loc == '/setup-profile' ? null : '/setup-profile';
        case SessionStatus.ready:
          if (_authRoutes.contains(loc) || loc == '/splash' || loc == '/setup-profile') {
            return _firstTabLocation(session);
          }
          // Màn Phân quyền chỉ dành cho admin.
          if (loc.startsWith('/settings/permissions') && !session.isAdmin) {
            return '/settings';
          }
          // Chặn truy cập tab chưa được cấp quyền.
          final tab = AppTab.ofLocation(loc);
          if (tab != null) {
            final tabs = visibleTabs(allowedKeys: session.allowedTabs, isAdmin: session.isAdmin);
            if (!tabs.contains(tab)) return tabs.first.location;
          }
          // Chặn truy cập mục Cài đặt chưa được cấp quyền (vd /settings/sharing).
          // Lưu ý: /privacy đã được cho qua ở đầu hàm nên không bị chặn.
          final setting = SettingsItem.ofLocation(loc);
          if (setting != null &&
              !canSeeSetting(setting,
                  allowedKeys: session.allowedSettings, isAdmin: session.isAdmin)) {
            return '/settings';
          }
          return null;
      }
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/map'),
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/forgot-password', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/setup-profile', builder: (_, _) => const SetupProfileScreen()),
      GoRoute(path: '/privacy', builder: (_, _) => const PrivacyPolicyScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/map',
              builder: (_, state) => MapScreen(focusUid: state.uri.queryParameters['focus']),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/friends',
              builder: (_, state) => FriendsScreen(initialTab: state.uri.queryParameters['tab']),
              routes: [
                GoRoute(path: 'search', builder: (_, _) => const SearchUsersScreen()),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/notes',
              builder: (_, _) => const NotesScreen(),
              routes: [
                GoRoute(
                  path: 'edit',
                  builder: (_, state) =>
                      NoteEditorScreen(noteId: state.uri.queryParameters['id']),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/settings',
              builder: (_, _) => const SettingsScreen(),
              routes: [
                GoRoute(path: 'profile', builder: (_, _) => const EditProfileScreen()),
                GoRoute(path: 'sharing', builder: (_, _) => const SharingSettingsScreen()),
                GoRoute(path: 'blocked', builder: (_, _) => const BlockedUsersScreen()),
                GoRoute(path: 'permissions', builder: (_, _) => const PermissionsScreen()),
                GoRoute(
                  path: 'groups',
                  builder: (_, _) => const GroupsScreen(),
                  routes: [
                    GoRoute(
                      path: 'edit',
                      builder: (_, state) =>
                          GroupEditorScreen(groupId: state.uri.queryParameters['id']),
                    ),
                  ],
                ),
              ],
            ),
          ]),
        ],
      ),
    ],
  );
}
