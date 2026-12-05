import 'package:flutter_test/flutter_test.dart';
import 'package:gps/data/models/sharing_settings.dart';
import 'package:gps/features/location_sharing/application/sharing_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

/// Mặc định chia sẻ vị trí: tài khoản chưa có cấu hình thì tự bật và tạo document.
void main() {
  late FakeLocationRepository repo;
  late SharingController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    repo = FakeLocationRepository();
    controller = SharingController(repo, prefs);
  });

  tearDown(() => controller.dispose());

  test('chưa có cấu hình (getSharing = null) → tự tạo document bật sẵn', () async {
    repo.seed = null; // mô phỏng tài khoản chưa từng cấu hình
    controller.bindUser('me');
    // Chờ _ensureDefault chạy xong.
    await Future<void>.delayed(Duration.zero);

    expect(repo.saved, isNotEmpty);
    expect(repo.saved.last.sharingEnabled, isTrue);
    expect(repo.saved.last.mode, SharingMode.all);
  });

  test('đã có cấu hình → KHÔNG ghi đè', () async {
    repo.seed = const SharingSettings(
      sharingEnabled: false,
      mode: SharingMode.all,
      allowedViewerUids: [],
    );
    controller.bindUser('me');
    await Future<void>.delayed(Duration.zero);

    expect(repo.saved, isEmpty); // không tự tạo mặc định
  });
}
