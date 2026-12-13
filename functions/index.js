const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');
admin.initializeApp();

exports.sendUserPushNotification = onDocumentCreated(
  'users/{userId}/notifications/{notifId}',
  async (event) => {
    const notif = event.data?.data();
    if (!notif || notif.deliverPush === false) return;

    const userSnap = await admin
        .firestore()
        .collection('users')
        .doc(event.params.userId)
        .get();
    const tokens = userSnap.data()?.fcmTokens || [];
    if (!tokens.length) return;

    const response = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: {
        title: notif.title || 'Biblio',
        body: notif.body || '',
      },
      data: {
        type: notif.type || '',
        route: notif.route || '',
        clubId: notif.clubId || '',
        bookId: notif.bookId || '',
      },
    });

    // Prune invalid/expired tokens automatically
    const invalidTokens = [];
    response.responses.forEach((res, idx) => {
      if (!res.success) invalidTokens.push(tokens[idx]);
    });
    if (invalidTokens.length) {
      await userSnap.ref.update({
        fcmTokens: admin.firestore.FieldValue.arrayRemove(...invalidTokens),
      });
    }
  },
);