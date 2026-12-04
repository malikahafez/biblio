import 'package:flutter/material.dart';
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
  final List<SerialIssueItem> issues;
  final bool initialPaused;
  final TimeOfDay initialReleaseTime;
  final bool isPremiumUser;
  final bool isPaused;
  final Function(int issueNumber) onOpenIssue;
  final ValueChanged<bool>? onPauseToggled;
  final ValueChanged<TimeOfDay>? onScheduleChanged;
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
    required this.issues,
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
  int _selectedTab = 0; // 0: Unread, 1: All Issues, 2: Settings
  late bool isPaused;
  late TimeOfDay _releaseTime;

  @override
  void initState() {
    super.initState();
    isPaused = widget.initialPaused;
    _releaseTime = widget.initialReleaseTime;
  }

  Future<void> _pickReleaseSchedule() async {
    if (!widget.isPremiumUser) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Custom release schedules are a Premium feature.'),
        ),
      );
      return;
    }

    final picked = await showTimePicker(
      context: context,
      initialTime: _releaseTime,
    );
    if (picked != null) {
      setState(() => _releaseTime = picked);
      widget.onScheduleChanged?.call(picked);
    }
  }

  void _confirmDeleteSerial() {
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
            onPressed: () {
              Navigator.pop(ctx);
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

    final unreadIssues =
        widget.issues.where((issue) => !issue.isCompleted).toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const PageTopBar(showBackButton: true),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 130,
                            height: 175,
                            color: colors.surfaceCard,
                            child: (widget.coverUrl != null &&
                                    widget.coverUrl!.isNotEmpty)
                                ? Image.network(
                                    widget.coverUrl!,
                                    fit: BoxFit.cover,
                                  )
                                : Icon(
                                    Icons.menu_book_rounded,
                                    size: 40,
                                    color: colors.textMuted,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                widget.title,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                widget.author,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${widget.releaseYear}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 14),
                              ReadingProgressRing(
                                progress: widget.overallProgress,
                                size: 112,
                                strokeWidth: 10,
                                showReadCaption: true,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Divider(color: colorScheme.outlineVariant),
                    const SizedBox(height: 12),
                    SegmentedTabStrip(
                      tabs: const ['Unread', 'All Issues', 'Settings'],
                      selectedIndex: _selectedTab,
                      onChanged: (idx) => setState(() => _selectedTab = idx),
                    ),
                    const SizedBox(height: 18),
                    if (_selectedTab == 0)
                      ...unreadIssues.map(
                        (issue) => IssueRowCard(
                          issueNumber: issue.issueNumber,
                          title: issue.title,
                          progress: issue.progress,
                          isLocked: !issue.isAvailable && !widget.isPremiumUser,
                          onTap: () => widget.onOpenIssue(issue.issueNumber),
                        ),
                      )
                    else if (_selectedTab == 1)
                      ...widget.issues.map(
                        (issue) => IssueRowCard(
                          issueNumber: issue.issueNumber,
                          title: issue.title,
                          progress: issue.isCompleted ? 1.0 : issue.progress,
                          isLocked: !issue.isAvailable && !widget.isPremiumUser,
                          onTap: () => widget.onOpenIssue(issue.issueNumber),
                        ),
                      )
                    else
                      Column(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              children: [
                                ListTile(
                                  leading: Icon(
                                    Icons.calendar_today_outlined,
                                    color: colorScheme.onSurface,
                                  ),
                                  title: const Text('Schedule issue release'),
                                  subtitle: Text(
                                    _releaseTime.format(context),
                                    style: TextStyle(color: colors.textMuted),
                                  ),
                                  trailing: Icon(
                                    Icons.chevron_right,
                                    color: colors.textMuted,
                                  ),
                                  onTap: _pickReleaseSchedule,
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
                                  value: isPaused,
                                  activeThumbColor: colorScheme.primary,
                                  onChanged: (val) {
                                    setState(() => isPaused = val);
                                    widget.onPauseToggled?.call(val);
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
                                  title: const Text('Add to TBR & pause'),
                                  onTap: () {
                                    setState(() => isPaused = true);
                                    widget.onAddToTbrAndPause?.call();
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 32),
                          SizedBox(
                            height: 44,
                            child: ElevatedButton(
                              onPressed: _confirmDeleteSerial,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade700,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 28,
                                ),
                              ),
                              child: const Text(
                                'Delete Serial',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ],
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