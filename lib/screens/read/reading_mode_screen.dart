import 'package:flutter/gestures.dart';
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
  int? _lastSyncedTotalIssues;

  TextSelection _currentSelection = const TextSelection.collapsed(offset: -1);
  final List<TapGestureRecognizer> _spanRecognizers = [];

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
      _currentSelection = const TextSelection.collapsed(offset: -1);
    }
  }

  @override
  void dispose() {
    for (final recognizer in _spanRecognizers) {
      recognizer.dispose();
    }
    _spanRecognizers.clear();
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
      nextShowChrome = true;
    } else if (direction == ScrollDirection.reverse && offset > 32) {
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
                      if (_uid.isEmpty ||
                          resolvedBookId == null ||
                          resolvedBookId.isEmpty) {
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

  TextSpan _buildHighlightedTextSpan({
    required String content,
    required TextStyle baseStyle,
    required bool isDarkTheme,
    required List highlights,
    required String? resolvedBookId,
  }) {
    for (final r in _spanRecognizers) {
      r.dispose();
    }
    _spanRecognizers.clear();

    if (highlights.isEmpty) {
      return TextSpan(text: content, style: baseStyle);
    }

    final children = <InlineSpan>[];
    int cursor = 0;

    for (final h in highlights) {
      final rawStart = (h['startOffset'] as num?)?.toInt() ?? 0;
      final rawEnd = (h['endOffset'] as num?)?.toInt() ?? 0;
      final start = rawStart.clamp(cursor, content.length);
      final end = rawEnd.clamp(start, content.length);
      if (end <= start) continue;

      if (start > cursor) {
        children.add(
          TextSpan(text: content.substring(cursor, start), style: baseStyle),
        );
      }

      final hasNote = ((h['noteText'] as String?) ?? '').trim().isNotEmpty;
      final recognizer = TapGestureRecognizer()
        ..onTap = () => _openHighlightInspector(
          resolvedBookId: resolvedBookId,
          fullText: content,
          highlight: h,
        );
      _spanRecognizers.add(recognizer);

      children.add(
        TextSpan(
          text: content.substring(start, end),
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

    if (cursor < content.length) {
      children.add(TextSpan(text: content.substring(cursor), style: baseStyle));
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
                              setState(
                                () => _overrideFontFamily = 'CustomFont',
                              );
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
      _activeIssueNumber = targetIssue;
      _scrollProgress = 0.0;
      _showChrome = true;
      _currentSelection = const TextSelection.collapsed(offset: -1);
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
            final readerTheme =
                _overrideReaderTheme ??
                (prefs['theme'] as String?) ??
                _readerThemeDefault;
            final fontFamily =
                _overrideFontFamily ??
                (prefs['fontFamily'] as String?) ??
                'Sans';
            final fontSize =
                _overrideFontSize ??
                (prefs['fontSize'] as num?)?.toDouble() ??
                16.0;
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
                    : widget.totalIssues;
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
                                  'CustomFont' => 'CustomFont',
                                  _ => null,
                                };

                            final baseTextStyle = TextStyle(
                              fontFamily: resolvedFontFamily,
                              fontSize: fontSize,
                              height: lineHeight,
                              color: textColor,
                            );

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
                                                color: colors.topBarBackground,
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
                                                            'issue $_activeIssueNumber/$resolvedTotalIssues',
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
                                                        Icons.settings_outlined,
                                                        size: 24,
                                                        color: colorScheme
                                                            .onSurface,
                                                      ),
                                                      onPressed: () =>
                                                          _openReaderSettingsSheet(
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
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.translucent,
                                          onTap: () {
                                            if (!_hasActiveSelection) {
                                              setState(
                                                () =>
                                                    _showChrome = !_showChrome,
                                              );
                                            }
                                          },
                                          child: SingleChildScrollView(
                                            controller: _scrollController,
                                            padding: EdgeInsets.symmetric(
                                              horizontal: horizontalMargin,
                                              vertical: 24,
                                            ),
                                            child: SelectableText.rich(
                                              _buildHighlightedTextSpan(
                                                content: resolvedContent,
                                                baseStyle: baseTextStyle,
                                                isDarkTheme:
                                                    readerTheme == 'dark',
                                                highlights: highlights,
                                                resolvedBookId: resolvedBookId,
                                              ),
                                              onSelectionChanged:
                                                  (selection, _) {
                                                    _currentSelection =
                                                        selection;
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
                                                  anchors: editableTextState
                                                      .contextMenuAnchors,
                                                  buttonItems: buttonItems,
                                                );
                                              },
                                              onTap: () {
                                                if (!_hasActiveSelection) {
                                                  setState(
                                                    () => _showChrome =
                                                        !_showChrome,
                                                  );
                                                }
                                              },
                                            ),
                                          ),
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
                                                      style:
                                                          TextButton.styleFrom(
                                                            foregroundColor:
                                                                colors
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
                                                            ? Icons.lock_outline
                                                            : Icons
                                                                  .chevron_right,
                                                        size: 18,
                                                      ),
                                                      iconAlignment:
                                                          IconAlignment.end,
                                                      label: const Text(
                                                        'next issue',
                                                      ),
                                                      style:
                                                          TextButton.styleFrom(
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
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            3,
                                          ),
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
      },
    );
  }
}
