import 'package:biblio/widgets/primary_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';

import '../../services/serial_importer_and_delivery_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/page_top_bar.dart';
import '../../widgets/review_card.dart';

class BookDetailScreen extends StatefulWidget {
  final String bookId;
  final String title;
  final String author;
  final int releaseYear;
  final int totalIssues;
  final String summary;
  final String? coverUrl;
  final bool hideSpoilersByDefault;
  final VoidCallback? onAddToTbr;
  final ValueChanged<bool>? onSubscriptionChanged;
  final bool isAlreadySubscribed;
  final VoidCallback? onSubscribed;

  const BookDetailScreen({
    super.key,
    required this.bookId,
    required this.title,
    required this.author,
    required this.releaseYear,
    required this.totalIssues,
    required this.summary,
    this.coverUrl,
    this.hideSpoilersByDefault = true,
    this.onAddToTbr,
    this.onSubscriptionChanged,
    this.isAlreadySubscribed = false,
    this.onSubscribed,
  });

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  // bool _isSubscribed = false;
  bool _isSubscribing = false;
  late bool _isSubscribed = widget.isAlreadySubscribed;
  bool _showAllReviews = false;

  final List _reviews = [
    {
      'name': 'Clara',
      'date': '12/11/2026 19:30',
      'text':
          'Love how easy it is to read one issue every morning with coffee.',
      'rating': 4,
      'spoiler': false,
      'reactions': {'like': 3, 'heart': 2, 'wow': 0, 'smile': 1},
    },
    {
      'name': 'Liam',
      'date': '14/11/2026 21:10',
      'text': 'The twist in Issue 18 completely caught me off guard!',
      'rating': 5,
      'spoiler': true,
      'reactions': {'like': 5, 'heart': 1, 'wow': 4, 'smile': 0},
    },
    {
      'name': 'Nadia',
      'date': '18/11/2026 08:45',
      'text': 'Pacing is spot-on for busy weekdays.',
      'rating': 4,
      'spoiler': false,
      'reactions': {'like': 2, 'heart': 1, 'wow': 0, 'smile': 2},
    },
  ];

  void _shareBookLink() {
    final link = 'https://biblio.app/book/${widget.bookId}';
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Book link copied: $link')));
  }

  void _toggleSubscribe() {
    setState(() => _isSubscribed = !_isSubscribed);
    widget.onSubscriptionChanged?.call(_isSubscribed);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isSubscribed
              ? 'Subscribed to "${widget.title}"'
              : 'Unsubscribed from "${widget.title}"',
        ),
      ),
    );
  }

  Future<void> _handleSubscribePressed() async {
    if (_isSubscribing || _isSubscribed) return;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;

    setState(() => _isSubscribing = true);
    try {
      final serialService = context.read<SerialImporterAndDeliveryService>();
      await serialService.subscribeToSerial(
        uid: uid,
        bookId: widget.bookId,
        isPremiumUser:
            false, // Default daily schedule; customizable in serial settings
      );

      if (mounted) {
        setState(() => _isSubscribed = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Subscribed! Issue 1 downloaded for offline reading.',
            ),
          ),
        );
        widget.onSubscribed?.call();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not subscribe: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSubscribing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final visibleReviews = _showAllReviews
        ? _reviews
        : _reviews.take(2).toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            PageTopBar(
              showBackButton: true,
              trailingAction: IconButton(
                icon: Icon(
                  Icons.send_outlined,
                  size: 22,
                  color: colorScheme.onSurface,
                ),
                onPressed: _shareBookLink,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 132,
                            height: 176,
                            color: colors.surfaceCard,
                            child:
                                (widget.coverUrl != null &&
                                    widget.coverUrl!.isNotEmpty)
                                ? Image.network(
                                    widget.coverUrl!,
                                    fit: BoxFit.cover,
                                  )
                                : Icon(
                                    Icons.menu_book_rounded,
                                    size: 42,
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
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${widget.releaseYear} • ${widget.totalIssues} issues',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 14),
                              SizedBox(
                                width: double.infinity,
                                height: 42,
                                child: PrimaryButton(
                                  onPressed: _handleSubscribePressed,
                                  // style: ElevatedButton.styleFrom(
                                  //   backgroundColor: _isSubscribed
                                  //       ? colors.surfaceCard
                                  //       : colorScheme.primary,
                                  //   foregroundColor: _isSubscribed
                                  //       ? colorScheme.onSurface
                                  //       : colorScheme.onPrimary,
                                  // ),
                                  isLoading: _isSubscribing,
                                  text: 
                                    _isSubscribed ? 'Subscribed' : 'Subscribe',
                                ),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 36,
                                child: OutlinedButton.icon(
                                  onPressed:
                                      widget.onAddToTbr ??
                                      () {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text('Added to TBR list'),
                                          ),
                                        );
                                      },
                                  icon: const Icon(
                                    Icons.bookmark_border,
                                    size: 18,
                                  ),
                                  label: const Text('TBR'),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: colors.surfaceCard,
                                    foregroundColor: colors.textMuted,
                                    side: BorderSide.none,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      widget.summary,
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.textMuted,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Divider(color: colorScheme.outlineVariant),
                    const SizedBox(height: 12),
                    Text(
                      'reviews',
                      style: TextStyle(fontSize: 15, color: colors.textMuted),
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(visibleReviews.length, (idx) {
                      final rev = visibleReviews[idx];
                      final reactions = Map<String, int>.from(
                        rev['reactions'] as Map,
                      );
                      return ReviewCard(
                        reviewerName: rev['name'] as String,
                        formattedDate: rev['date'] as String,
                        reviewText: rev['text'] as String,
                        rating: rev['rating'] as int,
                        containsSpoiler: rev['spoiler'] as bool,
                        hideSpoilerByDefault: widget.hideSpoilersByDefault,
                        reactions: reactions,
                        onReact: (key) {
                          setState(() {
                            reactions[key] = (reactions[key] ?? 0) + 1;
                          });
                        },
                      );
                    }),
                    if (!_showAllReviews && _reviews.length > 2)
                      Center(
                        child: TextButton.icon(
                          onPressed: () =>
                              setState(() => _showAllReviews = true),
                          icon: Icon(
                            Icons.keyboard_arrow_down,
                            color: colors.textMuted,
                          ),
                          label: Text(
                            'view more',
                            style: TextStyle(color: colors.textMuted),
                          ),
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
