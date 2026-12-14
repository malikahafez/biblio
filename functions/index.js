const { setGlobalOptions } = require("firebase-functions");
const {
  onDocumentCreated,
  onDocumentUpdated,
} = require("firebase-functions/v2/firestore");
const logger = require("firebase-functions/logger");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

setGlobalOptions({ maxInstances: 10 });
initializeApp();

const DOC_PATH = "users/{userId}/notifications/{notifId}";

const INVALID_TARGET_CODES = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
  "messaging/invalid-argument",
]);

function normalizeStringArray(raw) {
  if (!Array.isArray(raw)) return [];
  return [
    ...new Set(
      raw
        .filter((item) => typeof item === "string" && item.trim().length > 0)
        .map((item) => item.trim()),
    ),
  ];
}

async function sendPushForNotification({ notifRef, notif, userId, notifId }) {
  if (!notif || notif.deliverPush === false) return;

  const db = getFirestore();
  const messaging = getMessaging();

  // Check muted_clubs (matching AuthFirestoreService)
  const clubId = notif.clubId ? String(notif.clubId).trim() : "";
  if (clubId) {
    const muteSnap = await db
      .collection("users")
      .doc(userId)
      .collection("muted_clubs")
      .doc(clubId)
      .get();
    if (muteSnap.exists && muteSnap.data()?.muted !== false) {
      logger.info("Skipping push for muted club", { userId, clubId, notifId });
      return;
    }
  }

  const userRef = db.collection("users").doc(userId);
  const userSnap = await userRef.get();
  if (!userSnap.exists) return;

  const userData = userSnap.data() || {};
  if (userData.pushNotificationsEnabled === false) {
    logger.info("Skipping push; user disabled notifications", {
      userId,
      notifId,
    });
    return;
  }

  const fids = normalizeStringArray(userData.fcmInstallationIds);
  const tokens = normalizeStringArray(userData.fcmTokens);
  if (fids.length === 0 && tokens.length === 0) {
    logger.info("No FCM installation IDs or tokens found for user", {
      userId,
      notifId,
    });
    return;
  }

  const basePayload = {
    notification: {
      title: String(notif.title || "Biblio"),
      body: String(notif.body || ""),
    },
    data: {
      notifId: String(notifId),
      type: String(notif.type ?? ""),
      route: String(notif.route ?? ""),
      clubId,
      bookId: String(notif.bookId ?? ""),
    },
  };

  const invalidFids = [];
  const invalidTokens = [];

  // Send to each FID individually via messaging.send({ ...basePayload, fid })
  for (const fid of fids) {
    try {
      await messaging.send({
        ...basePayload,
        fid,
      });
    } catch (err) {
      if (err && INVALID_TARGET_CODES.has(err.code)) {
        invalidFids.push(fid);
      } else {
        logger.error("Failed sending push to FID", {
          userId,
          notifId,
          fid,
          error: err?.message || String(err),
        });
      }
    }
  }

  // Only call sendEachForMulticast when tokens is a non-empty array
  if (tokens.length > 0) {
    const tokenResponse = await messaging.sendEachForMulticast({
      ...basePayload,
      tokens,
    });
    tokenResponse.responses.forEach((res, idx) => {
      if (
        !res.success &&
        res.error &&
        INVALID_TARGET_CODES.has(res.error.code)
      ) {
        invalidTokens.push(tokens[idx]);
      }
    });
  }

  const cleanupUpdates = {};
  if (invalidFids.length > 0) {
    cleanupUpdates.fcmInstallationIds = FieldValue.arrayRemove(...invalidFids);
  }
  if (invalidTokens.length > 0) {
    cleanupUpdates.fcmTokens = FieldValue.arrayRemove(...invalidTokens);
  }

  if (Object.keys(cleanupUpdates).length > 0) {
    await userRef.set(cleanupUpdates, { merge: true });
    logger.info("Cleaned up invalid push targets", {
      userId,
      invalidFidsCount: invalidFids.length,
      invalidTokensCount: invalidTokens.length,
    });
  }

  await notifRef.set(
    {
      deliverPush: false,
      pushSentAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
}

// Equivalent to v1 onCreate
exports.onNotificationCreated = onDocumentCreated(DOC_PATH, async (event) => {
  const snap = event.data;
  if (!snap) return;
  const { userId, notifId } = event.params;
  await sendPushForNotification({
    notifRef: snap.ref,
    notif: snap.data(),
    userId,
    notifId,
  });
});

// Equivalent to v1 onUpdate (only sends when deliverPush flips to true)
exports.onNotificationUpdated = onDocumentUpdated(DOC_PATH, async (event) => {
  const after = event.data?.after;
  const before = event.data?.before;
  if (!after || !before) return;

  const afterData = after.data() || {};
  const beforeData = before.data() || {};
  if (beforeData.deliverPush !== true && afterData.deliverPush === true) {
    const { userId, notifId } = event.params;
    await sendPushForNotification({
      notifRef: after.ref,
      notif: afterData,
      userId,
      notifId,
    });
  }
});