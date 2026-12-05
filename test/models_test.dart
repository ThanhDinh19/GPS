import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps/data/firebase/firestore_ids.dart';
import 'package:gps/data/models/app_user.dart';
import 'package:gps/data/models/friend_group.dart';
import 'package:gps/data/models/friend_request.dart';
import 'package:gps/data/models/friendship.dart';
import 'package:gps/data/models/sharing_settings.dart';
import 'package:gps/data/models/user_location.dart';

void main() {
  group('FirestoreIds', () {
    test('friendship ID không phụ thuộc thứ tự và khớp với sortedPair', () {
      expect(FirestoreIds.friendship('bob', 'alice'), 'alice_bob');
      expect(FirestoreIds.friendship('alice', 'bob'), 'alice_bob');
      expect(FirestoreIds.sortedPair('bob', 'alice'), ['alice', 'bob']);
    });

    test('friendRequest ID có hướng', () {
      expect(FirestoreIds.friendRequest('alice', 'bob'), 'alice_bob');
      expect(FirestoreIds.friendRequest('bob', 'alice'), 'bob_alice');
    });
  });

  group('AppUser', () {
    test('fromMap + initials', () {
      final u = AppUser.fromMap('u1', {
        'username': 'nguyen.an',
        'displayName': 'Nguyễn Văn An',
        'createdAt': Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
      });
      expect(u.username, 'nguyen.an');
      expect(u.initials, 'NA');
      expect(u.createdAt, DateTime.utc(2026, 1, 1).toLocal());
    });

    test('tên trống thì dùng username', () {
      final u = AppUser.fromMap('u1', {'username': 'minh', 'displayName': '  '});
      expect(u.name, 'minh');
      expect(u.initials, 'MI');
    });
  });

  group('FriendRequest / Friendship', () {
    test('parse status & otherUid', () {
      final r = FriendRequest.fromMap('a_b', {'fromUid': 'a', 'toUid': 'b', 'status': 'accepted'});
      expect(r.status, FriendRequestStatus.accepted);
      expect(r.isPending, isFalse);
      expect(r.otherUid('a'), 'b');
      expect(FriendRequestStatus.parse('???'), FriendRequestStatus.pending);

      final f = Friendship.fromMap('a_b', {'members': ['a', 'b']});
      expect(f.otherUid('b'), 'a');
    });
  });

  group('SharingSettings', () {
    test('placeholder initial KHÔNG chia sẻ', () {
      expect(SharingSettings.initial.sharingEnabled, isFalse);
      expect(SharingSettings.initial.allows('x'), isFalse);
    });

    test('defaultOn: bật sẵn chia sẻ cho mọi bạn bè', () {
      expect(SharingSettings.defaultOn.sharingEnabled, isTrue);
      expect(SharingSettings.defaultOn.mode, SharingMode.all);
      expect(SharingSettings.defaultOn.allows('anyone'), isTrue);
    });

    test('allows theo chế độ', () {
      const all = SharingSettings(sharingEnabled: true, mode: SharingMode.all, allowedViewerUids: []);
      expect(all.allows('anyone'), isTrue);

      const selected = SharingSettings(
        sharingEnabled: true,
        mode: SharingMode.selected,
        allowedViewerUids: ['bob'],
      );
      expect(selected.allows('bob'), isTrue);
      expect(selected.allows('carol'), isFalse);
      expect(selected.copyWith(sharingEnabled: false).allows('bob'), isFalse);
    });

    test('toMap/fromMap khứ hồi', () {
      const s = SharingSettings(
        sharingEnabled: true,
        mode: SharingMode.selected,
        allowedViewerUids: ['a', 'b'],
      );
      final back = SharingSettings.fromMap(s.toMap());
      expect(back.mode, SharingMode.selected);
      expect(back.allowedViewerUids, ['a', 'b']);
      expect(SharingMode.parse('garbage'), SharingMode.all);
    });
  });

  group('Chia sẻ theo nhóm', () {
    const family = FriendGroup(id: 'g1', name: 'Gia đình', members: ['mom', 'dad']);
    const work = FriendGroup(id: 'g2', name: 'Đồng nghiệp', members: ['boss', 'dad']);
    const base = SharingSettings(
      sharingEnabled: true,
      mode: SharingMode.selected,
      allowedViewerUids: [],
    );

    test('người xem hiệu lực = chọn lẻ ∪ thành viên các nhóm đã chọn (không trùng)', () {
      final s = base.withSelection(
        selectedUids: ['friend', 'dad'],
        selectedGroupIds: ['g1'],
        groups: [family, work],
      );
      expect(s.allowedViewerUids, ['dad', 'friend', 'mom']);
      expect(s.allows('mom'), isTrue);
      expect(s.allows('boss'), isFalse);
    });

    test('thêm người vào nhóm đang chia sẻ → được xem sau khi tính lại', () {
      final s = base.withSelection(selectedGroupIds: ['g1'], groups: [family]);
      final grown = family.copyWith(members: [...family.members, 'sister']);
      expect(s.isConsistentWith([grown]), isFalse);
      expect(s.withSelection(groups: [grown]).allows('sister'), isTrue);
    });

    test('xóa nhóm → thành viên mất quyền (trừ người được chọn lẻ), id nhóm được dọn', () {
      final s = base.withSelection(
        selectedUids: ['dad'],
        selectedGroupIds: ['g1'],
        groups: [family],
      );
      final after = s.withSelection(groups: const []);
      expect(after.selectedGroupIds, isEmpty);
      expect(after.allowedViewerUids, ['dad']);
    });

    test('dữ liệu cũ (chưa có selectedUids) giữ nguyên người được xem', () {
      final legacy = SharingSettings.fromMap({
        'sharingEnabled': true,
        'mode': 'selected',
        'allowedViewerUids': ['a', 'b'],
      });
      expect(legacy.selectedUids, ['a', 'b']);
      expect(legacy.isConsistentWith(const []), isTrue);
    });

    test('FriendGroup toMap/fromMap', () {
      final back = FriendGroup.fromMap(family.toMap());
      expect(back.id, 'g1');
      expect(back.name, 'Gia đình');
      expect(back.members, ['mom', 'dad']);
    });
  });

  group('UserLocation.freshness', () {
    final now = DateTime(2026, 1, 1, 12);
    UserLocation at(Duration age) => UserLocation(
          uid: 'u',
          latitude: 0,
          longitude: 0,
          accuracy: 10,
          capturedAt: now.subtract(age),
        );

    test('live / recent / stale', () {
      expect(at(const Duration(minutes: 1)).freshness(now), LocationFreshness.live);
      expect(at(const Duration(minutes: 10)).freshness(now), LocationFreshness.recent);
      expect(at(const Duration(hours: 2)).freshness(now), LocationFreshness.stale);
    });

    test('fromMap ưu tiên capturedAt', () {
      final loc = UserLocation.fromMap('u', {
        'latitude': 10,
        'longitude': 106.5,
        'accuracy': 8,
        'capturedAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now.add(const Duration(minutes: 5))),
      });
      expect(loc.latitude, 10.0);
      expect(loc.capturedAt, now);
      expect(loc.isPoorAccuracy, isFalse);
    });
  });
}
