import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../features/auth/application/session_controller.dart';
import '../features/friends/application/friends_controller.dart';
import '../features/permissions/tab_access.dart';

/// Khung chính với thanh điều hướng dưới. Các tab hiển thị tùy theo quyền được admin cấp.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final tabs = visibleTabs(allowedKeys: session.allowedTabs, isAdmin: session.isAdmin);
    final incoming = context.select<FriendsController, int>((f) => f.incoming.length);

    // Vị trí của nhánh đang mở trong danh sách tab hiển thị.
    var selected = tabs.indexWhere((t) => t.index == navigationShell.currentIndex);
    if (selected < 0) selected = 0;

    return Scaffold(
      body: navigationShell,
      // NavigationBar cần tối thiểu 2 mục; nếu chỉ còn 1 tab thì ẩn thanh dưới.
      bottomNavigationBar: tabs.length < 2
          ? null
          : NavigationBar(
              selectedIndex: selected,
              onDestinationSelected: (i) {
                final branch = tabs[i].index;
                navigationShell.goBranch(
                  branch,
                  initialLocation: branch == navigationShell.currentIndex,
                );
              },
              destinations: [
                for (final tab in tabs) _destination(tab, incoming),
              ],
            ),
    );
  }

  NavigationDestination _destination(AppTab tab, int incoming) {
    if (tab == AppTab.friends) {
      return NavigationDestination(
        icon: Badge(
          isLabelVisible: incoming > 0,
          label: Text('$incoming'),
          child: Icon(tab.icon),
        ),
        selectedIcon: Badge(
          isLabelVisible: incoming > 0,
          label: Text('$incoming'),
          child: Icon(tab.selectedIcon),
        ),
        label: tab.label,
      );
    }
    return NavigationDestination(
      icon: Icon(tab.icon),
      selectedIcon: Icon(tab.selectedIcon),
      label: tab.label,
    );
  }
}
