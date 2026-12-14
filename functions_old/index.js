const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { logger } = require('firebase-functions');
const admin = require('firebase-admin');

admin.initializeApp();

const INVALID_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

exports.sendUserPushNotification = onDocumentCreated(
  'users/{userId}/notifications/{notifId}',
  async (event) => {
    const notif = event.data?.data();
    if (!notif || notif.deliverPush === false) return;

    const { userId, notifId } = event.params;
    const db = admin.firestore();

    // Respect per-club mute settings if a clubId is attached
    const clubId = notif.clubId ? String(notif.clubId).trim() : '';
    if (clubId) {
      const muteSnap = await db
        .collection('users')
        .doc(userId)
        .collection('mutedClubs')
        .doc(clubId)
        .get();
      if (muteSnap.exists && muteSnap.data()?.muted !== false) {
        return;
      }
    }

    const userRef = db.collection('users').doc(userId);
    const userSnap = await userRef.get();
    if (!userSnap.exists) return;

    const userData = userSnap.data() || {};
    if (userData.pushNotificationsEnabled === false) return;

    const rawTokens = Array.isArray(userData.fcmTokens) ? userData.fcmTokens : [];
    const tokens = [...new Set(rawTokens.filter((t) => typeof t === 'string' && t.trim().length > 0))];
    if (!tokens.length) return;

    const response = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: {
        title: String(notif.title || 'Biblio'),
        body: String(notif.body || ''),
      },
      data: {
        notifId: String(notifId),
        type: String(notif.type ?? ''),
        route: String(notif.route ?? ''),
        clubId,
        bookId: String(notif.bookId ?? ''),
      },
    });

    const invalidTokens = [];
    response.responses.forEach((res, idx) => {
      if (!res.success && res.error && INVALID_TOKEN_CODES.has(res.error.code)) {
        invalidTokens.push(tokens[idx]);
      }
    });

    if (invalidTokens.length > 0) {
      await userRef.update({
        fcmTokens: admin.firestore.FieldValue.arrayRemove(...invalidTokens),
      });
      logger.info(`Removed ${invalidTokens.length} invalid FCM tokens for user ${userId}`);
    }
  },
);