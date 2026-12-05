import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';

class ReadingModeScreen extends StatefulWidget {
  final String? bookId;
  final String bookTitle;
  final int currentIssue;
  final int totalIssues;
  final String issueContent;
  final bool hasNextIssueAvailable;
  final bool isPremiumUser;
  final bool isPaused;
  final int intervalHours;
  final int preferredDeliveryHour;
  final Function(int targetIssue) onNavigateToIssue;
  final ValueChanged? onTogglePause;
  final Future Function(int intervalHours, int preferredHour)?
      onSaveCustomSchedule;
  final Future Function()? onDeleteSerial;

  const ReadingModeScreen({
    super.key,
    this.bookId,
    required this.bookTitle,
    required this.currentIssue,
    required this.totalIssues,
    this.issueContent = '',
    this.hasNextIssueAvailable = false,
    this.isPremiumUser = false,
    this.isPaused = false,
    this.intervalHours = 24,
    this.preferredDeliveryHour = 9,
    required this.onNavigateToIssue,
    this.onTogglePause,
    this.onSaveCustomSchedule,
    this.onDeleteSerial,
  });

  @override
  State<ReadingModeScreen> createState() => _ReadingModeScreenState();
}

class _ReadingModeScreenState extends State<ReadingModeScreen> {
  final ScrollController _scrollController = ScrollController();
  double _scrollProgress = 0.0;
  double? _overrideFontSize;
  double? _overrideLineHeight;
  double? _overrideHorizontalMargin;
  String? _overrideFontFamily;
  String? _overrideReaderTheme;
  late int _activeIssueNumber = widget.currentIssue;
  int? _lastSyncedIssue;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateScrollProgress);
  }

  @override
  void didUpdateWidget(covariant ReadingModeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIssue != oldWidget.currentIssue) {
      _activeIssueNumber = widget.currentIssue;
      _scrollProgress = 0.0;
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateScrollProgress);
    _scrollController.dispose();
    super.dispose();
  }

  void _updateScrollProgress() {
    if (!_scrollController.hasClients) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent <= 0) {
      if (_scrollProgress != 1.0) {
        setState(() => _scrollProgress = 1.0);
      }
      return;
    }
    final nextProgress = (_scrollController.offset / maxExtent).clamp(0.0, 1.0);
    if ((nextProgress - _scrollProgress).abs() > 0.01) {
      setState(() => _scrollProgress = nextProgress);
    }
  }

  void _syncProgressIfNeeded({
    required AuthFirestoreService authService,
    required String uid,
    required String? resolvedBookId,
    required int issueNumber,
    required int totalIssues,
  }) {
    if (uid.isEmpty || resolvedBookId == null || resolvedBookId.isEmpty) {
      return;
    }
    if (_lastSyncedIssue == issueNumber) return;
    _lastSyncedIssue = issueNumber;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      authService.updateIssueReadingProgress(
        uid: uid,
        bookId: resolvedBookId,
        currentIssue: issueNumber,
        totalIssues: totalIssues,
      );
    });
  }

  void _openReaderSettingsSheet({
    required AuthFirestoreService authService,
    required String uid,
    required String? resolvedBookId,
    required bool effectivePremium,
    required String currentTheme,
    required String currentFontFamily,
    required double currentFontSize,
    required double currentLineHeight,
    required double currentHorizontalMargin,
  }) {
    String sheetTheme = currentTheme;
    String sheetFontFamily = currentFontFamily;
    double sheetFontSize = currentFontSize;
    double sheetLineHeight = currentLineHeight;
    double sheetMargin = currentHorizontalMargin;

    Future persistPrefs() async {
      if (uid.isEmpty) return;
      await authService.saveReaderPreferences(
        uid: uid,
        theme: sheetTheme,
        fontFamily: sheetFontFamily,
        fontSize: sheetFontSize,
        lineHeight: sheetLineHeight,
        horizontalMargin: sheetMargin,
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetContext, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reader Settings',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  const Text('Theme'),
                  const SizedBox(height: 8),
                  SegmentedButton(
                    segments: const [
                      ButtonSegment(value: 'default', label: Text('Default')),
                      ButtonSegment(value: 'sepia', label: Text('Sepia')),
                      ButtonSegment(value: 'dark', label: Text('Dark')),
                    ],
                    selected: {sheetTheme},
                    onSelectionChanged: (val) {
                      final next = val.first.toString();
                      setModalState(() => sheetTheme = next);
                      setState(() => _overrideReaderTheme = next);
                      persistPrefs();
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text('Font Style'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final font in ['Sans', 'Serif', 'Monospace'])
                        ChoiceChip(
                          label: Text(font),
                          selected: sheetFontFamily == font,
                          onSelected: (_) {
                            setModalState(() => sheetFontFamily = font);
                            setState(() => _overrideFontFamily = font);
                            persistPrefs();
                          },
                        ),
                      if (effectivePremium)
                        ActionChip(
                          avatar: const Icon(
                            Icons.font_download_outlined,
                            size: 16,
                          ),
                          label: const Text('Custom Font'),
                          onPressed: () {
                            setModalState(
                              () => sheetFontFamily = 'CustomFont',
                            );
                            setState(() => _overrideFontFamily = 'CustomFont');
                            persistPrefs();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Font Size (${sheetFontSize.round()} pt)'),
                  Slider(
                    value: sheetFontSize,
                    min: 13,
                    max: 26,
                    onChanged: (v) {
                      setModalState(() => sheetFontSize = v);
                      setState(() => _overrideFontSize = v);
                    },
                    onChangeEnd: (_) => persistPrefs(),
                  ),
                  Text('Line Height (${sheetLineHeight.toStringAsFixed(1)})'),
                  Slider(
                    value: sheetLineHeight,
                    min: 1.1,
                    max: 2.2,
                    onChanged: (v) {
                      setModalState(() => sheetLineHeight = v);
                      setState(() => _overrideLineHeight = v);
                    },
                    onChangeEnd: (_) => persistPrefs(),
                  ),
                  Text('Margin Width (${sheetMargin.round()} px)'),
                  Slider(
                    value: sheetMargin,
                    min: 14,
                    max: 48,
                    onChanged: (v) {
                      setModalState(() => sheetMargin = v);
                      setState(() => _overrideHorizontalMargin = v);
                    },
                    onChangeEnd: (_) => persistPrefs(),
                  ),
                  if (effectivePremium) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Select text in the issue to highlight.',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.highlight_alt),
                          label: const Text('Highlight'),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () => _showAddNoteDialog(
                            context: context,
                            authService: authService,
                            uid: uid,
                            resolvedBookId: resolvedBookId,
                          ),
                          icon: const Icon(Icons.note_add_outlined),
                          label: const Text('Add Note'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAddNoteDialog({
    required BuildContext context,
    required AuthFirestoreService authService,
    required String uid,
    required String? resolvedBookId,
  }) {
    final noteController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Note — Issue $_activeIssueNumber'),
        content: TextField(
          controller: noteController,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Write your note...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final text = noteController.text.trim();
              if (text.isNotEmpty &&
                  uid.isNotEmpty &&
                  resolvedBookId != null &&
                  resolvedBookId.isNotEmpty) {
                await authService.addIssueNote(
                  uid: uid,
                  bookId: resolvedBookId,
                  issueNumber: _activeIssueNumber,
                  text: text,
                );
              }
              if (ctx.mounted) {
                Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _goToIssue(int targetIssue) {
    setState(() {
      _activeIssueNumber = targetIssue;
      _scrollProgress = 0.0;
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    widget.onNavigateToIssue(targetIssue);
  }

  void _handleNextIssue({
    required int totalIssues,
    required bool hasNextAvailable,
    required bool effectivePremium,
  }) {
    if (_activeIssueNumber >= totalIssues) return;
    final nextNum = _activeIssueNumber + 1;
    if (hasNextAvailable || effectivePremium) {
      _goToIssue(nextNum);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Next issue unlocks tomorrow. Upgrade to Premium to read ahead.',
          ),
        ),
      );
    }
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
          stream: authService.streamReaderPreferences(uid),
          builder: (context, prefsSnap) {
            final prefs = (prefsSnap.data as Map?) ?? const {};

            final readerTheme = _overrideReaderTheme ??
                (prefs['theme'] as String?) ??
                _readerThemeDefault;
            final fontFamily = _overrideFontFamily ??
                (prefs['fontFamily'] as String?) ??
                'Sans';
            final fontSize = _overrideFontSize ??
                (prefs['fontSize'] as num?)?.toDouble() ??
                16.0;
            final lineHeight = _overrideLineHeight ??
                (prefs['lineHeight'] as num?)?.toDouble() ??
                1.5;
            final horizontalMargin = _overrideHorizontalMargin ??
                (prefs['horizontalMargin'] as num?)?.toDouble() ??
                28.0;

            return StreamBuilder(
              stream: authService.streamBooks(),
              builder: (context, booksSnap) {
                final allBooks = (booksSnap.data as List?) ?? const [];
                BookModel? matchedBook;

                if (widget.bookId != null && widget.bookId!.isNotEmpty) {
                  final byId = allBooks
                      .where((b) => (b as BookModel).id == widget.bookId)
                      .toList();
                  if (byId.isNotEmpty) matchedBook = byId.first as BookModel;
                }
                if (matchedBook == null && widget.bookTitle.isNotEmpty) {
                  final byTitle = allBooks
                      .where(
                        (b) =>
                            (b as BookModel).title.toLowerCase() ==
                            widget.bookTitle.toLowerCase(),
                      )
                      .toList();
                  if (byTitle.isNotEmpty) {
                    matchedBook = byTitle.first as BookModel;
                  }
                }

                final resolvedBookId = matchedBook?.id ?? widget.bookId;
                final resolvedBookTitle = (matchedBook?.title.isNotEmpty ?? false)
                    ? matchedBook!.title
                    : widget.bookTitle;
                final resolvedTotalIssues = (matchedBook != null &&
                        matchedBook.totalIssues > 0)
                    ? matchedBook.totalIssues
                    : widget.totalIssues;

                return StreamBuilder(
                  stream: (uid.isNotEmpty &&
                          resolvedBookId != null &&
                          resolvedBookId.isNotEmpty)
                      ? authService.streamSingleSerialProgress(
                          uid,
                          resolvedBookId,
                        )
                      : const Stream.empty(),
                  builder: (context, progSnap) {
                    final dbProg = progSnap.data as SerialProgressModel?;
                    final unlockedCount = dbProg?.unlockedIssuesCount ?? 1;
                    final hasNextAvailable = widget.hasNextIssueAvailable ||
                        (_activeIssueNumber < unlockedCount);

                    _syncProgressIfNeeded(
                      authService: authService,
                      uid: uid,
                      resolvedBookId: resolvedBookId,
                      issueNumber: _activeIssueNumber,
                      totalIssues: resolvedTotalIssues,
                    );

                    return StreamBuilder(
                      stream: (resolvedBookId != null &&
                              resolvedBookId.isNotEmpty)
                          ? authService.streamBookIssueContent(
                              resolvedBookId,
                              _activeIssueNumber,
                            )
                          : const Stream.empty(),
                      builder: (context, issueSnap) {
                        final dbIssue = issueSnap.data as SerialIssueModel?;
                        final resolvedContent =
                            (dbIssue?.content.isNotEmpty ?? false)
                                ? dbIssue!.content
                                : (widget.issueContent.isNotEmpty
                                    ? widget.issueContent
                                    : 'Loading issue content...');

                        final Color bgColor = switch (readerTheme) {
                          'sepia' => const Color(0xFFF6EFE0),
                          'dark' => const Color(0xFF121417),
                          _ => colorScheme.surface,
                        };
                        final Color textColor = switch (readerTheme) {
                          'sepia' => const Color(0xFF3B2F20),
                          'dark' => const Color(0xFFE4E7EB),
                          _ => colorScheme.onSurface,
                        };
                        final String? resolvedFontFamily = switch (fontFamily) {
                          'Serif' => 'serif',
                          'Monospace' => 'monospace',
                          'CustomFont' => 'CustomFont',
                          _ => null,
                        };

                        final canGoPrev = _activeIssueNumber > 1;
                        final canGoNext =
                            _activeIssueNumber < resolvedTotalIssues &&
                                (hasNextAvailable || effectivePremium);

                        return Scaffold(
                          backgroundColor: bgColor,
                          body: SafeArea(
                            child: Column(
                              children: [
                                Container(
                                  height: 58,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  color: colors.topBarBackground,
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      IconButton(
                                        icon: Icon(
                                          Icons.arrow_back_ios_new,
                                          size: 20,
                                          color: colorScheme.onSurface,
                                        ),
                                        onPressed: () =>
                                            Navigator.of(context).maybePop(),
                                      ),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              resolvedBookTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: colorScheme.onSurface,
                                              ),
                                            ),
                                            Text(
                                              'issue $_activeIssueNumber/$resolvedTotalIssues',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(
                                          Icons.settings_outlined,
                                          size: 24,
                                          color: colorScheme.onSurface,
                                        ),
                                        onPressed: () =>
                                            _openReaderSettingsSheet(
                                          authService: authService,
                                          uid: uid,
                                          resolvedBookId: resolvedBookId,
                                          effectivePremium: effectivePremium,
                                          currentTheme: readerTheme,
                                          currentFontFamily: fontFamily,
                                          currentFontSize: fontSize,
                                          currentLineHeight: lineHeight,
                                          currentHorizontalMargin:
                                              horizontalMargin,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: SingleChildScrollView(
                                    controller: _scrollController,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: horizontalMargin,
                                      vertical: 24,
                                    ),
                                    child: SelectableText(
                                      resolvedContent,
                                      style: TextStyle(
                                        fontFamily: resolvedFontFamily,
                                        fontSize: fontSize,
                                        height: lineHeight,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      TextButton.icon(
                                        onPressed: canGoPrev
                                            ? () => _goToIssue(
                                                  _activeIssueNumber - 1,
                                                )
                                            : null,
                                        icon: const Icon(
                                          Icons.chevron_left,
                                          size: 18,
                                        ),
                                        label: const Text('prev issue'),
                                        style: TextButton.styleFrom(
                                          foregroundColor: colors.textMuted,
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: _activeIssueNumber <
                                                resolvedTotalIssues
                                            ? () => _handleNextIssue(
                                                  totalIssues:
                                                      resolvedTotalIssues,
                                                  hasNextAvailable:
                                                      hasNextAvailable,
                                                  effectivePremium:
                                                      effectivePremium,
                                                )
                                            : null,
                                        icon: Icon(
                                          (!hasNextAvailable &&
                                                  !effectivePremium &&
                                                  _activeIssueNumber <
                                                      resolvedTotalIssues)
                                              ? Icons.lock_outline
                                              : Icons.chevron_right,
                                          size: 18,
                                        ),
                                        iconAlignment: IconAlignment.end,
                                        label: const Text('next issue'),
                                        style: TextButton.styleFrom(
                                          foregroundColor: colors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(24, 0, 24, 14),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: LinearProgressIndicator(
                                      value: _scrollProgress,
                                      minHeight: 5,
                                      backgroundColor:
                                          colorScheme.surfaceContainerHighest,
                                      valueColor: AlwaysStoppedAnimation(
                                        colorScheme.onSurface,
                                      ),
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
      },
    );
  }

  static const String _readerThemeDefault = 'default';
}