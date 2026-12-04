import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class ReadingModeScreen extends StatefulWidget {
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
    required this.bookTitle,
    required this.currentIssue,
    required this.totalIssues,
    required this.issueContent,
    required this.hasNextIssueAvailable,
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
  double _fontSize = 16.0;
  double _lineHeight = 1.5;
  double _horizontalMargin = 28.0;
  String _fontFamily = 'Sans';
  String _readerTheme = 'default'; // 'default' | 'sepia' | 'dark'
  final List<String> _notes = [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateScrollProgress);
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
      setState(() => _scrollProgress = 1.0);
      return;
    }
    final nextProgress =
        (_scrollController.offset / maxExtent).clamp(0.0, 1.0);
    if ((nextProgress - _scrollProgress).abs() > 0.01) {
      setState(() => _scrollProgress = nextProgress);
    }
  }

  void _openReaderSettingsSheet() {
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
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'default', label: Text('Default')),
                      ButtonSegment(value: 'sepia', label: Text('Sepia')),
                      ButtonSegment(value: 'dark', label: Text('Dark')),
                    ],
                    selected: {_readerTheme},
                    onSelectionChanged: (val) {
                      setModalState(() => _readerTheme = val.first);
                      setState(() => _readerTheme = val.first);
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
                          selected: _fontFamily == font,
                          onSelected: (_) {
                            setModalState(() => _fontFamily = font);
                            setState(() => _fontFamily = font);
                          },
                        ),
                      if (widget.isPremiumUser)
                        ActionChip(
                          avatar: const Icon(Icons.font_download_outlined, size: 16),
                          label: const Text('Custom Font'),
                          onPressed: () {
                            // Hook up file_picker (.ttf/.otf) for premium custom font
                            setModalState(() => _fontFamily = 'CustomFont');
                            setState(() => _fontFamily = 'CustomFont');
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Font Size (${_fontSize.round()} pt)'),
                  Slider(
                    value: _fontSize,
                    min: 13,
                    max: 26,
                    onChanged: (v) {
                      setModalState(() => _fontSize = v);
                      setState(() => _fontSize = v);
                    },
                  ),
                  Text('Line Height (${_lineHeight.toStringAsFixed(1)})'),
                  Slider(
                    value: _lineHeight,
                    min: 1.1,
                    max: 2.2,
                    onChanged: (v) {
                      setModalState(() => _lineHeight = v);
                      setState(() => _lineHeight = v);
                    },
                  ),
                  Text('Margin Width (${_horizontalMargin.round()} px)'),
                  Slider(
                    value: _horizontalMargin,
                    min: 14,
                    max: 48,
                    onChanged: (v) {
                      setModalState(() => _horizontalMargin = v);
                      setState(() => _horizontalMargin = v);
                    },
                  ),
                  if (widget.isPremiumUser) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Select text in the issue to highlight.'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.highlight_alt),
                          label: const Text('Highlight'),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () => _showAddNoteDialog(context),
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

  void _showAddNoteDialog(BuildContext context) {
    final noteController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Note — Issue ${widget.currentIssue}'),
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
            onPressed: () {
              if (noteController.text.trim().isNotEmpty) {
                setState(() => _notes.add(noteController.text.trim()));
                Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _handleNextIssue() {
    if (widget.currentIssue >= widget.totalIssues) return;
    final nextNum = widget.currentIssue + 1;
    if (widget.hasNextIssueAvailable || widget.isPremiumUser) {
      widget.onNavigateToIssue(nextNum);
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

    final Color bgColor = switch (_readerTheme) {
      'sepia' => const Color(0xFFF6EFE0),
      'dark' => const Color(0xFF121417),
      _ => colorScheme.surface,
    };

    final Color textColor = switch (_readerTheme) {
      'sepia' => const Color(0xFF3B2F20),
      'dark' => const Color(0xFFE4E7EB),
      _ => colorScheme.onSurface,
    };

    final String? resolvedFontFamily = switch (_fontFamily) {
      'Serif' => 'serif',
      'Monospace' => 'monospace',
      'CustomFont' => 'CustomFont',
      _ => null,
    };

    final canGoPrev = widget.currentIssue > 1;
    final canGoNext = widget.currentIssue < widget.totalIssues &&
        (widget.hasNextIssueAvailable || widget.isPremiumUser);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 58,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              color: colors.topBarBackground,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_ios_new,
                      size: 20,
                      color: colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        widget.bookTitle,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        'issue ${widget.currentIssue}/${widget.totalIssues}',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.settings_outlined,
                      size: 24,
                      color: colorScheme.onSurface,
                    ),
                    onPressed: _openReaderSettingsSheet,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: EdgeInsets.symmetric(
                  horizontal: _horizontalMargin,
                  vertical: 24,
                ),
                child: SelectableText(
                  widget.issueContent,
                  style: TextStyle(
                    fontFamily: resolvedFontFamily,
                    fontSize: _fontSize,
                    height: _lineHeight,
                    color: textColor,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: canGoPrev
                        ? () => widget.onNavigateToIssue(widget.currentIssue - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left, size: 18),
                    label: const Text('prev issue'),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.textMuted,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: canGoNext ? _handleNextIssue : _handleNextIssue,
                    icon: Icon(
                      (!widget.hasNextIssueAvailable && !widget.isPremiumUser)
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
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: _scrollProgress,
                  minHeight: 5,
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(colorScheme.onSurface),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}