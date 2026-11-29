import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/page_top_bar.dart';
import '../../widgets/notification_item_card.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final List _notifications = List.generate(
    7,
    (i) => {
      'id': 'notif_$i',
      'title': i % 2 == 0 ? 'New Discussion Post' : 'Review Reaction',
      'body': i % 2 == 0
          ? 'Host posted a new topic in Classic Reads'
          : 'Someone liked your review of Frankenstein',
      'isRead': i > 2,
    },
  );

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final muted = context.appColors.textMuted;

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
              child: _notifications.isEmpty
                  ? Center(
                      child: Text(
                        'No notifications yet',
                        style: TextStyle(color: muted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      itemCount: _notifications.length + 1,
                      itemBuilder: (context, index) {
                        if (index == _notifications.length) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                              child: TextButton(
                                onPressed: () {},
                                child: Text(
                                  'load more',
                                  style: TextStyle(color: muted),
                                ),
                              ),
                            ),
                          );
                        }

                        final item = _notifications[index];
                        return NotificationItemCard(
                          id: item['id'],
                          title: item['title'],
                          body: item['body'],
                          isRead: item['isRead'],
                          onTap: () {
                            setState(() => item['isRead'] = true);
                          },
                          onToggleRead: () {
                            setState(() => item['isRead'] = !item['isRead']);
                          },
                          onDelete: () {
                            setState(() => _notifications.removeAt(index));
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}