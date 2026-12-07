import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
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
  static const String _readerThemeDefault = 'default';

  final ScrollController _scrollController = ScrollController();
  double _scrollProgress = 0.0;
  bool _showChrome = true;

  double? _overrideFontSize;
  double? _overrideLineHeight;
  double? _overrideHorizontalMargin;
  String? _overrideFontFamily;
  String? _overrideReaderTheme;

  late int _activeIssueNumber = widget.currentIssue;
  int? _lastSyncedIssue;

  bool _streamsInitialized = false;
  late final AuthFirestoreService _authService;
  late final String _uid;
  late final Stream _userProfileStream;
  late final Stream _readerPrefsStream;
  late final Stream _booksStream;

  String? _trackedProgressBookId;
  Stream? _singleProgressStream;

  String? _trackedContentBookId;
  int? _trackedContentIssue;
  Stream? _issueContentStream;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateScrollProgress);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_streamsInitialized) {
      _streamsInitialized = true;
      _authService = context.read<AuthFirestoreService>();
      _uid = _authService.currentFirebaseUser?.uid ?? '';
      _userProfileStream = _authService.streamUserProfile(_uid);
      _readerPrefsStream = _authService.streamReaderPreferences(_uid);
      _booksStream = _authService.streamBooks();
    }
  }

  @override
  void didUpdateWidget(covariant ReadingModeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIssue != oldWidget.currentIssue) {
      _activeIssueNumber = widget.currentIssue;
      _scrollProgress = 0.0;
      _showChrome = true;
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateScrollProgress);
    _scrollController.dispose();
    super.dispose();
  }

  Stream _getProgressStream(String? resolvedBookId) {
    if (_uid.isEmpty || resolvedBookId == null || resolvedBookId.isEmpty) {
      return const Stream.empty();
    }
    if (_trackedProgressBookId != resolvedBookId ||
        _singleProgressStream == null) {
      _trackedProgressBookId = resolvedBookId;
      _singleProgressStream =
          _authService.streamSingleSerialProgress(_uid, resolvedBookId);
    }
    return _singleProgressStream!;
  }

  Stream _getIssueContentStream(String? resolvedBookId, int issueNumber) {
    if (resolvedBookId == null || resolvedBookId.isEmpty) {
      return const Stream.empty();
    }
    if (_trackedContentBookId != resolvedBookId ||
        _trackedContentIssue != issueNumber ||
        _issueContentStream == null) {
      _trackedContentBookId = resolvedBookId;
      _trackedContentIssue = issueNumber;
      _issueContentStream =
          _authService.streamBookIssueContent(resolvedBookId, issueNumber);
    }
    return _issueContentStream!;
  }

  void _handleExitReader(String? resolvedBookId) {
    if (context.canPop()) {
      context.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (resolvedBookId != null && resolvedBookId.isNotEmpty) {
      context.go('/serial/$resolvedBookId');
    } else {
      context.go('/read');
    }
  }

  void _updateScrollProgress() {
    if (!_scrollController.hasClients) return;

    final offset = _scrollController.offset;
    final maxExtent = _scrollController.position.maxScrollExtent;
    final direction = _scrollController.position.userScrollDirection;

    bool nextShowChrome = _showChrome;
    if (offset <= 12 || (maxExtent > 0 && offset >= maxExtent - 24)) {
      // Show controls at the very top or end of the issue
      nextShowChrome = true;
    } else if (direction == ScrollDirection.reverse && offset > 32) {
      // Hide controls while scrolling down through text
      nextShowChrome = false;
    }

    double nextProgress = _scrollProgress;
    if (maxExtent <= 0) {
      nextProgress = 1.0;
    } else {
      nextProgress = (offset / maxExtent).clamp(0.0, 1.0);
    }

    final chromeChanged = nextShowChrome != _showChrome;
    final progressChanged = (nextProgress - _scrollProgress).abs() > 0.01;

    if (chromeChanged || progressChanged) {
      setState(() {
        _showChrome = nextShowChrome;
        _scrollProgress = nextProgress;
      });
    }
  }

  void _syncProgressIfNeeded({
    required String? resolvedBookId,
    required int issueNumber,
    required int totalIssues,
  }) {
    if (_uid.isEmpty || resolvedBookId == null || resolvedBookId.isEmpty) {
      return;
    }
    if (_lastSyncedIssue == issueNumber) return;
    _lastSyncedIssue = issueNumber;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _authService.updateIssueReadingProgress(
        uid: _uid,
        bookId: resolvedBookId,
        currentIssue: issueNumber,
        totalIssues: totalIssues,
      );
    });
  }

  void _openReaderSettingsSheet({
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

    Future<void> persistPrefs() async {
      if (_uid.isEmpty) return;
      await _authService.saveReaderPreferences(
        uid: _uid,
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
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Reader Settings',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showAddNoteDialog({
    required String? resolvedBookId,
  }) async {
    final noteController = TextEditingController();
    await showDialog<void>(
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
                  _uid.isNotEmpty &&
                  resolvedBookId != null &&
                  resolvedBookId.isNotEmpty) {
                await _authService.addIssueNote(
                  uid: _uid,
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
    Future.delayed(const Duration(milliseconds: 300), noteController.dispose);
  }

  void _goToIssue(int targetIssue) {
    setState(() {
      _activeIssueNumber = targetIssue;
      _scrollProgress = 0.0;
      _showChrome = true;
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

    return StreamBuilder(
      stream: _userProfileStream,
      builder: (context, userSnap) {
        final dbUser = userSnap.data as AppUser?;
        final effectivePremium =
            (dbUser?.subscriptionStatus == 'premium') || widget.isPremiumUser;

        return StreamBuilder(
          stream: _readerPrefsStream,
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
              stream: _booksStream,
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
                final resolvedBookTitle =
                    (matchedBook?.title.isNotEmpty ?? false)
                        ? matchedBook!.title
                        : widget.bookTitle;
                final resolvedTotalIssues =
                    (matchedBook != null && matchedBook.totalIssues > 0)
                        ? matchedBook.totalIssues
                        : widget.totalIssues;

                return StreamBuilder(
                  stream: _getProgressStream(resolvedBookId),
                  builder: (context, progSnap) {
                    final dbProg = progSnap.data as SerialProgressModel?;
                    final unlockedCount = dbProg?.unlockedIssuesCount ?? 1;
                    final hasNextAvailable = widget.hasNextIssueAvailable ||
                        (_activeIssueNumber < unlockedCount);

                    _syncProgressIfNeeded(
                      resolvedBookId: resolvedBookId,
                      issueNumber: _activeIssueNumber,
                      totalIssues: resolvedTotalIssues,
                    );

                    return StreamBuilder(
                      stream: _getIssueContentStream(
                        resolvedBookId,
                        _activeIssueNumber,
                      ),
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

                        return PopScope(
                          canPop: false,
                          onPopInvokedWithResult: (didPop, _) {
                            if (didPop) return;
                            _handleExitReader(resolvedBookId);
                          },
                          child: Scaffold(
                            backgroundColor: bgColor,
                            body: SafeArea(
                              child: Column(
                                children: [
                                  AnimatedSize(
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeInOut,
                                    child: _showChrome
                                        ? Container(
                                            height: 58,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                            color: colors.topBarBackground,
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                IconButton(
                                                  icon: Icon(
                                                    Icons.arrow_back_ios_new,
                                                    size: 20,
                                                    color:
                                                        colorScheme.onSurface,
                                                  ),
                                                  onPressed: () =>
                                                      _handleExitReader(
                                                    resolvedBookId,
                                                  ),
                                                ),
                                                Expanded(
                                                  child: Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        resolvedBookTitle,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                          color: colorScheme
                                                              .onSurface,
                                                        ),
                                                      ),
                                                      Text(
                                                        'issue $_activeIssueNumber/$resolvedTotalIssues',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              colors.textMuted,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                IconButton(
                                                  icon: Icon(
                                                    Icons.settings_outlined,
                                                    size: 24,
                                                    color:
                                                        colorScheme.onSurface,
                                                  ),
                                                  onPressed: () =>
                                                      _openReaderSettingsSheet(
                                                    resolvedBookId:
                                                        resolvedBookId,
                                                    effectivePremium:
                                                        effectivePremium,
                                                    currentTheme: readerTheme,
                                                    currentFontFamily:
                                                        fontFamily,
                                                    currentFontSize: fontSize,
                                                    currentLineHeight:
                                                        lineHeight,
                                                    currentHorizontalMargin:
                                                        horizontalMargin,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.translucent,
                                      onTap: () {
                                        setState(
                                          () => _showChrome = !_showChrome,
                                        );
                                      },
                                      child: SingleChildScrollView(
                                        controller: _scrollController,
                                        padding: EdgeInsets.symmetric(
                                          horizontal: horizontalMargin,
                                          vertical: 24,
                                        ),
                                        child: SelectableText(
                                          resolvedContent,
                                          onTap: () {
                                            setState(
                                              () => _showChrome = !_showChrome,
                                            );
                                          },
                                          style: TextStyle(
                                            fontFamily: resolvedFontFamily,
                                            fontSize: fontSize,
                                            height: lineHeight,
                                            color: textColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  AnimatedSize(
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeInOut,
                                    child: _showChrome
                                        ? Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 24,
                                              vertical: 8,
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                TextButton.icon(
                                                  onPressed: canGoPrev
                                                      ? () => _goToIssue(
                                                            _activeIssueNumber -
                                                                1,
                                                          )
                                                      : null,
                                                  icon: const Icon(
                                                    Icons.chevron_left,
                                                    size: 18,
                                                  ),
                                                  label:
                                                      const Text('prev issue'),
                                                  style: TextButton.styleFrom(
                                                    foregroundColor:
                                                        colors.textMuted,
                                                  ),
                                                ),
                                                TextButton.icon(
                                                  onPressed:
                                                      _activeIssueNumber <
                                                              resolvedTotalIssues
                                                          ? () =>
                                                              _handleNextIssue(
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
                                                  iconAlignment:
                                                      IconAlignment.end,
                                                  label:
                                                      const Text('next issue'),
                                                  style: TextButton.styleFrom(
                                                    foregroundColor:
                                                        colors.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      24,
                                      _showChrome ? 0 : 8,
                                      24,
                                      14,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: _scrollProgress,
                                        minHeight: 5,
                                        backgroundColor: colorScheme
                                            .surfaceContainerHighest,
                                        valueColor: AlwaysStoppedAnimation(
                                          colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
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
}