import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/current_serial_card.dart';
import '../../widgets/notification_item_card.dart';

class HomePageScreen extends StatefulWidget {
  final VoidCallback onOpenTbrLists;
  final VoidCallback onOpenAllNotifications;
  final VoidCallback onOpenExplore;
  final Function(String bookId) onOpenReader;

  const HomePageScreen({
    super.key,
    required this.onOpenTbrLists,
    required this.onOpenAllNotifications,
    required this.onOpenExplore,
    required this.onOpenReader,
  });

  @override
  State<HomePageScreen> createState() => _HomePageScreenState();
}

class _HomePageScreenState extends State<HomePageScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamUserProfile(uid),
      builder: (context, userSnap) {
        final user = userSnap.data as AppUser?;
        final badges = user?.badgeNames ?? const [];

        return StreamBuilder(
          stream: authService.streamBooks(),
          builder: (context, booksSnap) {
            final booksList = (booksSnap.data as List?) ?? const [];
            final bookById = {
              for (final item in booksList)
                (item as BookModel).id: item,
            };

            return StreamBuilder(
              stream: authService.streamUserSerialProgress(uid),
              builder: (context, progressSnap) {
                final rawProgress = (progressSnap.data as List?) ?? const [];
                final progressList = rawProgress
                    .map((item) => item as SerialProgressModel)
                    .toList()
                  ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

                // Primary serial: most recently updated subscribed serial (or most recent overall)
                final activeSerials = progressList
                    .where((p) => p.status == 'subscribed')
                    .toList();
                final primaryEntry = activeSerials.isNotEmpty
                    ? activeSerials.first
                    : (progressList.isNotEmpty ? progressList.first : null);

                final primaryBook = primaryEntry != null
                    ? bookById[primaryEntry.bookId]
                    : null;
                final String? currentBookId = primaryEntry?.bookId;
                final String? currentBookTitle = primaryBook?.title;
                final double? currentProgress = primaryEntry?.progress;

                // Jump back in: remaining non-completed serials
                final jumpBackInSerials = progressList
                    .where((p) =>
                        p.bookId != currentBookId && p.status != 'completed')
                    .toList();

                return StreamBuilder(
                  stream: authService.streamUserNotifications(uid),
                  builder: (context, notifSnap) {
                    final notifications =
                        (notifSnap.data as List?) ?? const [];

                    return Scaffold(
                      key: _scaffoldKey,
                      endDrawer: Drawer(
                        width: MediaQuery.of(context).size.width * 0.56,
                        backgroundColor: colorScheme.surface,
                        child: SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                Text(
                                  'Notifications',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Expanded(
                                  child: notifications.isEmpty
                                      ? Center(
                                          child: Text(
                                            'No notifications yet',
                                            style: TextStyle(
                                              color: colors.textMuted,
                                              fontSize: 13,
                                            ),
                                          ),
                                        )
                                      : ListView.builder(
                                          itemCount: notifications.length > 4
                                              ? 4
                                              : notifications.length,
                                          itemBuilder: (context, index) {
                                            final notif =
                                                notifications[index] as Map;
                                            return NotificationItemCard(
                                              id: (notif['id'] as String?) ??
                                                  'notif_$index',
                                              title:
                                                  (notif['title'] as String?) ??
                                                      'Notification',
                                              body:
                                                  (notif['body'] as String?) ??
                                                      '',
                                              isRead:
                                                  (notif['isRead'] as bool?) ??
                                                      false,
                                              compact: true,
                                              onTap: () {
                                                Navigator.pop(context);
                                                widget.onOpenAllNotifications();
                                              },
                                            );
                                          },
                                        ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    widget.onOpenAllNotifications();
                                  },
                                  child: Text(
                                    'see all',
                                    style: TextStyle(
                                      color: colors.textMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      body: SafeArea(
                        child: Column(
                          children: [
                            Container(
                              height: 52,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              color: colors.topBarBackground,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      Icons.notifications_none_rounded,
                                      size: 26,
                                      color: colorScheme.onSurface,
                                    ),
                                    onPressed: () => _scaffoldKey.currentState
                                        ?.openEndDrawer(),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(22),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CurrentSerialCard(
                                      bookTitle: currentBookTitle,
                                      progress: currentProgress ?? 0.0,
                                      onTap: () {
                                        if (currentBookId != null) {
                                          widget.onOpenReader(currentBookId);
                                        }
                                      },
                                      onAddNewSerial: widget.onOpenExplore,
                                    ),
                                    const SizedBox(height: 18),
                                    SizedBox(
                                      width: double.infinity,
                                      height: 56,
                                      child: ElevatedButton(
                                        onPressed: widget.onOpenTbrLists,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: colorScheme
                                              .surfaceContainerHighest,
                                          foregroundColor:
                                              colorScheme.onSurface,
                                        ),
                                        child: const Text(
                                          'My TBR Lists',
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 22),
                                    Text(
                                      'badges',
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      height: 76,
                                      child: badges.isEmpty
                                          ? Align(
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                'No badges earned yet',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: colors.textMuted,
                                                ),
                                              ),
                                            )
                                          : ListView.separated(
                                              scrollDirection: Axis.horizontal,
                                              itemCount: badges.length,
                                              separatorBuilder: (_, _) =>
                                                  const SizedBox(width: 14),
                                              itemBuilder: (context, index) {
                                                final badgeLabel =
                                                    badges[index].toString();
                                                return Tooltip(
                                                  message: badgeLabel,
                                                  child: CircleAvatar(
                                                    radius: 34,
                                                    backgroundColor: colorScheme
                                                        .surfaceContainerHighest,
                                                    child: Icon(
                                                      Icons
                                                          .emoji_events_outlined,
                                                      color: colors.textMuted,
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                    ),
                                    const SizedBox(height: 22),
                                    Text(
                                      'jump back in',
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    SizedBox(
                                      height: 105,
                                      child: jumpBackInSerials.isEmpty
                                          ? Align(
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                'No other active serials yet',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: colors.textMuted,
                                                ),
                                              ),
                                            )
                                          : ListView.separated(
                                              scrollDirection: Axis.horizontal,
                                              itemCount:
                                                  jumpBackInSerials.length,
                                              separatorBuilder: (_, _) =>
                                                  const SizedBox(width: 16),
                                              itemBuilder: (context, index) {
                                                final entry =
                                                    jumpBackInSerials[index];
                                                final book =
                                                    bookById[entry.bookId];
                                                final coverUrl = book?.coverUrl;
                                                final title =
                                                    book?.title ?? entry.bookId;
                                                final progressRatio = entry
                                                    .progress
                                                    .clamp(0.0, 1.0);

                                                return GestureDetector(
                                                  onTap: () =>
                                                      widget.onOpenReader(
                                                          entry.bookId),
                                                  child: SizedBox(
                                                    width: 78,
                                                    child: Column(
                                                      children: [
                                                        CircleAvatar(
                                                          radius: 34,
                                                          backgroundColor:
                                                              colors
                                                                  .surfaceCard,
                                                          backgroundImage:
                                                              (coverUrl !=
                                                                          null &&
                                                                      coverUrl
                                                                          .isNotEmpty)
                                                                  ? NetworkImage(
                                                                      coverUrl)
                                                                  : null,
                                                          child: (coverUrl ==
                                                                      null ||
                                                                  coverUrl
                                                                      .isEmpty)
                                                              ? Icon(
                                                                  Icons
                                                                      .image_outlined,
                                                                  size: 20,
                                                                  color: colorScheme
                                                                      .primary,
                                                                )
                                                              : null,
                                                        ),
                                                        const SizedBox(height: 8),
                                                        SizedBox(
                                                          width: 68,
                                                          child:
                                                              LinearProgressIndicator(
                                                            value:
                                                                progressRatio,
                                                            minHeight: 4,
                                                            backgroundColor:
                                                                colorScheme
                                                                    .surfaceContainerHighest,
                                                            color: colorScheme
                                                                .primary,
                                                          ),
                                                        ),
                                                        const SizedBox(height: 4),
                                                        Text(
                                                          title,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            color: colors
                                                                .textMuted,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}