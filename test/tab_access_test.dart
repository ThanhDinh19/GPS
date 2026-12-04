import 'package:flutter_test/flutter_test.dart';
import 'package:gps/features/permissions/tab_access.dart';

void main() {
  group('visibleTabs', () {
    test('admin thấy tất cả tab dù allowedTabs là gì', () {
      expect(visibleTabs(allowedKeys: const [], isAdmin: true), AppTab.values);
      expect(visibleTabs(allowedKeys: const ['map'], isAdmin: true), AppTab.values);
    });

    test('chưa phân quyền (null) → thấy tất cả', () {
      expect(visibleTabs(allowedKeys: null, isAdmin: false), AppTab.values);
    });

    test('Cài đặt luôn hiển thị kể cả khi không được cấp', () {
      expect(
        visibleTabs(allowedKeys: const [], isAdmin: false),
        [AppTab.settings],
      );
    });

    test('chỉ các tab được cấp + Cài đặt, giữ đúng thứ tự', () {
      expect(
        visibleTabs(allowedKeys: const ['notes', 'map'], isAdmin: false),
        [AppTab.map, AppTab.notes, AppTab.settings],
      );
    });

    test('key lạ bị bỏ qua', () {
      expect(
        visibleTabs(allowedKeys: const ['khong_ton_tai'], isAdmin: false),
        [AppTab.settings],
      );
    });
  });

  group('AppTab.ofLocation', () {
    test('khớp đúng tab theo tiền tố đường dẫn', () {
      expect(AppTab.ofLocation('/map'), AppTab.map);
      expect(AppTab.ofLocation('/friends/search'), AppTab.friends);
      expect(AppTab.ofLocation('/notes/edit'), AppTab.notes);
      expect(AppTab.ofLocation('/settings/permissions'), AppTab.settings);
    });

    test('đường dẫn ngoài tab → null', () {
      expect(AppTab.ofLocation('/privacy'), isNull);
      expect(AppTab.ofLocation('/login'), isNull);
    });
  });

  group('AppTab.fromKey', () {
    test('trả về tab đúng key', () {
      expect(AppTab.fromKey('notes'), AppTab.notes);
      expect(AppTab.fromKey('settings'), AppTab.settings);
    });
    test('key không hợp lệ → null', () {
      expect(AppTab.fromKey('xyz'), isNull);
    });
  });

  test('configurableTabs không gồm settings; alwaysOnTabs = [settings]', () {
    expect(configurableTabs, [AppTab.map, AppTab.friends, AppTab.notes]);
    expect(alwaysOnTabs, [AppTab.settings]);
  });

  group('canSeeSetting', () {
    test('admin thấy mọi mục dù allowedSettings là gì', () {
      expect(
        canSeeSetting(SettingsItem.sharing, allowedKeys: const [], isAdmin: true),
        isTrue,
      );
    });

    test('chưa phân quyền (null) → thấy tất cả', () {
      expect(
        canSeeSetting(SettingsItem.blocked, allowedKeys: null, isAdmin: false),
        isTrue,
      );
    });

    test('chỉ thấy mục được cấp', () {
      expect(
        canSeeSetting(SettingsItem.sharing, allowedKeys: const ['sharing'], isAdmin: false),
        isTrue,
      );
      expect(
        canSeeSetting(SettingsItem.privacy, allowedKeys: const ['sharing'], isAdmin: false),
        isFalse,
      );
    });

    test('danh sách rỗng → không thấy mục nào', () {
      for (final item in SettingsItem.values) {
        expect(
          canSeeSetting(item, allowedKeys: const [], isAdmin: false),
          isFalse,
        );
      }
    });
  });

  group('SettingsItem', () {
    test('ofLocation khớp theo tiền tố đường dẫn', () {
      expect(SettingsItem.ofLocation('/settings/sharing'), SettingsItem.sharing);
      expect(SettingsItem.ofLocation('/settings/blocked'), SettingsItem.blocked);
      expect(SettingsItem.ofLocation('/privacy'), SettingsItem.privacy);
    });

    test('đường dẫn khác → null', () {
      expect(SettingsItem.ofLocation('/settings'), isNull);
      expect(SettingsItem.ofLocation('/settings/permissions'), isNull);
      expect(SettingsItem.ofLocation('/map'), isNull);
    });

    test('fromKey', () {
      expect(SettingsItem.fromKey('privacy'), SettingsItem.privacy);
      expect(SettingsItem.fromKey('xyz'), isNull);
    });

    test('configurableSettings gồm đủ 3 mục', () {
      expect(configurableSettings,
          [SettingsItem.sharing, SettingsItem.blocked, SettingsItem.privacy]);
    });
  });
}
