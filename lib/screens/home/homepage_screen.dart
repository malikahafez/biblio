import 'package:flutter/material.dart';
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

    const String? currentBookId = 'book_1';
    const String? currentBookTitle = 'Pride and Prejudice';
    const double currentProgress = 0.42;

    final badges = ['7-Day Streak', 'First Club', 'Night Owl', 'Bookworm'];
    final jumpBackInItems = [
      {'id': 'book_2', 'title': 'Moby Dick'},
      {'id': 'club_1', 'title': 'Sci-Fi Club'},
      {'id': 'book_3', 'title': 'Dracula'},
    ];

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
                  child: ListView.builder(
                    itemCount: 4,
                    itemBuilder: (context, index) {
                      return NotificationItemCard(
                        id: 'notif_$index',
                        title: 'Book Club Reply',
                        body: 'Alex replied to your discussion post',
                        isRead: index > 1,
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
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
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
              padding: const EdgeInsets.symmetric(horizontal: 12),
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
                    onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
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
                      progress: currentProgress,
                      onTap: () {
                        if (currentBookId != null) widget.onOpenReader(currentBookId);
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
                          backgroundColor: colorScheme.surfaceContainerHighest,
                          foregroundColor: colorScheme.onSurface,
                        ),
                        child: const Text(
                          'My TBR Lists',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'badges',
                      style: TextStyle(fontSize: 15, color: colors.textMuted),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: badges.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (context, index) {
                          return Tooltip(
                            message: badges[index],
                            child: CircleAvatar(
                              radius: 34,
                              backgroundColor: colorScheme.surfaceContainerHighest,
                              child: Icon(
                                Icons.emoji_events_outlined,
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
                      style: TextStyle(fontSize: 15, color: colors.textMuted),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 105,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: jumpBackInItems.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 16),
                        itemBuilder: (context, index) {
                          final item = jumpBackInItems[index];
                          return GestureDetector(
                            onTap: () => widget.onOpenReader(item['id']!),
                            child: SizedBox(
                              width: 78,
                              child: Column(
                                children: [
                                  CircleAvatar(
                                    radius: 34,
                                    backgroundColor: colors.surfaceCard,
                                    child: Icon(
                                      Icons.image_outlined,
                                      size: 20,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    height: 4,
                                    width: 68,
                                    color: colorScheme.primary,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item['title']!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textMuted,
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
  }
}