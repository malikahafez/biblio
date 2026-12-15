import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/issue_row_card.dart';
import '../../widgets/page_top_bar.dart';
import '../../widgets/reading_progress_ring.dart';
import '../../widgets/segmented_tab_strip.dart';

class SerialIssueItem {
  final int issueNumber;
  final String title;
  final double progress; // 0.0 to 1.0
  final bool isCompleted;
  final bool isAvailable;

  const SerialIssueItem({
    required this.issueNumber,
    required this.title,
    required this.progress,
    required this.isCompleted,
    this.isAvailable = true,
  });
}

class SerialDetailScreen extends StatefulWidget {
  final String bookId;
  final String title;
  final String author;
  final int releaseYear;
  final String? coverUrl;
  final double overallProgress;
  final List issues;
  final bool initialPaused;
  final TimeOfDay initialReleaseTime;
  final bool isPremiumUser;
  final bool isPaused;
  final Function(int issueNumber) onOpenIssue;
  final ValueChanged? onPauseToggled;
  final ValueChanged? onScheduleChanged;
  final VoidCallback? onAddToTbrAndPause;
  final VoidCallback? onDeleteSerial;
  final int highestDownloadedIssue;

  const SerialDetailScreen({
    super.key,
    required this.bookId,
    required this.title,
    required this.author,
    required this.releaseYear,
    this.coverUrl,
    required this.overallProgress,
    this.issues = const [],
    this.isPaused = false,
    this.initialPaused = false,
    this.initialReleaseTime = const TimeOfDay(hour: 8, minute: 0),
    this.isPremiumUser = false,
    required this.onOpenIssue,
    this.onPauseToggled,
    this.onScheduleChanged,
    this.onAddToTbrAndPause,
    this.onDeleteSerial,
    this.highestDownloadedIssue = 1,
  });

  @override
  State<SerialDetailScreen> createState() => _SerialDetailScreenState();
}

class _SerialDetailScreenState extends State<SerialDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;
  int _selectedTab = 0; // 0: Unread, 1: All Issues, 2: Settings
  int? _overrideHour;
  bool? _overridePaused;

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

  double computeSingleIssueProgress({
    required SerialProgressModel? progressModel,
    required int issueNumber,
    required int currentIssue,
    double estimatedMaxExtentPerIssue = 1800.0,
  }) {
    if (progressModel == null || issueNumber <= 0) return 0.0;

    final safeTotal = progressModel.totalIssues > 0
        ? progressModel.totalIssues
        : 1;
    final completedByBookProgress =
        (progressModel.progress * safeTotal) >= issueNumber.toDouble();

    final isCompleted =
        progressModel.completedIssues.contains(issueNumber) ||
        issueNumber < currentIssue ||
        completedByBookProgress;

    if (isCompleted) return 1.0;

    if (issueNumber == currentIssue) {
      final rawIssueFraction =
          (progressModel.progress * safeTotal) - (issueNumber - 1);
      if (rawIssueFraction > 0) {
        return rawIssueFraction.clamp(0.0, 0.99);
      }

      final savedOffset =
          progressModel.issueScrollOffsets[issueNumber.toString()] ??
          progressModel.lastScrollOffset;
      if (savedOffset > 0 && estimatedMaxExtentPerIssue > 0) {
        return (savedOffset / estimatedMaxExtentPerIssue).clamp(0.0, 0.99);
      }
    }

    return 0.0;
  }

  double computeTotalSerialProgress({
    required SerialProgressModel? progressModel,
    required int totalIssues,
    double estimatedMaxExtentPerIssue = 1800.0,
  }) {
    if (progressModel == null) return 0.0;
    final safeTotal = totalIssues > 0 ? totalIssues : progressModel.totalIssues;
    if (safeTotal <= 0) return progressModel.progress.clamp(0.0, 1.0);

    if (progressModel.completedIssues.isNotEmpty) {
      double totalUnits = 0.0;
      for (int issue = 1; issue <= safeTotal; issue++) {
        totalUnits += computeSingleIssueProgress(
          progressModel: progressModel,
          issueNumber: issue,
          currentIssue: progressModel.currentIssue,
          estimatedMaxExtentPerIssue: estimatedMaxExtentPerIssue,
        );
      }
      final computed = (totalUnits / safeTotal).clamp(0.0, 1.0);
      return computed > 0 ? computed : progressModel.progress.clamp(0.0, 1.0);
    }

    return progressModel.progress.clamp(0.0, 1.0);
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

  Future _pickReleaseSchedule({
    required AuthFirestoreService authService,
    required String uid,
    required bool effectivePremium,
    required TimeOfDay currentReleaseTime,
  }) async {
    if (!effectivePremium) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Custom release schedules are a Premium feature.'),
        ),
      );
      return;
    }

    final picked = await showTimePicker(
      context: context,
      initialTime: currentReleaseTime,
    );
    if (picked != null) {
      setState(() => _overrideHour = picked.hour);
      if (uid.isNotEmpty) {
        await authService.updateSerialSchedule(
          uid: uid,
          bookId: widget.bookId,
          preferredDeliveryHour: picked.hour,
        );
      }
      widget.onScheduleChanged?.call(picked);
    }
  }

  void _confirmDeleteSerial({
    required AuthFirestoreService authService,
    required String uid,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Serial?'),
        content: const Text(
          'This removes the serial from your account, along with your reading progress and downloaded issues.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (uid.isNotEmpty) {
                await authService.deleteSerialSubscription(
                  uid: uid,
                  bookId: widget.bookId,
                );
              }
              widget.onDeleteSerial?.call();
            },
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamUserProfile(uid),
      builder: (context, userSnap) {
        final dbUser = userSnap.data as AppUser?;
        final effectivePremium =
            (dbUser?.subscriptionStatus == 'premium') || widget.isPremiumUser;

        return StreamBuilder(
          stream: authService.streamBookDetail(widget.bookId),
          builder: (context, bookSnap) {
            final dbBook = bookSnap.data as BookModel?;
            final resolvedTitle = (dbBook?.title.isNotEmpty ?? false)
                ? dbBook!.title
                : widget.title;
            final resolvedAuthor = (dbBook?.author.isNotEmpty ?? false)
                ? dbBook!.author
                : widget.author;
            final resolvedYear = (dbBook != null && dbBook.releaseYear > 0)
                ? dbBook.releaseYear
                : widget.releaseYear;
            final resolvedCoverUrl =
                (dbBook?.coverUrl != null && dbBook!.coverUrl!.isNotEmpty)
                ? dbBook.coverUrl
                : widget.coverUrl;
            final totalIssuesCount = (dbBook != null && dbBook.totalIssues > 0)
                ? dbBook.totalIssues
                : (widget.issues.isNotEmpty ? widget.issues.length : 1);

            return StreamBuilder(
              stream: uid.isNotEmpty
                  ? authService.streamSingleSerialProgress(uid, widget.bookId)
                  : const Stream.empty(),
              builder: (context, progSnap) {
                final dbProg = progSnap.data as SerialProgressModel?;
                final currentIssueNum = dbProg?.currentIssue ?? 1;
                final unlockedCount =
                    dbProg?.unlockedIssuesCount ??
                    (widget.highestDownloadedIssue > 1
                        ? widget.highestDownloadedIssue
                        : 1);
                final resolvedProgress =
                    dbProg?.progress ?? widget.overallProgress;
                final pausedInDb = dbProg != null
                    ? (dbProg.isPaused || dbProg.status == 'paused')
                    : (widget.isPaused || widget.initialPaused);
                final effectivePaused = _overridePaused ?? pausedInDb;
                final hourInDb =
                    dbProg?.preferredDeliveryHour ??
                    widget.initialReleaseTime.hour;
                final effectiveHour = _overrideHour ?? hourInDb;
                final releaseTime = TimeOfDay(hour: effectiveHour, minute: 0);
                final totalProgressValue = computeTotalSerialProgress(
                  progressModel: dbProg,
                  totalIssues: totalIssuesCount,
                );
                return StreamBuilder(
                  stream: authService.streamBookIssuesDetails(widget.bookId),
                  builder: (context, issuesSnap) {
                    final dbIssues = (issuesSnap.data as List?) ?? const [];
                    final List resolvedIssues;

                    if (dbIssues.isNotEmpty) {
                      resolvedIssues = dbIssues.map((item) {
                        final issue = item as SerialIssueModel;
                        final isDone =
                            issue.issueNumber < currentIssueNum ||
                            resolvedProgress >= 1.0;
                        final isCurrent = issue.issueNumber == currentIssueNum;
                        final itemProgress = isDone
                            ? 1.0
                            : (isCurrent ? resolvedProgress : 0.0);
                        return SerialIssueItem(
                          issueNumber: issue.issueNumber,
                          title: issue.title,
                          progress: itemProgress,
                          isCompleted: isDone,
                          isAvailable: issue.issueNumber <= unlockedCount,
                        );
                      }).toList();
                    } else if (widget.issues.isNotEmpty) {
                      resolvedIssues = widget.issues;
                    } else {
                      resolvedIssues = List.generate(totalIssuesCount, (idx) {
                        final num = idx + 1;
                        final isDone =
                            num < currentIssueNum || resolvedProgress >= 1.0;
                        return SerialIssueItem(
                          issueNumber: num,
                          title: 'Issue $num',
                          progress: isDone
                              ? 1.0
                              : (num == currentIssueNum
                                    ? resolvedProgress
                                    : 0.0),
                          isCompleted: isDone,
                          isAvailable: num <= unlockedCount,
                        );
                      });
                    }

                    final unreadIssues = resolvedIssues
                        .where((raw) => !(raw as SerialIssueItem).isCompleted)
                        .toList();

                    return Scaffold(
                      body: SafeArea(
                        child: Column(
                          children: [
                            AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeInOut,
                              child: _showChrome
                                  ? const PageTopBar(showBackButton: true)
                                  : const SizedBox.shrink(),
                            ),
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final width = constraints.maxWidth;
                                  final height = constraints.maxHeight;

                                  final isCompactPhone = width < 380;
                                  final isTablet = width >= 600 && width < 800;
                                  final isWide = width >= 800;
                                  final isShortViewport = height < 520;

                                  final horizontalPadding = isWide
                                      ? 36.0
                                      : isTablet
                                      ? 32.0
                                      : isCompactPhone
                                      ? 16.0
                                      : 22.0;
                                  final verticalPadding =
                                      isShortViewport || isCompactPhone
                                      ? 12.0
                                      : 18.0;

                                  final coverWidth = isCompactPhone
                                      ? 104.0
                                      : isShortViewport
                                      ? 114.0
                                      : isWide
                                      ? 156.0
                                      : 130.0;
                                  final coverHeight = (coverWidth * 1.35)
                                      .roundToDouble();
                                  final ringSize =
                                      isCompactPhone || isShortViewport
                                      ? 88.0
                                      : 112.0;
                                  final ringStroke =
                                      isCompactPhone || isShortViewport
                                      ? 8.0
                                      : 10.0;
                                  final titleFontSize = isCompactPhone
                                      ? 19.0
                                      : isShortViewport
                                      ? 20.0
                                      : isWide
                                      ? 24.0
                                      : 22.0;

                                  final bookHeaderSection = Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(
                                          width: coverWidth,
                                          height: coverHeight,
                                          color: colors.surfaceCard,
                                          child:
                                              (resolvedCoverUrl != null &&
                                                  resolvedCoverUrl.isNotEmpty)
                                              ? Image.network(
                                                  resolvedCoverUrl,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, _, _) =>
                                                      Icon(
                                                        Icons.menu_book_rounded,
                                                        size: 38,
                                                        color: colors.textMuted,
                                                      ),
                                                )
                                              : Icon(
                                                  Icons.menu_book_rounded,
                                                  size: 38,
                                                  color: colors.textMuted,
                                                ),
                                        ),
                                      ),
                                      SizedBox(width: isCompactPhone ? 14 : 18),
                                      Expanded(
                                        child: Column(
                                          children: [
                                            Text(
                                              resolvedTitle,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: titleFontSize,
                                                fontWeight: FontWeight.bold,
                                                color: colorScheme.primary,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              resolvedAuthor,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: colorScheme.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '$resolvedYear',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colors.textMuted,
                                              ),
                                            ),
                                            SizedBox(
                                              height: isShortViewport ? 10 : 14,
                                            ),
                                            ReadingProgressRing(
                                              progress: totalProgressValue,
                                              size: ringSize,
                                              strokeWidth: ringStroke,
                                              showReadCaption: true,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );

                                  final settingsTabContent = Column(
                                    children: [
                                      Container(
                                        decoration: BoxDecoration(
                                          color: colors.surfaceCard,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            ListTile(
                                              leading: Icon(
                                                Icons.calendar_today_outlined,
                                                color: colorScheme.onSurface,
                                              ),
                                              title: const Text(
                                                'Schedule issue release',
                                              ),
                                              subtitle: Text(
                                                releaseTime.format(context),
                                                style: TextStyle(
                                                  color: colors.textMuted,
                                                ),
                                              ),
                                              trailing: Icon(
                                                Icons.chevron_right,
                                                color: colors.textMuted,
                                              ),
                                              onTap: () => _pickReleaseSchedule(
                                                authService: authService,
                                                uid: uid,
                                                effectivePremium:
                                                    effectivePremium,
                                                currentReleaseTime: releaseTime,
                                              ),
                                            ),
                                            Divider(
                                              height: 1,
                                              color: colorScheme.outlineVariant,
                                            ),
                                            SwitchListTile(
                                              secondary: Icon(
                                                Icons.pause_circle_outline,
                                                color: colorScheme.onSurface,
                                              ),
                                              title: const Text('Pause serial'),
                                              value: effectivePaused,
                                              activeThumbColor:
                                                  colorScheme.primary,
                                              onChanged: (val) async {
                                                setState(
                                                  () => _overridePaused = val,
                                                );
                                                if (uid.isNotEmpty) {
                                                  await authService
                                                      .updateSerialPauseState(
                                                        uid: uid,
                                                        bookId: widget.bookId,
                                                        paused: val,
                                                      );
                                                }
                                                widget.onPauseToggled?.call(
                                                  val,
                                                );
                                              },
                                            ),
                                            Divider(
                                              height: 1,
                                              color: colorScheme.outlineVariant,
                                            ),
                                            ListTile(
                                              leading: Icon(
                                                Icons.bookmark_border,
                                                color: colorScheme.onSurface,
                                              ),
                                              title: const Text(
                                                'Add to TBR & pause',
                                              ),
                                              onTap: () async {
                                                setState(
                                                  () => _overridePaused = true,
                                                );
                                                if (uid.isNotEmpty) {
                                                  await authService
                                                      .addToTbrAndPauseSerial(
                                                        uid: uid,
                                                        bookId: widget.bookId,
                                                        bookTitle:
                                                            resolvedTitle,
                                                      );
                                                }
                                                widget.onAddToTbrAndPause
                                                    ?.call();
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(
                                        height: isShortViewport ? 20 : 32,
                                      ),
                                      SizedBox(
                                        height: 44,
                                        child: ElevatedButton(
                                          onPressed: () => _confirmDeleteSerial(
                                            authService: authService,
                                            uid: uid,
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                Colors.red.shade700,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 28,
                                            ),
                                          ),
                                          child: const Text(
                                            'Delete Serial',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );

                                  double _resolveIssueProgress({
                                    required SerialIssueItem issue,
                                    required SerialProgressModel? dbProg,
                                    required int totalIssues,
                                  }) {
                                    final isCompleted =
                                        (dbProg?.completedIssues.contains(
                                              issue.issueNumber,
                                            ) ??
                                            false) ||
                                        issue.isCompleted;
                                    if (isCompleted) return 1.0;

                                    final currentIssue =
                                        dbProg?.currentIssue ?? 1;
                                    final fromHelper =
                                        computeSingleIssueProgress(
                                          progressModel: dbProg,
                                          issueNumber: issue.issueNumber,
                                          currentIssue: currentIssue,
                                        );

                                    if (fromHelper > 0) {
                                      return fromHelper.clamp(0.0, 1.0);
                                    }

                                    if (dbProg != null &&
                                        issue.issueNumber ==
                                            dbProg.currentIssue) {
                                      final safeTotal = totalIssues > 0
                                          ? totalIssues
                                          : (dbProg.totalIssues > 0
                                                ? dbProg.totalIssues
                                                : 1);
                                      final derived =
                                          ((dbProg.progress * safeTotal) -
                                                  (issue.issueNumber - 1))
                                              .clamp(0.0, 1.0);
                                      if (derived > 0) return derived;
                                    }

                                    return issue.progress.clamp(0.0, 1.0);
                                  }

                                  Widget _buildIssueRow({
                                    required SerialIssueItem issue,
                                    required SerialProgressModel? dbProg,
                                    required int totalIssues,
                                    required bool effectivePremium,
                                    required bool requireAvailableToOpen,
                                  }) {
                                    final effectiveProgress =
                                        _resolveIssueProgress(
                                          issue: issue,
                                          dbProg: dbProg,
                                          totalIssues: totalIssues,
                                        );
                                    final canOpen =
                                        !requireAvailableToOpen ||
                                        issue.isAvailable ||
                                        effectivePremium;

                                    return IssueRowCard(
                                      issueNumber: issue.issueNumber,
                                      title: issue.title,
                                      progress: effectiveProgress,
                                      isLocked:
                                          !issue.isAvailable &&
                                          !effectivePremium,
                                      onTap: canOpen
                                          ? () => widget.onOpenIssue(
                                              issue.issueNumber,
                                            )
                                          : null,
                                    );
                                  }

                                  Widget buildTabBody() {
                                    final totalIssues =
                                        dbProg?.totalIssues ??
                                        (resolvedIssues.length >
                                                unreadIssues.length
                                            ? resolvedIssues.length
                                            : unreadIssues.length);

                                    if (_selectedTab == 0) {
                                      if (unreadIssues.isEmpty) {
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 28,
                                          ),
                                          child: Center(
                                            child: Text(
                                              'All available issues are read.',
                                              style: TextStyle(
                                                fontSize: 14,
                                                color: colors.textMuted,
                                              ),
                                            ),
                                          ),
                                        );
                                      }

                                      return Column(
                                        children: unreadIssues
                                            .map(
                                              (raw) => _buildIssueRow(
                                                issue: raw as SerialIssueItem,
                                                dbProg: dbProg,
                                                totalIssues: totalIssues,
                                                effectivePremium:
                                                    effectivePremium,
                                                requireAvailableToOpen: true,
                                              ),
                                            )
                                            .toList(),
                                      );
                                    } else if (_selectedTab == 1) {
                                      return Column(
                                        children: resolvedIssues
                                            .map(
                                              (raw) => _buildIssueRow(
                                                issue: raw as SerialIssueItem,
                                                dbProg: dbProg,
                                                totalIssues: totalIssues,
                                                effectivePremium:
                                                    effectivePremium,
                                                requireAvailableToOpen: false,
                                              ),
                                            )
                                            .toList(),
                                      );
                                    } else {
                                      return settingsTabContent;
                                    }
                                  }

                                  return SingleChildScrollView(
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
                                                    flex: 4,
                                                    child: bookHeaderSection,
                                                  ),
                                                  const SizedBox(width: 32),
                                                  Expanded(
                                                    flex: 6,
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                        SegmentedTabStrip(
                                                          tabs: const [
                                                            'Unread',
                                                            'All Issues',
                                                            'Settings',
                                                          ],
                                                          selectedIndex:
                                                              _selectedTab,
                                                          onChanged: (idx) =>
                                                              setState(
                                                                () =>
                                                                    _selectedTab =
                                                                        idx,
                                                              ),
                                                        ),
                                                        const SizedBox(
                                                          height: 16,
                                                        ),
                                                        buildTabBody(),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            )
                                          : ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 680,
                                              ),
                                              child: Column(
                                                children: [
                                                  bookHeaderSection,
                                                  const SizedBox(height: 14),
                                                  Divider(
                                                    color: colorScheme
                                                        .outlineVariant,
                                                  ),
                                                  const SizedBox(height: 10),
                                                  SegmentedTabStrip(
                                                    tabs: const [
                                                      'Unread',
                                                      'All Issues',
                                                      'Settings',
                                                    ],
                                                    selectedIndex: _selectedTab,
                                                    onChanged: (idx) =>
                                                        setState(
                                                          () => _selectedTab =
                                                              idx,
                                                        ),
                                                  ),
                                                  const SizedBox(height: 16),
                                                  buildTabBody(),
                                                ],
                                              ),
                                            ),
                                    ),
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
              },
            );
          },
        );
      },
    );
  }
}
