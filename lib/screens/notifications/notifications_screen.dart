import 'package:flutter/material.dart';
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
  int _limit = 15;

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
            child: Column(
              children: [
                const PageTopBar(showBackButton: true),
                const SizedBox(height: 18),
                Text(
                  'Notifications',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: notifications.isEmpty
                      ? Center(
                          child: Text(
                            'No notifications yet',
                            style: TextStyle(color: muted),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          itemCount: notifications.length + 1,
                          itemBuilder: (context, index) {
                            if (index == notifications.length) {
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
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
                              );
                            }

                            final item = notifications[index] as Map;
                            final notifId = (item['id'] as String?) ?? '';
                            final title =
                                (item['title'] as String?) ?? 'Notification';
                            final body = (item['body'] as String?) ?? '';
                            final isRead = (item['isRead'] as bool?) ?? false;

                            return NotificationItemCard(
                              id: notifId,
                              title: title,
                              body: body,
                              isRead: isRead,
                              onTap: () {
                                if (uid.isNotEmpty &&
                                    notifId.isNotEmpty &&
                                    !isRead) {
                                  authService.setNotificationRead(
                                    uid: uid,
                                    notificationId: notifId,
                                    isRead: true,
                                  );
                                }
                              },
                              onToggleRead: () {
                                if (uid.isNotEmpty && notifId.isNotEmpty) {
                                  authService.setNotificationRead(
                                    uid: uid,
                                    notificationId: notifId,
                                    isRead: !isRead,
                                  );
                                }
                              },
                              onDelete: () {
                                if (uid.isNotEmpty && notifId.isNotEmpty) {
                                  authService.deleteNotification(
                                    uid: uid,
                                    notificationId: notifId,
                                  );
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}