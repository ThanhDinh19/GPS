/**
 * FriendMap — Cloud Functions (2nd gen)
 *
 * Gửi thông báo đẩy (FCM) khi:
 *  - có lời mời kết bạn mới (hoặc lời mời được gửi lại)   → người nhận
 *  - lời mời được chấp nhận                                → người gửi
 *
 * Token FCM lưu ở `fcmTokens/{uid}` (chỉ chủ sở hữu đọc/ghi; Admin SDK bỏ qua rules).
 * Token không còn hợp lệ sẽ được tự động gỡ.
 *
 * Yêu cầu: Firebase project dùng gói Blaze để deploy Cloud Functions.
 */
const { setGlobalOptions } = require("firebase-functions/v2");
const { onDocumentCreated, onDocumentUpdated } = require("firebase-functions/v2/firestore");
const logger = require("firebase-functions/logger");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

initializeApp();

// ĐẶT REGION TRÙNG VỚI VỊ TRÍ CƠ SỞ DỮ LIỆU FIRESTORE của bạn
// (vd: asia-southeast1 cho Singapore). Với multi-region nam5 dùng us-central1, eur3 dùng europe-west1.
const REGION = "asia-southeast1";
setGlobalOptions({ region: REGION, maxInstances: 10 });

const db = getFirestore();

const INVALID_TOKEN_CODES = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
  "messaging/invalid-argument",
]);

async function displayNameOf(uid) {
  const snap = await db.doc(`users/${uid}`).get();
  return snap.get("displayName") || snap.get("username") || "Một người dùng";
}

/**
 * Gửi thông báo tới mọi thiết bị của một người dùng.
 * @param {string} uid
 * @param {{title: string, body: string, data: Record<string, string>}} message
 */
async function sendToUser(uid, { title, body, data }) {
  const ref = db.doc(`fcmTokens/${uid}`);
  const snap = await ref.get();
  const tokens = snap.get("tokens") || [];
  if (tokens.length === 0) {
    logger.info("Người dùng không có thiết bị nhận thông báo", { uid });
    return;
  }

  const response = await getMessaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
    data,
    android: { priority: "high", notification: { channelId: "friend_events" } },
    apns: { payload: { aps: { sound: "default" } } },
  });

  const invalid = [];
  response.responses.forEach((r, i) => {
    if (!r.success && r.error && INVALID_TOKEN_CODES.has(r.error.code)) {
      invalid.push(tokens[i]);
    }
  });
  if (invalid.length > 0) {
    await ref.update({ tokens: FieldValue.arrayRemove(...invalid) });
  }
  logger.info("Đã gửi thông báo", {
    uid,
    success: response.successCount,
    failure: response.failureCount,
    removedTokens: invalid.length,
  });
}

async function notifyFriendRequest(fromUid, toUid) {
  const name = await displayNameOf(fromUid);
  await sendToUser(toUid, {
    title: "Lời mời kết bạn",
    body: `${name} muốn kết bạn với bạn trên FriendMap`,
    data: { type: "friend_request", fromUid },
  });
}

exports.onFriendRequestCreated = onDocumentCreated("friendRequests/{reqId}", async (event) => {
  const data = event.data && event.data.data();
  if (!data || data.status !== "pending") return;
  await notifyFriendRequest(data.fromUid, data.toUid);
});

exports.onFriendRequestUpdated = onDocumentUpdated("friendRequests/{reqId}", async (event) => {
  const before = event.data && event.data.before.data();
  const after = event.data && event.data.after.data();
  if (!before || !after || before.status === after.status) return;

  if (after.status === "accepted") {
    const name = await displayNameOf(after.toUid);
    await sendToUser(after.fromUid, {
      title: "Đã chấp nhận kết bạn",
      body: `${name} đã chấp nhận lời mời kết bạn của bạn`,
      data: { type: "friend_accepted", uid: after.toUid },
    });
  } else if (after.status === "pending") {
    // Lời mời được gửi lại sau khi bị từ chối / hủy.
    await notifyFriendRequest(after.fromUid, after.toUid);
  }
});
