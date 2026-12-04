/**
 * Kiểm thử Firestore Security Rules — chạy trên Firestore Emulator:
 *   cd firestore-tests && npm install && npm test
 *
 * Mục tiêu (kế hoạch mục 5, 7, 10): người ngoài không đọc được vị trí, chỉ bạn bè
 * đã chấp nhận + được cho phép mới xem được; request giả bị chặn; quyền đã thu hồi có hiệu lực.
 */
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-friendmap',
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
    },
  });
});

after(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
});

// ------------------------------------------------------------------ helpers
const db = (uid) => env.authenticatedContext(uid).firestore();
const anonDb = () => env.unauthenticatedContext().firestore();

async function seed(fn) {
  await env.withSecurityRulesDisabled(async (ctx) => fn(ctx.firestore()));
}

async function seedUser(uid, username = uid) {
  await seed(async (d) => {
    await setDoc(doc(d, 'users', uid), {
      uid,
      username,
      displayName: uid.toUpperCase(),
      photoUrl: null,
      createdAt: Timestamp.now(),
      lastSeenAt: Timestamp.now(),
    });
    await setDoc(doc(d, 'usernames', username), { uid });
  });
}

const pair = (a, b) => (a < b ? [a, b] : [b, a]);

async function seedFriendship(a, b) {
  const members = pair(a, b);
  await seed((d) =>
    setDoc(doc(d, 'friendships', members.join('_')), {
      members,
      status: 'accepted',
      createdAt: Timestamp.now(),
    }),
  );
}

async function seedSharing(uid, { sharingEnabled = true, mode = 'all', allowedViewerUids = [] } = {}) {
  await seed((d) =>
    setDoc(doc(d, 'locationSharing', uid), {
      sharingEnabled,
      mode,
      allowedViewerUids,
      updatedAt: Timestamp.now(),
    }),
  );
}

async function seedLocation(uid) {
  await seed((d) =>
    setDoc(doc(d, 'locations', uid), {
      latitude: 10.77,
      longitude: 106.7,
      accuracy: 12,
      capturedAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
      sharingEnabled: true,
    }),
  );
}

async function seedRequest(from, to, status = 'pending') {
  await seed((d) =>
    setDoc(doc(d, 'friendRequests', `${from}_${to}`), {
      fromUid: from,
      toUid: to,
      status,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    }),
  );
}

const locationPayload = (overrides = {}) => ({
  latitude: 10.77,
  longitude: 106.7,
  accuracy: 15,
  capturedAt: Timestamp.now(),
  updatedAt: serverTimestamp(),
  sharingEnabled: true,
  ...overrides,
});

const newRequest = (from, to) => ({
  fromUid: from,
  toUid: to,
  status: 'pending',
  createdAt: serverTimestamp(),
  updatedAt: serverTimestamp(),
});

// =================================================================== users
describe('users & usernames', () => {
  test('người đã đăng nhập đọc được hồ sơ; người lạ (chưa đăng nhập) thì không', async () => {
    await seedUser('alice');
    await assertSucceeds(getDoc(doc(db('bob'), 'users', 'alice')));
    await assertFails(getDoc(doc(anonDb(), 'users', 'alice')));
  });

  test('tạo hồ sơ + giữ chỗ username trong cùng batch', async () => {
    const d = db('alice');
    const batch = writeBatch(d);
    batch.set(doc(d, 'usernames', 'alice.nguyen'), { uid: 'alice' });
    batch.set(doc(d, 'users', 'alice'), {
      uid: 'alice',
      username: 'alice.nguyen',
      displayName: 'Alice',
      photoUrl: null,
      createdAt: serverTimestamp(),
      lastSeenAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());
  });

  test('không chiếm được username đã có người dùng', async () => {
    await seedUser('bob', 'taken');
    const d = db('alice');
    const batch = writeBatch(d);
    batch.set(doc(d, 'usernames', 'taken'), { uid: 'alice' });
    batch.set(doc(d, 'users', 'alice'), {
      uid: 'alice',
      username: 'taken',
      displayName: 'Alice',
      photoUrl: null,
      createdAt: serverTimestamp(),
      lastSeenAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  });

  test('không tạo được hồ sơ nếu không giữ chỗ username', async () => {
    await assertFails(
      setDoc(doc(db('alice'), 'users', 'alice'), {
        uid: 'alice',
        username: 'alice',
        displayName: 'Alice',
        photoUrl: null,
        createdAt: serverTimestamp(),
        lastSeenAt: serverTimestamp(),
      }),
    );
  });

  test('không đổi được username; không sửa hồ sơ người khác', async () => {
    await seedUser('alice');
    await assertFails(updateDoc(doc(db('alice'), 'users', 'alice'), { username: 'newname' }));
    await assertSucceeds(updateDoc(doc(db('alice'), 'users', 'alice'), { displayName: 'Alice N' }));
    await assertFails(updateDoc(doc(db('bob'), 'users', 'alice'), { displayName: 'Hacked' }));
  });
});

// ========================================================== friendRequests
describe('friendRequests', () => {
  beforeEach(async () => {
    await seedUser('alice');
    await seedUser('bob');
    await seedUser('carol');
  });

  test('gửi lời mời hợp lệ', async () => {
    await assertSucceeds(
      setDoc(doc(db('alice'), 'friendRequests', 'alice_bob'), newRequest('alice', 'bob')),
    );
  });

  test('không giả mạo người gửi, sai ID, tự mời mình', async () => {
    await assertFails(
      setDoc(doc(db('carol'), 'friendRequests', 'alice_bob'), newRequest('alice', 'bob')),
    );
    await assertFails(
      setDoc(doc(db('alice'), 'friendRequests', 'whatever'), newRequest('alice', 'bob')),
    );
    await assertFails(
      setDoc(doc(db('alice'), 'friendRequests', 'alice_alice'), newRequest('alice', 'alice')),
    );
  });

  test('không gửi được tới người dùng không tồn tại', async () => {
    await assertFails(
      setDoc(doc(db('alice'), 'friendRequests', 'alice_ghost'), newRequest('alice', 'ghost')),
    );
  });

  test('không gửi được khi bị người nhận chặn', async () => {
    await seed((d) => setDoc(doc(d, 'blocks/bob/blocked/alice'), { createdAt: Timestamp.now() }));
    await assertFails(
      setDoc(doc(db('alice'), 'friendRequests', 'alice_bob'), newRequest('alice', 'bob')),
    );
  });

  test('không gửi được khi đã là bạn bè', async () => {
    await seedFriendship('alice', 'bob');
    await assertFails(
      setDoc(doc(db('alice'), 'friendRequests', 'alice_bob'), newRequest('alice', 'bob')),
    );
  });

  test('người thứ ba không đọc được lời mời', async () => {
    await seedRequest('alice', 'bob');
    await assertSucceeds(getDoc(doc(db('bob'), 'friendRequests', 'alice_bob')));
    await assertFails(getDoc(doc(db('carol'), 'friendRequests', 'alice_bob')));
  });

  test('truy vấn lời mời phải lọc theo chính mình', async () => {
    await seedRequest('alice', 'bob');
    const mine = query(
      collection(db('bob'), 'friendRequests'),
      where('toUid', '==', 'bob'),
      where('status', '==', 'pending'),
    );
    await assertSucceeds(getDocs(mine));
    await assertFails(getDocs(collection(db('bob'), 'friendRequests')));
    const others = query(collection(db('carol'), 'friendRequests'), where('toUid', '==', 'bob'));
    await assertFails(getDocs(others));
  });

  test('chỉ người nhận được chấp nhận; người gửi chỉ được hủy', async () => {
    await seedRequest('alice', 'bob');
    const ref = (uid) => doc(db(uid), 'friendRequests', 'alice_bob');
    await assertFails(updateDoc(ref('alice'), { status: 'accepted', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref('carol'), { status: 'declined', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref('bob'), { status: 'cancelled', updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(ref('alice'), { status: 'cancelled', updatedAt: serverTimestamp() }));
  });

  test('người nhận từ chối; người gửi gửi lại được', async () => {
    await seedRequest('alice', 'bob');
    await assertSucceeds(
      updateDoc(doc(db('bob'), 'friendRequests', 'alice_bob'), {
        status: 'declined',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db('alice'), 'friendRequests', 'alice_bob'), {
        status: 'pending',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

// ============================================================= friendships
describe('friendships', () => {
  beforeEach(async () => {
    await seedUser('alice');
    await seedUser('bob');
    await seedUser('mallory');
  });

  test('chấp nhận lời mời: cập nhật request + tạo friendship trong cùng batch', async () => {
    await seedRequest('alice', 'bob');
    const d = db('bob');
    const batch = writeBatch(d);
    batch.update(doc(d, 'friendRequests', 'alice_bob'), {
      status: 'accepted',
      updatedAt: serverTimestamp(),
    });
    batch.set(doc(d, 'friendships', 'alice_bob'), {
      members: ['alice', 'bob'],
      status: 'accepted',
      createdAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());
  });

  test('không tự tạo friendship khi không có lời mời đang chờ', async () => {
    await assertFails(
      setDoc(doc(db('mallory'), 'friendships', 'alice_mallory'), {
        members: ['alice', 'mallory'],
        status: 'accepted',
        createdAt: serverTimestamp(),
      }),
    );
  });

  test('người gửi lời mời không tự chấp nhận thay người nhận', async () => {
    await seedRequest('alice', 'bob');
    const d = db('alice');
    const batch = writeBatch(d);
    batch.update(doc(d, 'friendRequests', 'alice_bob'), {
      status: 'accepted',
      updatedAt: serverTimestamp(),
    });
    batch.set(doc(d, 'friendships', 'alice_bob'), {
      members: ['alice', 'bob'],
      status: 'accepted',
      createdAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  });

  test('người ngoài không đọc/xóa được friendship', async () => {
    await seedFriendship('alice', 'bob');
    await assertSucceeds(getDoc(doc(db('alice'), 'friendships', 'alice_bob')));
    await assertFails(getDoc(doc(db('mallory'), 'friendships', 'alice_bob')));
    await assertFails(deleteDoc(doc(db('mallory'), 'friendships', 'alice_bob')));
    await assertSucceeds(deleteDoc(doc(db('bob'), 'friendships', 'alice_bob')));
  });
});

// =============================================================== locations
describe('locations', () => {
  beforeEach(async () => {
    for (const u of ['alice', 'bob', 'carol', 'mallory']) await seedUser(u);
  });

  test('chủ sở hữu ghi được vị trí khi đang bật chia sẻ', async () => {
    await seedSharing('alice', { sharingEnabled: true });
    await assertSucceeds(setDoc(doc(db('alice'), 'locations', 'alice'), locationPayload()));
  });

  test('KHÔNG ghi được vị trí khi tắt chia sẻ hoặc chưa cấu hình', async () => {
    await assertFails(setDoc(doc(db('alice'), 'locations', 'alice'), locationPayload()));
    await seedSharing('alice', { sharingEnabled: false });
    await assertFails(setDoc(doc(db('alice'), 'locations', 'alice'), locationPayload()));
  });

  test('không ghi vị trí của người khác, không ghi dữ liệu sai', async () => {
    await seedSharing('alice');
    await seedSharing('bob');
    await assertFails(setDoc(doc(db('bob'), 'locations', 'alice'), locationPayload()));
    await assertFails(
      setDoc(doc(db('alice'), 'locations', 'alice'), locationPayload({ latitude: 123 })),
    );
    await assertFails(
      setDoc(doc(db('alice'), 'locations', 'alice'), locationPayload({ extra: 'x' })),
    );
  });

  test('bạn bè đọc được khi chia sẻ "tất cả bạn bè"', async () => {
    await seedFriendship('alice', 'bob');
    await seedSharing('alice', { mode: 'all' });
    await seedLocation('alice');
    await assertSucceeds(getDoc(doc(db('bob'), 'locations', 'alice')));
  });

  test('người lạ KHÔNG đọc được vị trí, kể cả khi đang chia sẻ', async () => {
    await seedSharing('alice', { mode: 'all' });
    await seedLocation('alice');
    await assertFails(getDoc(doc(db('mallory'), 'locations', 'alice')));
    await assertFails(getDoc(doc(anonDb(), 'locations', 'alice')));
  });

  test('người lạ có tên trong allowedViewerUids nhưng chưa là bạn → vẫn bị chặn', async () => {
    await seedSharing('alice', { mode: 'selected', allowedViewerUids: ['mallory'] });
    await seedLocation('alice');
    await assertFails(getDoc(doc(db('mallory'), 'locations', 'alice')));
  });

  test('bạn bè KHÔNG đọc được khi chủ sở hữu tắt chia sẻ', async () => {
    await seedFriendship('alice', 'bob');
    await seedSharing('alice', { sharingEnabled: false });
    await seedLocation('alice');
    await assertFails(getDoc(doc(db('bob'), 'locations', 'alice')));
  });

  test('chế độ "chỉ người được chọn"', async () => {
    await seedFriendship('alice', 'bob');
    await seedFriendship('alice', 'carol');
    await seedSharing('alice', { mode: 'selected', allowedViewerUids: ['bob'] });
    await seedLocation('alice');
    await assertSucceeds(getDoc(doc(db('bob'), 'locations', 'alice')));
    await assertFails(getDoc(doc(db('carol'), 'locations', 'alice')));
  });

  test('hủy kết bạn thì mất quyền xem ngay', async () => {
    await seedFriendship('alice', 'bob');
    await seedSharing('alice', { mode: 'all' });
    await seedLocation('alice');
    await assertSucceeds(getDoc(doc(db('bob'), 'locations', 'alice')));
    await assertSucceeds(deleteDoc(doc(db('alice'), 'friendships', 'alice_bob')));
    await assertFails(getDoc(doc(db('bob'), 'locations', 'alice')));
  });

  test('không ai list được toàn bộ collection locations', async () => {
    await seedFriendship('alice', 'bob');
    await seedSharing('alice');
    await seedLocation('alice');
    await assertFails(getDocs(collection(db('bob'), 'locations')));
    await assertFails(getDocs(collection(db('alice'), 'locations')));
  });
});

// ======================================================== private documents
describe('dữ liệu riêng tư', () => {
  beforeEach(async () => {
    await seedUser('alice');
    await seedUser('bob');
    await seedFriendship('alice', 'bob');
  });

  test('locationSharing chỉ chủ sở hữu đọc được (bạn bè cũng không)', async () => {
    await seedSharing('alice', { mode: 'selected', allowedViewerUids: ['bob'] });
    await assertSucceeds(getDoc(doc(db('alice'), 'locationSharing', 'alice')));
    await assertFails(getDoc(doc(db('bob'), 'locationSharing', 'alice')));
  });

  test('chủ sở hữu ghi locationSharing hợp lệ; dữ liệu sai bị từ chối', async () => {
    const ref = doc(db('alice'), 'locationSharing', 'alice');
    await assertSucceeds(
      setDoc(ref, {
        sharingEnabled: true,
        mode: 'all',
        allowedViewerUids: [],
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(ref, {
        sharingEnabled: true,
        mode: 'everyone',
        allowedViewerUids: [],
        updatedAt: serverTimestamp(),
      }),
    );
  });

  test('locationSharing chấp nhận selectedUids / selectedGroupIds hợp lệ, từ chối quá giới hạn', async () => {
    const ref = doc(db('alice'), 'locationSharing', 'alice');
    const base = {
      sharingEnabled: true,
      mode: 'selected',
      allowedViewerUids: ['bob'],
      selectedUids: [],
      selectedGroupIds: ['g1'],
      updatedAt: serverTimestamp(),
    };
    await assertSucceeds(setDoc(ref, base));
    const tooMany = Array.from({ length: 21 }, (_, i) => `g${i}`);
    await assertFails(setDoc(ref, { ...base, selectedGroupIds: tooMany }));
    await assertFails(setDoc(ref, { ...base, selectedUids: 'bob' }));
  });

  test('friendGroups chỉ chủ sở hữu đọc/ghi', async () => {
    const groups = [{ id: 'g1', name: 'Gia đình', members: ['bob'] }];
    await assertSucceeds(
      setDoc(doc(db('alice'), 'friendGroups', 'alice'), { groups, updatedAt: serverTimestamp() }),
    );
    await assertSucceeds(getDoc(doc(db('alice'), 'friendGroups', 'alice')));
    await assertFails(getDoc(doc(db('bob'), 'friendGroups', 'alice')));
    await assertFails(
      setDoc(doc(db('bob'), 'friendGroups', 'alice'), { groups: [], updatedAt: serverTimestamp() }),
    );
    await assertFails(
      setDoc(doc(db('alice'), 'friendGroups', 'alice'), {
        groups,
        updatedAt: serverTimestamp(),
        hacked: true,
      }),
    );
  });

  test('fcmTokens và danh sách chặn chỉ chủ sở hữu đọc được', async () => {
    await seed(async (d) => {
      await setDoc(doc(d, 'fcmTokens', 'alice'), { tokens: ['t1'], updatedAt: Timestamp.now() });
      await setDoc(doc(d, 'blocks/alice/blocked/carol'), { createdAt: Timestamp.now() });
    });
    await assertSucceeds(getDoc(doc(db('alice'), 'fcmTokens', 'alice')));
    await assertFails(getDoc(doc(db('bob'), 'fcmTokens', 'alice')));
    await assertSucceeds(getDocs(collection(db('alice'), 'blocks/alice/blocked')));
    await assertFails(getDocs(collection(db('bob'), 'blocks/alice/blocked')));
  });
});

// ------------------------------------------------------------------- notes
describe('notes — ghi chú riêng tư', () => {
  test('chủ sở hữu tạo / đọc / sửa / xóa ghi chú của mình', async () => {
    const ref = doc(db('alice'), 'notes/alice/items/n1');
    await assertSucceeds(
      setDoc(ref, { text: 'xin chào', createdAt: serverTimestamp(), updatedAt: serverTimestamp() }),
    );
    await assertSucceeds(getDoc(ref));
    await assertSucceeds(getDocs(collection(db('alice'), 'notes/alice/items')));
    await assertSucceeds(updateDoc(ref, { text: 'sửa', updatedAt: serverTimestamp() }));
    await assertSucceeds(deleteDoc(ref));
  });

  test('người khác không đọc / ghi được ghi chú của mình', async () => {
    await seed((d) =>
      setDoc(doc(d, 'notes/alice/items/n1'), {
        text: 'bí mật',
        createdAt: Timestamp.now(),
        updatedAt: Timestamp.now(),
      }),
    );
    await assertFails(getDoc(doc(db('bob'), 'notes/alice/items/n1')));
    await assertFails(getDocs(collection(db('bob'), 'notes/alice/items')));
    await assertFails(
      setDoc(doc(db('bob'), 'notes/alice/items/n2'), {
        text: 'chen vào',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });

  test('từ chối field lạ hoặc thiếu dấu thời gian', async () => {
    await assertFails(
      setDoc(doc(db('alice'), 'notes/alice/items/n3'), {
        text: 'x',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        hacked: true,
      }),
    );
    await assertFails(
      setDoc(doc(db('alice'), 'notes/alice/items/n4'), { text: 'thiếu thời gian' }),
    );
  });
});

// -------------------------------------------------------------- phân quyền
describe('phân quyền tab (admin)', () => {
  const adminDb = () =>
    env.authenticatedContext('admin', { email: 'admin@gmail.com' }).firestore();

  beforeEach(async () => {
    await seedUser('bob');
  });

  test('admin đặt allowedTabs cho tài khoản khác', async () => {
    await assertSucceeds(
      updateDoc(doc(adminDb(), 'users', 'bob'), { allowedTabs: ['map', 'notes'] }),
    );
  });

  test('admin không đặt được key tab không hợp lệ', async () => {
    await assertFails(
      updateDoc(doc(adminDb(), 'users', 'bob'), { allowedTabs: ['hacker'] }),
    );
  });

  test('người thường không phân quyền được cho ai', async () => {
    await seedUser('alice');
    await assertFails(
      updateDoc(doc(db('alice'), 'users', 'bob'), { allowedTabs: ['map'] }),
    );
  });

  test('admin không mượn nhánh này để sửa field khác', async () => {
    await assertFails(
      updateDoc(doc(adminDb(), 'users', 'bob'), { displayName: 'BỊ ĐỔI' }),
    );
  });

  test('admin đặt allowedSettings cho tài khoản khác', async () => {
    await assertSucceeds(
      updateDoc(doc(adminDb(), 'users', 'bob'), {
        allowedSettings: ['sharing', 'privacy'],
      }),
    );
  });

  test('admin không đặt được mục cài đặt không hợp lệ', async () => {
    await assertFails(
      updateDoc(doc(adminDb(), 'users', 'bob'), { allowedSettings: ['hacker'] }),
    );
  });

  test('người thường không đặt được allowedSettings', async () => {
    await seedUser('alice');
    await assertFails(
      updateDoc(doc(db('alice'), 'users', 'bob'), { allowedSettings: ['sharing'] }),
    );
  });
});
