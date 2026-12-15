import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';

class _PendingProgressSync {
  final String bookId;
  final int issueNumber;
  final int totalIssues;
  final double scrollOffset;
  final double issueFraction;
  final double overallProgress;

  const _PendingProgressSync({
    required this.bookId,
    required this.issueNumber,
    required this.totalIssues,
    required this.scrollOffset,
    required this.issueFraction,
    required this.overallProgress,
  });
}

class _ReaderPageSlice {
  final int startOffset;
  final int endOffset;
  final String text;

  const _ReaderPageSlice({
    required this.startOffset,
    required this.endOffset,
    required this.text,
  });
}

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
  final ValueChanged<bool>? onTogglePause;
  final Future<void> Function(int intervalHours, int preferredHour)?
  onSaveCustomSchedule;
  final Future<void> Function()? onDeleteSerial;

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

class _ReadingModeScreenState extends State<ReadingModeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const String _readerThemeDefault = 'default';
  _PendingProgressSync? _pendingSync;
  final PageController _pageController = PageController();
  int _currentPageIndex = 0;
  int _totalPages = 1;
  double _issueProgress = 0.0;

  bool _showChrome = true;
  bool _isFinishingIssue = false;
  bool _isCompletingOnOk = false;
  bool _showConfetti = false;
  String? _restoredForKey;

  late final AnimationController _confettiController;
  Timer? _pageSaveDebounce;

  double? _overrideFontSize;
  double? _overrideLineHeight;
  double? _overrideHorizontalMargin;
  String? _overrideFontFamily;
  String? _overrideReaderTheme;

  late int _activeIssueNumber = widget.currentIssue;
  int? _lastSyncedIssue;
  int? _lastSyncedTotalIssues;

  TextSelection _currentSelection = const TextSelection.collapsed(offset: -1);
  final List<TapGestureRecognizer> _spanRecognizers = [];

  String _cachedPagesSource = '';
  int _cachedPagesBudget = -1;
  List<_ReaderPageSlice> _cachedPages = const [];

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
  String? _trackedHighlightsBookId;
  int? _trackedHighlightsIssue;
  Stream<List>? _highlightsStream;

  String? _activeBookId;
  int _activeTotalIssues = 1;

  @override
  void initState() {
    super.initState();
    _confettiController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    WidgetsBinding.instance.addObserver(this);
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
      _resetForIssue(widget.currentIssue);
    }
  }

  void _resetForIssue(int issueNumber) {
    _pageSaveDebounce?.cancel();
    _activeIssueNumber = issueNumber;
    _currentPageIndex = 0;
    _totalPages = 1;
    _issueProgress = 0.0;
    _showChrome = true;
    _isFinishingIssue = false;
    _isCompletingOnOk = false;
    _showConfetti = false;
    _restoredForKey = null;
    _currentSelection = const TextSelection.collapsed(offset: -1);
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    _pageSaveDebounce?.cancel();
    if (_uid.isNotEmpty &&
        _activeBookId != null &&
        _activeBookId!.trim().isNotEmpty &&
        !_isFinishingIssue) {
      unawaited(
        _persistPageProgressNow(
          resolvedBookId: _activeBookId,
          issueNumber: _activeIssueNumber,
          totalIssues: _activeTotalIssues,
          pageIndex: _currentPageIndex,
          totalPages: _totalPages,
          issueFraction: _issueProgress,
        ),
      );
    }
    _confettiController.dispose();
    for (final recognizer in _spanRecognizers) {
      recognizer.dispose();
    }
    _spanRecognizers.clear();
    _pageController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  int _computeCharBudget({
    required double viewportHeight,
    required double viewportWidth,
    required double horizontalMargin,
    required double fontSize,
    required double lineHeight,
  }) {
    final usableWidth = max(160.0, viewportWidth - (horizontalMargin * 2));
    final usableHeight = max(180.0, viewportHeight - 64.0);
    final linePx = max(18.0, fontSize * lineHeight);
    final linesPerPage = max(5, (usableHeight / linePx).floor());
    final charsPerLine = max(
      24,
      (usableWidth / max(7.0, fontSize * 0.54)).floor(),
    );
    return (linesPerPage * charsPerLine * 0.85).round().clamp(260, 2800);
  }

  List<_ReaderPageSlice> _getPages(String content, int charBudget) {
    if (content.isEmpty) {
      return const [
        _ReaderPageSlice(
          startOffset: 0,
          endOffset: 0,
          text: 'Loading issue content...',
        ),
      ];
    }
    if (content == _cachedPagesSource && charBudget == _cachedPagesBudget) {
      return _cachedPages;
    }

    final pages = <_ReaderPageSlice>[];
    final paragraphs = RegExp(r'[^\n]+').allMatches(content).toList();

    if (paragraphs.isEmpty) {
      pages.add(
        _ReaderPageSlice(
          startOffset: 0,
          endOffset: content.length,
          text: content,
        ),
      );
    } else {
      int? pageStart;
      int? pageEnd;
      final buffer = StringBuffer();

      void flushPage() {
        if (pageStart != null && pageEnd != null && pageEnd! > pageStart!) {
          pages.add(
            _ReaderPageSlice(
              startOffset: pageStart!,
              endOffset: pageEnd!,
              text: content.substring(pageStart!, pageEnd!),
            ),
          );
        }
        pageStart = null;
        pageEnd = null;
        buffer.clear();
      }

      for (final match in paragraphs) {
        final raw = match.group(0) ?? '';
        if (raw.trim().isEmpty) continue;

        if (raw.length > charBudget) {
          flushPage();
          int sliceStart = match.start;
          while (sliceStart < match.end) {
            final sliceEnd = min(match.end, sliceStart + charBudget);
            pages.add(
              _ReaderPageSlice(
                startOffset: sliceStart,
                endOffset: sliceEnd,
                text: content.substring(sliceStart, sliceEnd),
              ),
            );
            sliceStart = sliceEnd;
          }
          continue;
        }

        final separatorLen = buffer.isEmpty ? 0 : 2;
        if (buffer.length + separatorLen + raw.length > charBudget &&
            buffer.isNotEmpty) {
          flushPage();
        }

        pageStart ??= match.start;
        pageEnd = match.end;
        if (buffer.isNotEmpty) {
          buffer.write('\n\n');
        }
        buffer.write(raw);
      }

      flushPage();
      if (pages.isEmpty) {
        pages.add(
          _ReaderPageSlice(
            startOffset: 0,
            endOffset: content.length,
            text: content,
          ),
        );
      }
    }

    _cachedPagesSource = content;
    _cachedPagesBudget = charBudget;
    _cachedPages = pages;
    return pages;
  }

  Stream _getProgressStream(String? resolvedBookId) {
    if (_uid.isEmpty || resolvedBookId == null || resolvedBookId.isEmpty) {
      return const Stream.empty();
    }
    if (_trackedProgressBookId != resolvedBookId ||
        _singleProgressStream == null) {
      _trackedProgressBookId = resolvedBookId;
      _singleProgressStream = _authService.streamSingleSerialProgress(
        _uid,
        resolvedBookId,
      );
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
      _issueContentStream = _authService.streamBookIssueContent(
        resolvedBookId,
        issueNumber,
      );
    }
    return _issueContentStream!;
  }

  Stream<List> _getHighlightsStream(String? resolvedBookId, int issueNumber) {
    if (_uid.isEmpty || resolvedBookId == null || resolvedBookId.isEmpty) {
      return Stream.value(const []);
    }
    if (_trackedHighlightsBookId != resolvedBookId ||
        _trackedHighlightsIssue != issueNumber ||
        _highlightsStream == null) {
      _trackedHighlightsBookId = resolvedBookId;
      _trackedHighlightsIssue = issueNumber;
      _highlightsStream = _authService.streamIssueHighlights(
        uid: _uid,
        bookId: resolvedBookId,
        issueNumber: issueNumber,
      );
    }
    return _highlightsStream!;
  }

  int? _extractSavedPageIndex(
    SerialProgressModel? dbProg,
    int issueNumber,
    int totalIssues,
    int totalPages,
  ) {
    if (dbProg == null || totalPages <= 0) return null;
    if (dbProg.currentIssue != issueNumber) return null;
    final safeTotal = totalIssues > 0
        ? totalIssues
        : (dbProg.totalIssues > 0 ? dbProg.totalIssues : 1);
    final rawIssueFraction = ((dbProg.progress * safeTotal) - (issueNumber - 1))
        .clamp(0.0, 1.0);
    if (rawIssueFraction <= 0) return null;
    final idx = ((rawIssueFraction * totalPages).ceil() - 1).clamp(
      0,
      totalPages - 1,
    );
    return idx;
  }

  void _schedulePageRestore({
    required String? resolvedBookId,
    required int issueNumber,
    required int totalIssues,
    required int totalPages,
    required SerialProgressModel? dbProg,
    required bool hasContent,
    required bool isProgressLoaded,
  }) {
    if (!hasContent || totalPages <= 0 || !isProgressLoaded) return;

    final key = '${resolvedBookId ?? ''}_$issueNumber';
    if (_restoredForKey == key) return;

    final targetIndex = _extractSavedPageIndex(
      dbProg,
      issueNumber,
      totalIssues,
      totalPages,
    );

    if (targetIndex == null || targetIndex <= 0) {
      _restoredForKey = key;
      return;
    }

    void jumpWhenReady(int attempt) {
      if (!mounted) return;
      if (!_pageController.hasClients) {
        if (attempt < 3) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            jumpWhenReady(attempt + 1);
          });
        }
        return;
      }

      final safePage = targetIndex.clamp(0, totalPages - 1);
      _pageController.jumpToPage(safePage);
      setState(() {
        _currentPageIndex = safePage;
        _totalPages = totalPages;
        _issueProgress = ((safePage + 1) / totalPages).clamp(0.0, 1.0);
        _restoredForKey = key;
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => jumpWhenReady(0));
  }

  void _onPageChanged(int newPageIndex, int totalPages) {
    final safeTotalPages = max(1, totalPages);
    final clampedPage = newPageIndex.clamp(0, safeTotalPages - 1);
    final nextProgress = ((clampedPage + 1) / safeTotalPages).clamp(0.0, 1.0);

    setState(() {
      _currentPageIndex = clampedPage;
      _totalPages = safeTotalPages;
      _issueProgress = nextProgress;
    });

    // 1. Always record latest local state as pending in case the device is offline
    _queueCurrentProgressForSync(
      resolvedBookId: _activeBookId,
      issueNumber: _activeIssueNumber,
      totalIssues: _activeTotalIssues,
      pageIndex: clampedPage,
      totalPages: safeTotalPages,
      issueFraction: nextProgress,
    );

    // 2. Debounce network flush, and retry pending sync when timer fires
    _pageSaveDebounce?.cancel();
    _pageSaveDebounce = Timer(const Duration(milliseconds: 1200), () {
      unawaited(_flushPendingSyncIfNeeded());
    });
  }

  Future<void> _persistPageProgressNow({
    required String? resolvedBookId,
    required int issueNumber,
    required int totalIssues,
    required int pageIndex,
    required int totalPages,
    required double issueFraction,
  }) async {
    final cleanUid = _uid.trim();
    final cleanBookId = resolvedBookId?.trim() ?? '';
    if (cleanUid.isEmpty || cleanBookId.isEmpty) return;

    final safeTotalIssues = totalIssues > 0 ? totalIssues : 1;
    final safeTotalPages = max(1, totalPages);
    final clampedFraction = issueFraction > 0
        ? issueFraction.clamp(0.0, 1.0)
        : ((pageIndex + 1) / safeTotalPages).clamp(0.0, 1.0);
    final overallProgress =
        (((issueNumber - 1) + clampedFraction) / safeTotalIssues).clamp(
          0.0,
          1.0,
        );

    try {
      await _authService.updateIssueReadingProgress(
        uid: cleanUid,
        bookId: cleanBookId,
        currentIssue: issueNumber,
        totalIssues: safeTotalIssues,
      );
      await _authService.saveIssueScrollPosition(
        uid: cleanUid,
        bookId: cleanBookId,
        issueNumber: issueNumber,
        scrollOffset: pageIndex.toDouble(),
        issueProgress: clampedFraction,
        overallProgress: overallProgress,
      );
    } catch (e) {
      debugPrint('[ReadingMode] PAGE SAVE ERROR: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_flushPendingSyncIfNeeded());
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _pageSaveDebounce?.cancel();
      if (_uid.isNotEmpty &&
          _activeBookId != null &&
          _activeBookId!.trim().isNotEmpty &&
          !_isFinishingIssue) {
        _queueCurrentProgressForSync(
          resolvedBookId: _activeBookId,
          issueNumber: _activeIssueNumber,
          totalIssues: _activeTotalIssues,
          pageIndex: _currentPageIndex,
          totalPages: _totalPages,
          issueFraction: _issueProgress,
        );
        unawaited(_flushPendingSyncIfNeeded());
      }
    }
  }

  void _queueCurrentProgressForSync({
    required String? resolvedBookId,
    required int issueNumber,
    required int totalIssues,
    required int pageIndex,
    required int totalPages,
    required double issueFraction,
  }) {
    final cleanBookId = resolvedBookId?.trim() ?? '';
    if (_uid.trim().isEmpty || cleanBookId.isEmpty) return;

    final safeTotalIssues = totalIssues > 0 ? totalIssues : 1;
    final safeTotalPages = max(1, totalPages);
    final clampedFraction = issueFraction > 0
        ? issueFraction.clamp(0.0, 1.0)
        : ((pageIndex + 1) / safeTotalPages).clamp(0.0, 1.0);
    final overallProgress =
        (((issueNumber - 1) + clampedFraction) / safeTotalIssues).clamp(
          0.0,
          1.0,
        );

    _pendingSync = _PendingProgressSync(
      bookId: cleanBookId,
      issueNumber: issueNumber,
      totalIssues: safeTotalIssues,
      scrollOffset: pageIndex.toDouble(),
      issueFraction: clampedFraction,
      overallProgress: overallProgress,
    );
  }

  Future<void> _flushPendingSyncIfNeeded() async {
    final pending = _pendingSync;
    final cleanUid = _uid.trim();
    if (pending == null || cleanUid.isEmpty) return;

    try {
      await Future.wait([
        _authService.updateIssueReadingProgress(
          uid: cleanUid,
          bookId: pending.bookId,
          currentIssue: pending.issueNumber,
          totalIssues: pending.totalIssues,
        ),
        _authService.saveIssueScrollPosition(
          uid: cleanUid,
          bookId: pending.bookId,
          issueNumber: pending.issueNumber,
          scrollOffset: pending.scrollOffset,
          issueProgress: pending.issueFraction,
          overallProgress: pending.overallProgress,
        ),
      ]).timeout(const Duration(seconds: 4));

      if (_pendingSync == pending) {
        _pendingSync = null;
      }
    } catch (_) {
      // Keep _pendingSync so it retries on next resume or save tick
    }
  }

  Future<void> _handleExitReader(String? resolvedBookId) async {
    _pageSaveDebounce?.cancel();
    _queueCurrentProgressForSync(
      resolvedBookId: resolvedBookId,
      issueNumber: _activeIssueNumber,
      totalIssues: _activeTotalIssues,
      pageIndex: _currentPageIndex,
      totalPages: _totalPages,
      issueFraction: _issueProgress,
    );

    // Attempt quick sync, but don't block exiting if offline
    unawaited(_flushPendingSyncIfNeeded());

    if (!mounted) return;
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

  Future<void> _onConfirmIssueFinished() async {
    if (_isCompletingOnOk) return;
    setState(() => _isCompletingOnOk = true);
    final bookId = _activeBookId?.trim() ?? '';
    final issueNum = _activeIssueNumber;
    final total = _activeTotalIssues > 0 ? _activeTotalIssues : 1;

    if (_uid.isNotEmpty && bookId.isNotEmpty) {
      try {
        await _authService.updateIssueReadingProgress(
          uid: _uid,
          bookId: bookId,
          currentIssue: issueNum,
          totalIssues: total,
        );
        await _authService.markIssueCompleted(
          uid: _uid,
          bookId: bookId,
          issueNumber: issueNum,
          totalIssues: total,
        );
        await FirebaseFirestore.instance
            .collection('users')
            .doc(_uid)
            .collection('serial_progress')
            .doc(bookId)
            .set({
              'completedIssues': FieldValue.arrayUnion([issueNum]),
              'lastReadIssue': issueNum,
              'lastScrollOffset': 0.0,
              'progress': (issueNum / total).clamp(0.0, 1.0),
              'issueScrollOffsets': {issueNum.toString(): 0.0},
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('[ReadingMode] Error marking issue $issueNum read: $e');
      }
    }

    if (!mounted) return;
    setState(() {
      _showConfetti = false;
      _isFinishingIssue = false;
      _isCompletingOnOk = false;
    });
    if (bookId.isNotEmpty) {
      context.go('/serial/$bookId');
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/read');
    }
  }

  Future<void> _completeIssueAndRouteBack() async {
    if (_isFinishingIssue || !mounted) return;
    _pageSaveDebounce?.cancel();

    setState(() {
      _isFinishingIssue = true;
      _issueProgress = 1.0;
      _showChrome = true;
      _showConfetti = true;
    });
    _confettiController.forward(from: 0);
  }

  void _goToPage(int targetPage) {
    if (!_pageController.hasClients || _totalPages <= 0) return;
    if (targetPage < 0) return;
    if (targetPage >= _totalPages) {
      unawaited(_completeIssueAndRouteBack());
      return;
    }
    _pageController.animateToPage(
      targetPage,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _handleReaderTap(TapUpDetails details, double width) {
    if (_hasActiveSelection || _isFinishingIssue) return;
    final dx = details.localPosition.dx;
    final isOnLastPage =
        _totalPages > 0 && _currentPageIndex >= _totalPages - 1;

    if (dx < width * 0.25) {
      _goToPage(_currentPageIndex - 1);
    } else if (dx > width * 0.75) {
      if (isOnLastPage) {
        unawaited(_completeIssueAndRouteBack());
      } else {
        _goToPage(_currentPageIndex + 1);
      }
    } else {
      setState(() => _showChrome = !_showChrome);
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
    if (_lastSyncedIssue == issueNumber &&
        _lastSyncedTotalIssues == totalIssues) {
      return;
    }
    _lastSyncedIssue = issueNumber;
    _lastSyncedTotalIssues = totalIssues;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _authService.updateIssueReadingProgress(
        uid: _uid,
        bookId: resolvedBookId,
        currentIssue: issueNumber,
        totalIssues: totalIssues,
      );
    });
  }

  bool get _hasActiveSelection =>
      _currentSelection.isValid &&
      !_currentSelection.isCollapsed &&
      _currentSelection.start >= 0 &&
      _currentSelection.end > _currentSelection.start;

  Future<void> _highlightSelection({
    required String? resolvedBookId,
    required String fullText,
    TextSelection? explicitSelection,
  }) async {
    final sel = explicitSelection ?? _currentSelection;
    if (!sel.isValid || sel.isCollapsed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select text in the issue first to highlight it.'),
        ),
      );
      return;
    }
    if (_uid.isEmpty || resolvedBookId == null || resolvedBookId.isEmpty) {
      return;
    }
    final start = sel.start.clamp(0, fullText.length);
    final end = sel.end.clamp(0, fullText.length);
    if (end <= start) return;
    final selectedText = fullText.substring(start, end).trim();
    if (selectedText.isEmpty) return;

    await _authService.saveIssueHighlight(
      uid: _uid,
      bookId: resolvedBookId,
      issueNumber: _activeIssueNumber,
      startOffset: start,
      endOffset: end,
      selectedText: selectedText,
    );
    if (mounted) {
      setState(() {
        _currentSelection = const TextSelection.collapsed(offset: -1);
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Passage highlighted.')));
    }
  }

  Future<void> _showAddNoteDialog({
    required String? resolvedBookId,
    required String fullText,
    TextSelection? explicitSelection,
    String? existingNote,
  }) async {
    final sel = explicitSelection ?? _currentSelection;
    if (!sel.isValid || sel.isCollapsed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Highlight the text you want to make a note for first.',
          ),
        ),
      );
      return;
    }
    if (_uid.isEmpty || resolvedBookId == null || resolvedBookId.isEmpty) {
      return;
    }
    final start = sel.start.clamp(0, fullText.length);
    final end = sel.end.clamp(0, fullText.length);
    if (end <= start) return;
    final selectedText = fullText.substring(start, end).trim();
    if (selectedText.isEmpty) return;

    final noteController = TextEditingController(text: existingNote ?? '');
    bool isSaving = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text('Note — Issue $_activeIssueNumber'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border(
                      left: BorderSide(color: Colors.amber.shade700, width: 3),
                    ),
                  ),
                  child: Text(
                    '"$selectedText"',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteController,
                  maxLines: 3,
                  enabled: !isSaving,
                  decoration: const InputDecoration(
                    hintText: 'Write your note for this highlighted passage...',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving
                  ? null
                  : () {
                      FocusScope.of(dialogCtx).unfocus();
                      Navigator.pop(dialogCtx);
                    },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      final noteText = noteController.text.trim();
                      if (noteText.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Please enter a note before saving.'),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => isSaving = true);
                      try {
                        await _authService.saveIssueHighlight(
                          uid: _uid,
                          bookId: resolvedBookId,
                          issueNumber: _activeIssueNumber,
                          startOffset: start,
                          endOffset: end,
                          selectedText: selectedText,
                          noteText: noteText,
                        );
                        if (mounted) {
                          setState(() {
                            _currentSelection = const TextSelection.collapsed(
                              offset: -1,
                            );
                          });
                        }
                        if (dialogCtx.mounted) {
                          FocusScope.of(dialogCtx).unfocus();
                          Navigator.pop(dialogCtx);
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Highlight and note saved.'),
                            ),
                          );
                        }
                      } catch (e) {
                        if (dialogCtx.mounted) {
                          setDialogState(() => isSaving = false);
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to save note: $e')),
                          );
                        }
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 300), noteController.dispose);
  }

  void _openHighlightInspector({
    required String? resolvedBookId,
    required String fullText,
    required Map<String, dynamic> highlight,
  }) {
    final highlightId = (highlight['id'] as String?) ?? '';
    final selectedText = (highlight['selectedText'] as String?) ?? '';
    final noteText = (highlight['noteText'] as String?) ?? '';
    final startOffset = (highlight['startOffset'] as num?)?.toInt() ?? 0;
    final endOffset = (highlight['endOffset'] as num?)?.toInt() ?? 0;

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    noteText.isNotEmpty ? 'Highlighted Note' : 'Highlight',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    tooltip: 'Remove highlight',
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      await _authService.deleteIssueHighlight(
                        uid: _uid,
                        highlightId: highlightId,
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Highlight removed.')),
                        );
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '"$selectedText"',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
              if (noteText.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'Note',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(noteText, style: const TextStyle(fontSize: 14.5)),
              ],
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    _showAddNoteDialog(
                      resolvedBookId: resolvedBookId,
                      fullText: fullText,
                      explicitSelection: TextSelection(
                        baseOffset: startOffset,
                        extentOffset: endOffset,
                      ),
                      existingNote: noteText,
                    );
                  },
                  icon: const Icon(Icons.edit_note),
                  label: Text(noteText.isNotEmpty ? 'Edit Note' : 'Add Note'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  TextSpan _buildPageSpan({
    required _ReaderPageSlice slice,
    required String fullContent,
    required TextStyle baseStyle,
    required bool isDarkTheme,
    required List highlights,
    required String? resolvedBookId,
  }) {
    if (highlights.isEmpty) {
      return TextSpan(text: slice.text, style: baseStyle);
    }

    final children = <InlineSpan>[];
    int cursor = slice.startOffset;

    for (final h in highlights) {
      final rawStart = (h['startOffset'] as num?)?.toInt() ?? 0;
      final rawEnd = (h['endOffset'] as num?)?.toInt() ?? 0;
      final start = rawStart.clamp(cursor, slice.endOffset);
      final end = rawEnd.clamp(start, slice.endOffset);
      if (end <= start) continue;

      if (start > cursor) {
        children.add(
          TextSpan(
            text: fullContent.substring(cursor, start),
            style: baseStyle,
          ),
        );
      }

      final hasNote = ((h['noteText'] as String?) ?? '').trim().isNotEmpty;
      final recognizer = TapGestureRecognizer()
        ..onTap = () => _openHighlightInspector(
          resolvedBookId: resolvedBookId,
          fullText: fullContent,
          highlight: h,
        );
      _spanRecognizers.add(recognizer);

      children.add(
        TextSpan(
          text: fullContent.substring(start, end),
          recognizer: recognizer,
          style: baseStyle.copyWith(
            backgroundColor: isDarkTheme
                ? Colors.amber.withValues(alpha: 0.28)
                : Colors.amber.withValues(alpha: 0.38),
            decoration: hasNote ? TextDecoration.underline : null,
            decorationStyle: hasNote ? TextDecorationStyle.dotted : null,
            decorationColor: Colors.amber.shade800,
          ),
        ),
      );
      cursor = end;
    }

    if (cursor < slice.endOffset) {
      children.add(
        TextSpan(
          text: fullContent.substring(cursor, slice.endOffset),
          style: baseStyle,
        ),
      );
    }

    return TextSpan(children: children, style: baseStyle);
  }

  void _openReaderSettingsSheet({
    required String? resolvedBookId,
    required String fullText,
    required bool effectivePremium,
    required String currentTheme,
    required String currentFontFamily,
    required double currentFontSize,
    required double currentLineHeight,
    required double currentHorizontalMargin,
  }) {
    const allowedFonts = ['Sans', 'Serif', 'Monospace'];
    String sheetTheme = currentTheme;
    String sheetFontFamily = allowedFonts.contains(currentFontFamily)
        ? currentFontFamily
        : 'Sans';
    double sheetFontSize = currentFontSize.clamp(13.0, 32.0);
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
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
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
                        for (final font in allowedFonts)
                          ChoiceChip(
                            label: Text(font),
                            selected: sheetFontFamily == font,
                            onSelected: (_) {
                              setModalState(() => sheetFontFamily = font);
                              setState(() => _overrideFontFamily = font);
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
                      max: 32,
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
                              Navigator.pop(ctx);
                              _highlightSelection(
                                resolvedBookId: resolvedBookId,
                                fullText: fullText,
                              );
                            },
                            icon: const Icon(Icons.highlight_alt),
                            label: const Text('Highlight'),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showAddNoteDialog(
                                resolvedBookId: resolvedBookId,
                                fullText: fullText,
                              );
                            },
                            icon: const Icon(Icons.note_add_outlined),
                            label: const Text('Add Note'),
                          ),
                        ],
                      ),
                      if (!_hasActiveSelection)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Tip: Select text in the issue first to highlight or attach a note.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Theme.of(context).colorScheme.outline,
                            ),
                          ),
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

  void _goToIssue(int targetIssue) {
    setState(() {
      _resetForIssue(targetIssue);
    });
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
            final readerTheme =
                _overrideReaderTheme ??
                (prefs['theme'] as String?) ??
                _readerThemeDefault;
            final rawFont =
                _overrideFontFamily ??
                (prefs['fontFamily'] as String?) ??
                'Sans';
            final fontFamily = (rawFont == 'Serif' || rawFont == 'Monospace')
                ? rawFont
                : 'Sans';
            final rawFontSize =
                _overrideFontSize ??
                (prefs['fontSize'] as num?)?.toDouble() ??
                16.0;
            final fontSize = rawFontSize.clamp(13.0, 32.0);
            final lineHeight =
                _overrideLineHeight ??
                (prefs['lineHeight'] as num?)?.toDouble() ??
                1.5;
            final horizontalMargin =
                _overrideHorizontalMargin ??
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
                    : (widget.totalIssues > 0 ? widget.totalIssues : 1);

                _activeBookId = resolvedBookId;
                _activeTotalIssues = resolvedTotalIssues;

                return StreamBuilder(
                  stream: _getProgressStream(resolvedBookId),
                  builder: (context, progSnap) {
                    final dbProg = progSnap.data as SerialProgressModel?;
                    final unlockedCount = dbProg?.unlockedIssuesCount ?? 1;
                    final hasNextAvailable =
                        widget.hasNextIssueAvailable ||
                        (_activeIssueNumber < unlockedCount);

                    if (booksSnap.hasData &&
                        progSnap.connectionState != ConnectionState.waiting &&
                        matchedBook != null &&
                        matchedBook.totalIssues > 0 &&
                        (dbProg == null ||
                            _activeIssueNumber > dbProg.currentIssue ||
                            dbProg.totalIssues != resolvedTotalIssues)) {
                      _syncProgressIfNeeded(
                        resolvedBookId: resolvedBookId,
                        issueNumber: _activeIssueNumber,
                        totalIssues: resolvedTotalIssues,
                      );
                    }

                    return StreamBuilder(
                      stream: _getIssueContentStream(
                        resolvedBookId,
                        _activeIssueNumber,
                      ),
                      builder: (context, issueSnap) {
                        final dbIssue = issueSnap.data as SerialIssueModel?;
                        final hasIssueText =
                            (dbIssue?.content.isNotEmpty ?? false) ||
                            widget.issueContent.isNotEmpty;
                        final resolvedContent =
                            (dbIssue?.content.isNotEmpty ?? false)
                            ? dbIssue!.content
                            : (widget.issueContent.isNotEmpty
                                  ? widget.issueContent
                                  : 'Loading issue content...');

                        return StreamBuilder<List>(
                          stream: _getHighlightsStream(
                            resolvedBookId,
                            _activeIssueNumber,
                          ),
                          builder: (context, highlightsSnap) {
                            final highlights = highlightsSnap.data ?? const [];

                            for (final r in _spanRecognizers) {
                              r.dispose();
                            }
                            _spanRecognizers.clear();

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
                            final String? resolvedFontFamily =
                                switch (fontFamily) {
                                  'Serif' => 'serif',
                                  'Monospace' => 'monospace',
                                  _ => null,
                                };
                            final baseTextStyle = TextStyle(
                              fontFamily: resolvedFontFamily,
                              fontSize: fontSize,
                              height: lineHeight,
                              color: textColor,
                            );

                            final canGoPrev = _activeIssueNumber > 1;
                            final overallIssueProgress =
                                (((_activeIssueNumber - 1) + _issueProgress) /
                                        resolvedTotalIssues)
                                    .clamp(0.0, 1.0);

                            return PopScope(
                              canPop: false,
                              onPopInvokedWithResult: (didPop, _) {
                                if (didPop) return;
                                final isOnLastPage =
                                    _totalPages > 0 &&
                                    _currentPageIndex >= _totalPages - 1;
                                if (!_isFinishingIssue && isOnLastPage) {
                                  unawaited(_completeIssueAndRouteBack());
                                } else {
                                  unawaited(_handleExitReader(resolvedBookId));
                                }
                              },
                              child: Scaffold(
                                backgroundColor: bgColor,
                                body: SafeArea(
                                  child: Stack(
                                    children: [
                                      Column(
                                        children: [
                                          AnimatedSize(
                                            duration: const Duration(
                                              milliseconds: 220,
                                            ),
                                            curve: Curves.easeInOut,
                                            child: _showChrome
                                                ? Container(
                                                    height: 58,
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 10,
                                                        ),
                                                    color:
                                                        colors.topBarBackground,
                                                    child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .spaceBetween,
                                                      children: [
                                                        IconButton(
                                                          icon: Icon(
                                                            Icons
                                                                .arrow_back_ios_new,
                                                            size: 20,
                                                            color: colorScheme
                                                                .onSurface,
                                                          ),
                                                          onPressed: () =>
                                                              unawaited(
                                                                _handleExitReader(
                                                                  resolvedBookId,
                                                                ),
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
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: TextStyle(
                                                                  fontSize: 13,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w500,
                                                                  color: colorScheme
                                                                      .onSurface,
                                                                ),
                                                              ),
                                                              Text(
                                                                'issue $_activeIssueNumber/$resolvedTotalIssues · p.${_currentPageIndex + 1}/$_totalPages',
                                                                style: TextStyle(
                                                                  fontSize: 12,
                                                                  color: colors
                                                                      .textMuted,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                        IconButton(
                                                          icon: Icon(
                                                            Icons
                                                                .settings_outlined,
                                                            size: 24,
                                                            color: colorScheme
                                                                .onSurface,
                                                          ),
                                                          onPressed: () => _openReaderSettingsSheet(
                                                            resolvedBookId:
                                                                resolvedBookId,
                                                            fullText:
                                                                resolvedContent,
                                                            effectivePremium:
                                                                effectivePremium,
                                                            currentTheme:
                                                                readerTheme,
                                                            currentFontFamily:
                                                                fontFamily,
                                                            currentFontSize:
                                                                fontSize,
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
                                            child: LayoutBuilder(
                                              builder: (context, constraints) {
                                                final budget =
                                                    _computeCharBudget(
                                                      viewportHeight:
                                                          constraints.maxHeight,
                                                      viewportWidth:
                                                          constraints.maxWidth,
                                                      horizontalMargin:
                                                          horizontalMargin,
                                                      fontSize: fontSize,
                                                      lineHeight: lineHeight,
                                                    );
                                                final pages = _getPages(
                                                  resolvedContent,
                                                  budget,
                                                );

                                                _schedulePageRestore(
                                                  resolvedBookId:
                                                      resolvedBookId,
                                                  issueNumber:
                                                      _activeIssueNumber,
                                                  totalIssues:
                                                      resolvedTotalIssues,
                                                  totalPages: pages.length,
                                                  dbProg: dbProg,
                                                  hasContent: hasIssueText,
                                                  isProgressLoaded:
                                                      progSnap
                                                          .connectionState !=
                                                      ConnectionState.waiting,
                                                );

                                                return GestureDetector(
                                                  behavior: HitTestBehavior
                                                      .translucent,
                                                  onTapUp: (details) =>
                                                      _handleReaderTap(
                                                        details,
                                                        constraints.maxWidth,
                                                      ),
                                                  child: PageView.builder(
                                                    controller: _pageController,
                                                    itemCount: pages.length,
                                                    onPageChanged: (idx) =>
                                                        _onPageChanged(
                                                          idx,
                                                          pages.length,
                                                        ),
                                                    itemBuilder: (context, index) {
                                                      final pageSlice =
                                                          pages[index];
                                                      final pageHighlights =
                                                          highlights.where((h) {
                                                            final s =
                                                                (h['startOffset']
                                                                        as num?)
                                                                    ?.toInt() ??
                                                                0;
                                                            final e =
                                                                (h['endOffset']
                                                                        as num?)
                                                                    ?.toInt() ??
                                                                0;
                                                            return e >
                                                                    pageSlice
                                                                        .startOffset &&
                                                                s <
                                                                    pageSlice
                                                                        .endOffset;
                                                          }).toList();
                                                      final isLastPage =
                                                          index ==
                                                          pages.length - 1;

                                                      return SingleChildScrollView(
                                                        physics:
                                                            const ClampingScrollPhysics(),
                                                        padding:
                                                            EdgeInsets.symmetric(
                                                              horizontal:
                                                                  horizontalMargin,
                                                              vertical: 20,
                                                            ),
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            SelectableText.rich(
                                                              _buildPageSpan(
                                                                slice:
                                                                    pageSlice,
                                                                fullContent:
                                                                    resolvedContent,
                                                                baseStyle:
                                                                    baseTextStyle,
                                                                isDarkTheme:
                                                                    readerTheme ==
                                                                    'dark',
                                                                highlights:
                                                                    pageHighlights,
                                                                resolvedBookId:
                                                                    resolvedBookId,
                                                              ),
                                                              onSelectionChanged: (selection, _) {
                                                                if (!selection
                                                                    .isCollapsed) {
                                                                  _currentSelection = TextSelection(
                                                                    baseOffset:
                                                                        pageSlice
                                                                            .startOffset +
                                                                        selection
                                                                            .start,
                                                                    extentOffset:
                                                                        pageSlice
                                                                            .startOffset +
                                                                        selection
                                                                            .end,
                                                                  );
                                                                } else {
                                                                  _currentSelection =
                                                                      const TextSelection.collapsed(
                                                                        offset:
                                                                            -1,
                                                                      );
                                                                }
                                                              },
                                                              contextMenuBuilder: (menuContext, editableTextState) {
                                                                final buttonItems =
                                                                    List<
                                                                      ContextMenuButtonItem
                                                                    >.from(
                                                                      editableTextState
                                                                          .contextMenuButtonItems,
                                                                    );
                                                                if (effectivePremium) {
                                                                  final capturedSel =
                                                                      _currentSelection;
                                                                  buttonItems.insertAll(0, [
                                                                    ContextMenuButtonItem(
                                                                      label: 'Highlight',
                                                                      onPressed: () {
                                                                        ContextMenuController.removeAny();
                                                                        _highlightSelection(
                                                                          resolvedBookId:
                                                                              resolvedBookId,
                                                                          fullText:
                                                                              resolvedContent,
                                                                          explicitSelection:
                                                                              capturedSel,
                                                                        );
                                                                      },
                                                                    ),
                                                                    ContextMenuButtonItem(
                                                                      label: 'Add Note',
                                                                      onPressed: () {
                                                                        ContextMenuController.removeAny();
                                                                        _showAddNoteDialog(
                                                                          resolvedBookId:
                                                                              resolvedBookId,
                                                                          fullText:
                                                                              resolvedContent,
                                                                          explicitSelection:
                                                                              capturedSel,
                                                                        );
                                                                      },
                                                                    ),
                                                                  ]);
                                                                }
                                                                return AdaptiveTextSelectionToolbar.buttonItems(
                                                                  anchors:
                                                                      editableTextState
                                                                          .contextMenuAnchors,
                                                                  buttonItems:
                                                                      buttonItems,
                                                                );
                                                              },
                                                            ),
                                                            if (isLastPage) ...[
                                                              const SizedBox(
                                                                height: 28,
                                                              ),
                                                              Center(
                                                                child: ElevatedButton(
                                                                  onPressed:
                                                                      _isFinishingIssue
                                                                      ? null
                                                                      : () => unawaited(
                                                                          _completeIssueAndRouteBack(),
                                                                        ),
                                                                  child: Text(
                                                                    'Finish Issue $_activeIssueNumber',
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                          AnimatedSize(
                                            duration: const Duration(
                                              milliseconds: 220,
                                            ),
                                            curve: Curves.easeInOut,
                                            child: _showChrome
                                                ? Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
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
                                                          label: const Text(
                                                            'prev issue',
                                                          ),
                                                          style: TextButton.styleFrom(
                                                            foregroundColor:
                                                                colors
                                                                    .textMuted,
                                                          ),
                                                        ),
                                                        Text(
                                                          'Page ${_currentPageIndex + 1} / $_totalPages',
                                                          style: TextStyle(
                                                            fontSize: 12,
                                                            color: colors
                                                                .textMuted,
                                                          ),
                                                        ),
                                                        TextButton.icon(
                                                          onPressed:
                                                              _activeIssueNumber <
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
                                                                ? Icons
                                                                      .lock_outline
                                                                : Icons
                                                                      .chevron_right,
                                                            size: 18,
                                                          ),
                                                          iconAlignment:
                                                              IconAlignment.end,
                                                          label: const Text(
                                                            'next issue',
                                                          ),
                                                          style: TextButton.styleFrom(
                                                            foregroundColor:
                                                                colors
                                                                    .textMuted,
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
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          3,
                                                        ),
                                                    child: LinearProgressIndicator(
                                                      value: _issueProgress,
                                                      minHeight: 5,
                                                      backgroundColor: colorScheme
                                                          .surfaceContainerHighest,
                                                      valueColor:
                                                          AlwaysStoppedAnimation(
                                                            colorScheme
                                                                .onSurface,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                SizedBox(
                                                  width: 22,
                                                  height: 22,
                                                  child: CircularProgressIndicator(
                                                    value: overallIssueProgress,
                                                    strokeWidth: 2.5,
                                                    backgroundColor: colorScheme
                                                        .surfaceContainerHighest,
                                                    valueColor:
                                                        AlwaysStoppedAnimation(
                                                          colorScheme.primary,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (_showConfetti)
                                        Positioned.fill(
                                          child: IgnorePointer(
                                            child: AnimatedBuilder(
                                              animation: _confettiController,
                                              builder: (context, _) {
                                                return CustomPaint(
                                                  size: Size.infinite,
                                                  painter: _ConfettiPainter(
                                                    progress:
                                                        _confettiController
                                                            .value,
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                      if (_showConfetti)
                                        Center(
                                          child: Material(
                                            color: Colors.transparent,
                                            child: Container(
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 32,
                                                  ),
                                              padding: const EdgeInsets.all(20),
                                              decoration: BoxDecoration(
                                                color: colorScheme.surface,
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                boxShadow: const [
                                                  BoxShadow(
                                                    blurRadius: 20,
                                                    color: Colors.black26,
                                                  ),
                                                ],
                                              ),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.celebration_rounded,
                                                    size: 40,
                                                    color: colorScheme.primary,
                                                  ),
                                                  const SizedBox(height: 10),
                                                  Text(
                                                    'Issue $_activeIssueNumber Complete!',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      fontSize: 18,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          colorScheme.primary,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    'Congratulations on finishing this issue of $resolvedBookTitle.',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      color: colors.textMuted,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 16),
                                                  SizedBox(
                                                    width: double.infinity,
                                                    child: ElevatedButton(
                                                      onPressed:
                                                          _isCompletingOnOk
                                                          ? null
                                                          : _onConfirmIssueFinished,
                                                      child: _isCompletingOnOk
                                                          ? const SizedBox(
                                                              width: 18,
                                                              height: 18,
                                                              child:
                                                                  CircularProgressIndicator(
                                                                    strokeWidth:
                                                                        2,
                                                                  ),
                                                            )
                                                          : const Text('OK'),
                                                    ),
                                                  ),
                                                ],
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
      },
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  static final List<Color> _palette = [
    Colors.amber,
    Colors.pinkAccent,
    Colors.lightBlueAccent,
    Colors.greenAccent,
    Colors.deepPurpleAccent,
    Colors.orangeAccent,
  ];

  _ConfettiPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final paint = Paint();
    const particleCount = 48;
    for (var i = 0; i < particleCount; i++) {
      final seed = (i * 97 + 13) % 100;
      final xRatio = seed / 100.0;
      final speedFactor = 0.75 + ((i * 29) % 40) / 100.0;
      final sway = sin(progress * pi * 4 + i) * 14.0;
      final x = xRatio * size.width + sway;
      final y = -20.0 + (progress * speedFactor) * (size.height + 40.0);
      paint.color = _palette[i % _palette.length].withValues(
        alpha: (1.0 - progress).clamp(0.0, 1.0),
      );
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * pi * 3 * (i.isEven ? 1 : -1));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-5, -3, 10, 6),
          const Radius.circular(2),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
