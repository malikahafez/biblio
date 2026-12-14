import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../firebase_options.dart';

/// Top-level background handler invoked when the app is terminated or backgrounded.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: kIsWeb ? null : DefaultFirebaseOptions.currentPlatform,
  );
  debugPrint('FCM background message received: ${message.messageId}');
}

class PushNotificationService {
  final FirebaseMessaging _messaging;
  final FirebaseFirestore _db;
  final FlutterLocalNotificationsPlugin _localNotifications;

  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
        'biblio_activity_channel',
        'Biblio Activity & Serials',
        description: 'Notifications for new serial issues, book club posts, replies, and reactions.',
        importance: Importance.high,
      );

  StreamSubscription<String>? _registeredSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  String? _boundUid;
  String? _lastInstallationId;
  String? _pendingInitialRoute;
  void Function(String route)? _onNavigateRoute;

  PushNotificationService({
    FirebaseMessaging? messaging,
    FirebaseFirestore? firestore,
    FlutterLocalNotificationsPlugin? localNotifications,
  }) : _messaging = messaging ?? FirebaseMessaging.instance,
       _db = firestore ?? FirebaseFirestore.instance,
       _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin();

  Future<void> initialize({
    void Function(String route)? onNavigateRoute,
  }) async {
    _onNavigateRoute = onNavigateRoute;

    if (!kIsWeb) {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _localNotifications.initialize(
        settings: const InitializationSettings(
          android: androidInit,
          iOS: darwinInit,
        ),
        onDidReceiveNotificationResponse: (NotificationResponse details) {
          final route = details.payload;
          if (route != null && route.isNotEmpty) {
            _onNavigateRoute?.call(route);
          }
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(_androidChannel);
    }

    // Subscribe to onRegistered BEFORE calling register() so no FID event is missed
    await _registeredSub?.cancel();
    _registeredSub = _messaging.onRegistered.listen(
      (String installationId) async {
        _lastInstallationId = installationId;
        final activeUid = _boundUid;
        if (activeUid != null &&
            activeUid.isNotEmpty &&
            installationId.isNotEmpty) {
          await _saveInstallationIdToUserDoc(activeUid, installationId);
        }
      },
      onError: (Object err) {
        debugPrint('FCM FID registration error: $err');
      },
    );

    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    await _foregroundSub?.cancel();
    _foregroundSub = FirebaseMessaging.onMessage.listen(
      _handleForegroundMessage,
    );

    await _openedAppSub?.cancel();
    _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleMessageTap,
    );

    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleMessageTap(initialMessage);
    }
  }

  Future<void> syncUserRegistration({
    required String uid,
    required bool pushEnabled,
    String? webVapidKey,
  }) async {
    if (uid.isEmpty) return;
    _boundUid = uid;

    if (!pushEnabled) {
      await removeCurrentDeviceRegistration(uid);
      return;
    }

    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    final granted =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
    if (!granted) return;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await _messaging.getAPNSToken();
    }

    await _messaging.setAutoInitEnabled(true);
    await _messaging.register(vapidKey: webVapidKey);
  }

  Future<void> _saveInstallationIdToUserDoc(
    String uid,
    String installationId,
  ) async {
    // Remove this device's FID from any other user doc that still had it cached
    try {
      final staleUsers = await _db
          .collection('users')
          .where('fcmInstallationIds', arrayContains: installationId)
          .get();
      for (final doc in staleUsers.docs) {
        if (doc.id != uid) {
          await doc.reference.set({
            'fcmInstallationIds': FieldValue.arrayRemove([installationId]),
          }, SetOptions(merge: true));
        }
      }
    } catch (_) {
      // Ignore if security rules restrict cross-user queries
    }

    await _db.collection('users').doc(uid).set({
      'fcmInstallationIds': FieldValue.arrayUnion([installationId]),
      'lastFcmInstallationId': installationId,
      'fcmUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> removeCurrentDeviceRegistration(String uid) async {
    final cachedFid = _lastInstallationId;
    _lastInstallationId = null;
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser != null &&
        currentUser.uid == uid &&
        uid.isNotEmpty &&
        cachedFid != null &&
        cachedFid.isNotEmpty) {
      try {
        await _db
            .collection('users')
            .doc(uid)
            .set({
              'fcmInstallationIds': FieldValue.arrayRemove([cachedFid]),
            }, SetOptions(merge: true))
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }

    try {
      await _messaging.unregister();
    } catch (_) {}
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    if (kIsWeb) return;
    final notification = message.notification;
    final title =
        notification?.title ?? (message.data['title'] as String?) ?? 'Biblio';
    final body = notification?.body ?? (message.data['body'] as String?) ?? '';
    final route = (message.data['route'] as String?) ?? '';
    if (body.isEmpty && notification == null) return;

    await _localNotifications.show(
      id: message.hashCode,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannel.id,
          _androidChannel.name,
          channelDescription: _androidChannel.description,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: route,
    );
  }

  void _handleMessageTap(RemoteMessage message) {
    final route = (message.data['route'] as String?) ?? '';
    if (route.isEmpty) return;
    if (_onNavigateRoute != null) {
      _onNavigateRoute!.call(route);
    } else {
      _pendingInitialRoute = route;
    }
  }

  void setNavigationHandler(void Function(String route) onNavigateRoute) {
    _onNavigateRoute = onNavigateRoute;
    final pending = _pendingInitialRoute;
    if (pending != null && pending.isNotEmpty) {
      _pendingInitialRoute = null;
      _onNavigateRoute?.call(pending);
    }
  }

  Future<void> dispose() async {
    await _registeredSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
  }
}
