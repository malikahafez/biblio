import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/current_serial_card.dart';
import '../../widgets/notification_item_card.dart';

import 'package:go_router/go_router.dart';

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
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';
    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = screenWidth < 380
        ? screenWidth * 0.78
        : screenWidth < 600
        ? screenWidth * 0.68
        : 380.0;

    return StreamBuilder(
      stream: authService.streamUserProfile(uid),
      builder: (context, userSnap) {
        final user = userSnap.data as AppUser?;
        // final badges = user?.badgeNames ?? const [];

        return StreamBuilder(
          stream: authService.streamBooks(),
          builder: (context, booksSnap) {
            final booksList = (booksSnap.data as List?) ?? const [];
            final bookById = {
              for (final item in booksList) (item as BookModel).id: item,
            };

            return StreamBuilder(
              stream: authService.streamUserSerialProgress(uid),
              builder: (context, progressSnap) {
                final rawProgress = (progressSnap.data as List?) ?? const [];
                final progressList =
                    rawProgress
                        .map((item) => item as SerialProgressModel)
                        .toList()
                      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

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
                final String? currentCoverUrl = primaryBook?.coverUrl;
                final double? currentProgress = primaryEntry?.progress;

                int resolvedCurrentIssue = primaryEntry?.currentIssue ?? 1;
                if (resolvedCurrentIssue < 1) {
                  final totalIssues = primaryBook?.totalIssues ?? 0;
                  final pct = (currentProgress ?? 0.0).clamp(0.0, 1.0);
                  resolvedCurrentIssue = totalIssues > 0
                      ? ((pct * totalIssues).ceil()).clamp(1, totalIssues)
                      : 1;
                }

                final jumpBackInSerials = progressList
                    .where(
                      (p) =>
                          p.bookId != currentBookId && p.status != 'completed',
                    )
                    .toList();

                return StreamBuilder(
                  stream: authService.streamUserNotifications(uid),
                  builder: (context, notifSnap) {
                    final notifications = (notifSnap.data as List?) ?? const [];

                    return Scaffold(
                      key: _scaffoldKey,
                      endDrawer: Drawer(
                        width: drawerWidth,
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
                                              id:
                                                  (notif['id'] as String?) ??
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
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            final height = constraints.maxHeight;
                            final isCompactPhone = width < 380;
                            final isTablet = width >= 600 && width < 840;
                            final isWide = width >= 840;
                            final isShortViewport = height < 520;
                            final horizontalPadding = isWide
                                ? 40.0
                                : isTablet
                                ? 36.0
                                : isCompactPhone
                                ? 16.0
                                : 22.0;
                            final verticalPadding =
                                isShortViewport || isCompactPhone ? 12.0 : 20.0;
                            final avatarRadius =
                                isShortViewport || isCompactPhone ? 28.0 : 34.0;
                            final badgeStripHeight = (avatarRadius * 2) + 8;
                            final jumpBackItemWidth = isCompactPhone
                                ? 68.0
                                : 78.0;
                            final jumpBackStripHeight = (avatarRadius * 2) + 37;

                            void handleOpenReader() {
                              final bookId = currentBookId?.trim() ?? '';
                              if (bookId.isNotEmpty) {
                                context.push(
                                  '/reader/$bookId?issue=$resolvedCurrentIssue',
                                );
                              } else {
                                widget.onOpenExplore();
                              }
                            }

                            final primaryColumn = Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                CurrentSerialCard(
                                  bookTitle: currentBookTitle,
                                  coverUrl: currentCoverUrl,
                                  progress: (currentProgress ?? 0.0).clamp(
                                    0.0,
                                    1.0,
                                  ),
                                  onTap: handleOpenReader,
                                  onAddNewSerial: handleOpenReader,
                                ),
                                SizedBox(
                                  height: isShortViewport || isCompactPhone
                                      ? 12
                                      : 18,
                                ),
                                SizedBox(
                                  width: double.infinity,
                                  height: isShortViewport || isCompactPhone
                                      ? 46
                                      : 56,
                                  child: ElevatedButton(
                                    onPressed: widget.onOpenTbrLists,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor:
                                          colorScheme.surfaceContainerHighest,
                                      foregroundColor: colorScheme.onSurface,
                                    ),
                                    child: Text(
                                      'My TBR Lists',
                                      style: TextStyle(
                                        fontSize:
                                            isShortViewport || isCompactPhone
                                            ? 16
                                            : 20,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );

                            final activityColumn = Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Text(
                                //   'badges',
                                //   style: TextStyle(
                                //     fontSize: 15,
                                //     color: colors.textMuted,
                                //   ),
                                // ),
                                // const SizedBox(height: 10),
                                // SizedBox(
                                //   height: badgeStripHeight,
                                //   child: badges.isEmpty
                                //       ? Align(
                                //           alignment: Alignment.centerLeft,
                                //           child: Text(
                                //             'No badges earned yet',
                                //             style: TextStyle(
                                //               fontSize: 13,
                                //               color: colors.textMuted,
                                //             ),
                                //           ),
                                //         )
                                //       : ListView.separated(
                                //           scrollDirection: Axis.horizontal,
                                //           itemCount: badges.length,
                                //           separatorBuilder: (_, _) => SizedBox(
                                //             width: isCompactPhone ? 10 : 14,
                                //           ),
                                //           itemBuilder: (context, index) {
                                //             final badgeLabel = badges[index]
                                //                 .toString();
                                //             return Tooltip(
                                //               message: badgeLabel,
                                //               child: CircleAvatar(
                                //                 radius: avatarRadius,
                                //                 backgroundColor: colorScheme
                                //                     .surfaceContainerHighest,
                                //                 child: Icon(
                                //                   Icons.emoji_events_outlined,
                                //                   color: colors.textMuted,
                                //                 ),
                                //               ),
                                //             );
                                //           },
                                //         ),
                                // ),
                                SizedBox(
                                  height: isShortViewport || isCompactPhone
                                      ? 14
                                      : 22,
                                ),
                                Text(
                                  'jump back in',
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: colors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: jumpBackStripHeight,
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
                                          itemCount: jumpBackInSerials.length,
                                          separatorBuilder: (_, _) => SizedBox(
                                            width: isCompactPhone ? 12 : 16,
                                          ),
                                          itemBuilder: (context, index) {
                                            final entry =
                                                jumpBackInSerials[index];
                                            final book = bookById[entry.bookId];
                                            final coverUrl = book?.coverUrl;
                                            final title =
                                                book?.title ?? entry.bookId;
                                            final progressRatio = entry.progress
                                                .clamp(0.0, 1.0);

                                            return GestureDetector(
                                              onTap: () => widget.onOpenReader(
                                                entry.bookId,
                                              ),
                                              child: SizedBox(
                                                width: jumpBackItemWidth,
                                                child: Column(
                                                  children: [
                                                    CircleAvatar(
                                                      radius: avatarRadius,
                                                      backgroundColor:
                                                          colors.surfaceCard,
                                                      backgroundImage:
                                                          (coverUrl != null &&
                                                              coverUrl
                                                                  .isNotEmpty)
                                                          ? NetworkImage(
                                                              coverUrl,
                                                            )
                                                          : null,
                                                      child:
                                                          (coverUrl == null ||
                                                              coverUrl.isEmpty)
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
                                                      width:
                                                          jumpBackItemWidth -
                                                          10,
                                                      child: LinearProgressIndicator(
                                                        value: progressRatio,
                                                        minHeight: 4,
                                                        backgroundColor: colorScheme
                                                            .surfaceContainerHighest,
                                                        color:
                                                            colorScheme.primary,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      title,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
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
                            );

                            return Column(
                              children: [
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeInOut,
                                  child: _showChrome
                                      ? Container(
                                          height: isShortViewport ? 44 : 52,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          color: colors.topBarBackground,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              IconButton(
                                                icon: Icon(
                                                  Icons
                                                      .notifications_none_rounded,
                                                  size: 26,
                                                  color: colorScheme.onSurface,
                                                ),
                                                onPressed: () => _scaffoldKey
                                                    .currentState
                                                    ?.openEndDrawer(),
                                              ),
                                            ],
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                                Expanded(
                                  child: SingleChildScrollView(
                                    controller: _scrollController,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: horizontalPadding,
                                      vertical: verticalPadding,
                                    ),
                                    child: Center(
                                      child: isWide
                                          ? ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 1120,
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Expanded(
                                                    flex: 5,
                                                    child: primaryColumn,
                                                  ),
                                                  const SizedBox(width: 36),
                                                  Expanded(
                                                    flex: 5,
                                                    child: activityColumn,
                                                  ),
                                                ],
                                              ),
                                            )
                                          : ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 680,
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  primaryColumn,
                                                  SizedBox(
                                                    height:
                                                        isShortViewport ||
                                                            isCompactPhone
                                                        ? 14
                                                        : 22,
                                                  ),
                                                  activityColumn,
                                                ],
                                              ),
                                            ),
                                    ),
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
              },
            );
          },
        );
      },
    );
  }
}
