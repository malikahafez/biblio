import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/notification_item_card.dart';
import '../../widgets/page_top_bar.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;
  int _limit = 15;
  bool _fcmInitialized = false;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMsgSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_fcmInitialized) {
      _fcmInitialized = true;
      _initFcm();
    }
  }

  Future<void> _initFcm() async {
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';
    if (uid.isEmpty) return;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      // On Apple platforms, ensure the APNs token is ready before registering
      if (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS) {
        final apnsToken = await messaging.getAPNSToken();
        if (apnsToken == null) return;
      }

      _tokenRefreshSub = messaging.onRegistered.listen((installationId) {
        if (installationId.isNotEmpty) {
          authService.saveUserFcmToken(uid: uid, token: installationId);
        }
      });

      await messaging.register();

      _foregroundMsgSub = FirebaseMessaging.onMessage.listen((message) {
        if (!mounted) return;
        final title = message.notification?.title ??
            (message.data['title'] as String?) ??
            'New Notification';
        final body = message.notification?.body ??
            (message.data['body'] as String?) ??
            '';
        final route = _resolveRouteFromData(message.data);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(body.isNotEmpty ? '$title: $body' : title),
            action: route != null
                ? SnackBarAction(
                    label: 'Open',
                    onPressed: () => _navigateToRoute(route),
                  )
                : null,
          ),
        );
      });

      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final route = _resolveRouteFromData(message.data);
        if (route != null && mounted) {
          _navigateToRoute(route);
        }
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null && mounted) {
        final route = _resolveRouteFromData(initialMessage.data);
        if (route != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _navigateToRoute(route);
          });
        }
      }
    } catch (e) {
      debugPrint('FCM setup skipped or unavailable: $e');
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _tokenRefreshSub?.cancel();
    _foregroundMsgSub?.cancel();
    _openedAppSub?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final maxExtent = _scrollController.position.maxScrollExtent;
    final direction = _scrollController.position.userScrollDirection;

    bool nextShowChrome = _showChrome;
    if (offset <= 12 || (maxExtent > 0 && offset >= maxExtent - 24)) {
      nextShowChrome = true;
    } else if (direction == ScrollDirection.reverse && offset > 32) {
      nextShowChrome = false;
    } else if (direction == ScrollDirection.forward) {
      nextShowChrome = true;
    }

    if (nextShowChrome != _showChrome) {
      setState(() => _showChrome = nextShowChrome);
    }
  }

  String? _resolveRouteFromData(Map<String, dynamic> data) {
    final explicitRoute = (data['route'] as String?)?.trim() ?? '';
    if (explicitRoute.isNotEmpty) {
      return explicitRoute.startsWith('/') ? explicitRoute : '/$explicitRoute';
    }
    final clubId = (data['clubId'] as String?)?.trim() ?? '';
    if (clubId.isNotEmpty) {
      return '/clubs/$clubId';
    }
    final bookId = (data['bookId'] as String?)?.trim() ?? '';
    if (bookId.isNotEmpty) {
      return '/book/$bookId';
    }
    return null;
  }

  void _navigateToRoute(String route) {
    try {
      context.push(route);
    } catch (_) {
      context.go(route);
    }
  }

  void _handleNotificationTap({
    required AuthFirestoreService authService,
    required String uid,
    required Map item,
  }) {
    final notifId = (item['id'] as String?) ?? '';
    final isRead = (item['isRead'] as bool?) ?? false;
    if (uid.isNotEmpty && notifId.isNotEmpty && !isRead) {
      authService.setNotificationRead(
        uid: uid,
        notificationId: notifId,
        isRead: true,
      );
    }
    final data = item.map((k, v) => MapEntry(k.toString(), v));
    final route = _resolveRouteFromData(data);
    if (route != null) {
      _navigateToRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final muted = context.appColors.textMuted;
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamUserNotifications(uid, limit: _limit),
      builder: (context, snapshot) {
        final notifications = (snapshot.data as List?) ?? const [];

        return Scaffold(
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final height = constraints.maxHeight;

                final isCompactPhone = width < 380;
                final isTablet = width >= 600 && width < 900;
                final isDesktop = width >= 900;
                final isShortViewport = height < 620;

                final horizontalPadding = isDesktop
                    ? 48.0
                    : isTablet
                        ? 36.0
                        : isCompactPhone
                            ? 16.0
                            : 24.0;
                final titleFontSize = isDesktop
                    ? 28.0
                    : isCompactPhone
                        ? 22.0
                        : 26.0;
                final headerGap = isShortViewport ? 12.0 : 18.0;

                return Column(
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeInOut,
                      child: _showChrome
                          ? const PageTopBar(showBackButton: true)
                          : const SizedBox.shrink(),
                    ),
                    SizedBox(height: headerGap),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: Text(
                        'Notifications',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: titleFontSize,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                    SizedBox(height: headerGap),
                    Expanded(
                      child: notifications.isEmpty
                          ? Center(
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 460,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.notifications_none_rounded,
                                        size: isCompactPhone ? 36 : 44,
                                        color: muted,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'No notifications yet',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: isCompactPhone ? 14 : 15,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: EdgeInsets.symmetric(
                                horizontal: horizontalPadding,
                              ),
                              itemCount: notifications.length + 1,
                              itemBuilder: (context, index) {
                                Widget wrapItem(Widget child) {
                                  return Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 720,
                                      ),
                                      child: child,
                                    ),
                                  );
                                }

                                if (index == notifications.length) {
                                  return wrapItem(
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Center(
                                        child: TextButton(
                                          onPressed: () {
                                            setState(() => _limit += 15);
                                          },
                                          child: Text(
                                            'load more',
                                            style: TextStyle(color: muted),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }

                                final item = notifications[index] as Map;
                                final notifId = (item['id'] as String?) ?? '';
                                final title = (item['title'] as String?) ??
                                    'Notification';
                                final body = (item['body'] as String?) ?? '';
                                final isRead =
                                    (item['isRead'] as bool?) ?? false;

                                return wrapItem(
                                  NotificationItemCard(
                                    id: notifId,
                                    title: title,
                                    body: body,
                                    isRead: isRead,
                                    onTap: () => _handleNotificationTap(
                                      authService: authService,
                                      uid: uid,
                                      item: item,
                                    ),
                                    onToggleRead: () {
                                      if (uid.isNotEmpty &&
                                          notifId.isNotEmpty) {
                                        authService.setNotificationRead(
                                          uid: uid,
                                          notificationId: notifId,
                                          isRead: !isRead,
                                        );
                                      }
                                    },
                                    onDelete: () {
                                      if (uid.isNotEmpty &&
                                          notifId.isNotEmpty) {
                                        authService.deleteNotification(
                                          uid: uid,
                                          notificationId: notifId,
                                        );
                                      }
                                    },
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}