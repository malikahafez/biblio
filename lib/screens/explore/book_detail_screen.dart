import 'package:biblio/widgets/biblio_network_image.dart';
import 'package:biblio/widgets/primary_button.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../services/serial_importer_and_delivery_service.dart';
import '../../services/spoiler_detection_service.dart';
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
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;
  bool _isSubscribing = false;
  late bool _isSubscribed = widget.isAlreadySubscribed;
  bool _showAllReviews = false;
  bool _streamsInitialized = false;

  late final AuthFirestoreService _authService;
  late final String _uid;
  late final Stream _userProfileStream;
  late final Stream _bookDetailStream;
  late final Stream _userProgressStream;
  late final Stream _bookReviewsStream;
  late final Stream _usersStream;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_streamsInitialized) {
      _streamsInitialized = true;
      _authService = context.read<AuthFirestoreService>();
      _uid = _authService.currentFirebaseUser?.uid ?? '';
      _userProfileStream = _authService.streamUserProfile(_uid);
      _bookDetailStream = _authService.streamBookDetail(widget.bookId);
      _userProgressStream = _authService.streamUserSerialProgress(_uid);
      _bookReviewsStream = _authService.streamBookReviews(widget.bookId);
      _usersStream = _authService.streamUsersList();
    }
  }

  @override
  void didUpdateWidget(covariant BookDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isAlreadySubscribed != oldWidget.isAlreadySubscribed) {
      _isSubscribed = widget.isAlreadySubscribed;
    }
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

  void _shareBookLink() {
    final link = 'https://biblio.app/book/${widget.bookId}';
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Book link copied: $link')));
  }

  String _formatReviewDate(dynamic rawCreatedAt, dynamic fallbackDate) {
    if (rawCreatedAt is Timestamp) {
      final dt = rawCreatedAt.toDate();
      final dd = dt.day.toString().padLeft(2, '0');
      final mm = dt.month.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      return '$dd/$mm/${dt.year} $hh:$min';
    }
    if (fallbackDate is String && fallbackDate.isNotEmpty) {
      return fallbackDate;
    }
    return '';
  }

  Future<void> _handleSubscribePressed({
    required bool currentlySubscribed,
    required bool isPremiumUser,
  }) async {
    if (_isSubscribing || currentlySubscribed) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;

    setState(() => _isSubscribing = true);
    try {
      final serialService = context.read<SerialImporterAndDeliveryService>();
      final allowed = await _authService.canSubscribeToMoreSerials(uid);
      if (!allowed) {
        if (mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Serial Limit Reached'),
              content: const Text(
                'Free accounts can subscribe to up to ${FreemiumLimits.maxFreeActiveSerials} active serials simultaneously. Complete or remove a serial, or upgrade to Premium for unlimited subscriptions.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            ),
          );
        }
        return;
      }

      await serialService.subscribeToSerial(
        uid: uid,
        bookId: widget.bookId,
        isPremiumUser: isPremiumUser,
      );

      if (mounted) {
        setState(() => _isSubscribed = true);
        widget.onSubscriptionChanged?.call(true);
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

  Future<void> _handleAddToTbrPressed(String uid) async {
    if (widget.onAddToTbr != null) {
      widget.onAddToTbr!.call();
      return;
    }
    if (uid.isEmpty) return;

    final newListController = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add to TBR List'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SizedBox(
            width: double.maxFinite,
            child: StreamBuilder(
              stream: _authService.streamUserTbrLists(uid),
              builder: (context, snap) {
                final lists = (snap.data as List?) ?? const [];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (lists.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text('No TBR lists yet. Create one below:'),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: lists.length,
                          itemBuilder: (_, idx) {
                            final list = lists[idx] as Map;
                            final listId = (list['id'] as String?) ?? '';
                            final listName =
                                (list['name'] as String?) ?? 'Untitled List';
                            final bookIds =
                                (list['bookIds'] as List?) ?? const [];
                            final alreadyInList = bookIds
                                .map((e) => e.toString())
                                .contains(widget.bookId);

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(listName),
                              trailing: Icon(
                                alreadyInList
                                    ? Icons.check_circle
                                    : Icons.add_circle_outline,
                              ),
                              onTap: () async {
                                await _authService.addBookToTbrList(
                                  uid: uid,
                                  listId: listId,
                                  bookId: widget.bookId,
                                );
                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(this.context)
                                      .showSnackBar(
                                        SnackBar(
                                          content: Text('Added to "$listName"'),
                                        ),
                                      );
                                }
                              },
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: newListController,
                      decoration: const InputDecoration(
                        hintText: 'Or create a new TBR list...',
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newName = newListController.text.trim();
              if (newName.isNotEmpty) {
                await _authService.createUserTbrList(uid: uid, name: newName);
                newListController.clear();
              }
            },
            child: const Text('Create List'),
          ),
        ],
      ),
    );
  }

  Future _openWriteReviewDialog({
    required String uid,
    required String reviewerName,
  }) async {
    if (uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to write a review.')),
      );
      return;
    }

    final textController = TextEditingController();
    int selectedRating = 5;
    bool manualSpoiler = false;
    bool isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('Write a Review'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rating ($selectedRating / 5)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    children: List.generate(5, (i) {
                      final starValue = i + 1;
                      final active = starValue <= selectedRating;
                      return IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: isSubmitting
                            ? null
                            : () => setDialogState(
                                () => selectedRating = starValue,
                              ),
                        icon: Icon(
                          active
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: active
                              ? Theme.of(dialogCtx).colorScheme.primary
                              : null,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: textController,
                    maxLines: 4,
                    enabled: !isSubmitting,
                    decoration: const InputDecoration(
                      hintText: 'Share your thoughts on this serial...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Contains spoilers'),
                      value: manualSpoiler,
                      onChanged: isSubmitting
                          ? null
                          : (val) => setDialogState(() => manualSpoiler = val),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final reviewText = textController.text.trim();
                      if (reviewText.isEmpty) return;
                      setDialogState(() => isSubmitting = true);
                      try {
                        bool detectedSpoiler = manualSpoiler;
                        if (!detectedSpoiler) {
                          try {
                            final spoilerService =
                                Provider.of<SpoilerDetectionService>(
                                  context,
                                  listen: false,
                                );
                            detectedSpoiler = await spoilerService
                                .isSpoiler(reviewText)
                                .timeout(
                                  const Duration(seconds: 3),
                                  onTimeout: () => false,
                                );
                          } catch (_) {
                            detectedSpoiler = false;
                          }
                        }

                        await _authService.createBookReview(
                          bookId: widget.bookId,
                          reviewerId: uid,
                          reviewerName: reviewerName,
                          reviewText: reviewText,
                          rating: selectedRating,
                          containsSpoiler: detectedSpoiler,
                        );

                        if (dialogCtx.mounted) {
                          Navigator.pop(dialogCtx);
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                detectedSpoiler
                                    ? 'Review posted and flagged for spoilers.'
                                    : 'Review posted!',
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (dialogCtx.mounted) {
                          setDialogState(() => isSubmitting = false);
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Could not post review: $e'),
                            ),
                          );
                        }
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Post Review'),
            ),
          ],
        ),
      ),
    );

    textController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return StreamBuilder(
      stream: _userProfileStream,
      builder: (context, userSnap) {
        final user = userSnap.data as AppUser?;
        final isPremiumUser = user?.subscriptionStatus == 'premium';
        final effectiveHideSpoilers =
            user?.hideSpoilersByDefault ?? widget.hideSpoilersByDefault;

        return StreamBuilder(
          stream: _bookDetailStream,
          builder: (context, bookSnap) {
            final dbBook = bookSnap.data as BookModel?;
            final displayTitle = dbBook?.title ?? widget.title;
            final displayAuthor = dbBook?.author ?? widget.author;
            final displayReleaseYear =
                dbBook?.releaseYear ?? widget.releaseYear;
            final displayTotalIssues =
                dbBook?.totalIssues ?? widget.totalIssues;
            final displaySummary = dbBook?.summary ?? widget.summary;
            final displayCoverUrl = dbBook?.coverUrl ?? widget.coverUrl;

            return StreamBuilder(
              stream: _userProgressStream,
              builder: (context, progSnap) {
                final progList = (progSnap.data as List?) ?? const [];
                final subscribedInDb = progList.any(
                  (p) => (p as SerialProgressModel).bookId == widget.bookId,
                );
                final effectiveSubscribed = _isSubscribed || subscribedInDb;

                return StreamBuilder(
                  stream: _usersStream,
                  builder: (context, usersSnap) {
                    final allUsers = (usersSnap.data as List?) ?? const [];
                    final Map<String, AppUser> userById = {
                      for (final u in allUsers) (u as AppUser).uid: u,
                    };

                    return StreamBuilder(
                      stream: _bookReviewsStream,
                      builder: (context, reviewsSnap) {
                        final allReviews =
                            (reviewsSnap.data as List?) ?? const [];
                        final visibleReviews = _showAllReviews
                            ? allReviews
                            : allReviews.take(2).toList();
                        final bool hasAlreadyReviewed =
                            _uid.isNotEmpty &&
                            allReviews.any((item) {
                              final m = item as Map;
                              final revOwner =
                                  (m['reviewerId'] as String?) ??
                                  (m['userId'] as String?) ??
                                  (m['id'] as String?) ??
                                  '';
                              return revOwner == _uid;
                            });

                        final reviewerName =
                            (user?.username.isNotEmpty ?? false)
                            ? user!.username
                            : ((user?.fullName.isNotEmpty ?? false)
                                  ? user!.fullName
                                  : 'Reader');

                        final double avgRating;
                        if ((dbBook?.ratingCount ?? 0) > 0) {
                          avgRating = dbBook!.rating;
                        } else if (allReviews.isNotEmpty) {
                          final totalStars = allReviews.fold<double>(
                            0.0,
                            (sm, item) =>
                                sm +
                                (((item as Map)['rating'] as num?)
                                        ?.toDouble() ??
                                    5.0),
                          );
                          avgRating = totalStars / allReviews.length;
                        } else {
                          avgRating = 0.0;
                        }

                        return Scaffold(
                          body: SafeArea(
                            child: Column(
                              children: [
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeInOut,
                                  child: _showChrome
                                      ? PageTopBar(
                                          showBackButton: true,
                                          trailingAction: IconButton(
                                            icon: Icon(
                                              Icons.send_outlined,
                                              size: 22,
                                              color: colorScheme.onSurface,
                                            ),
                                            onPressed: _shareBookLink,
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (context, constraints) {
                                      final width = constraints.maxWidth;
                                      final height = constraints.maxHeight;

                                      final isCompactPhone = width < 380;
                                      final isTablet =
                                          width >= 600 && width < 720;
                                      final isWide = width >= 720;
                                      final isShortViewport = height < 520;

                                      final horizontalPadding = isWide
                                          ? 32.0
                                          : isTablet
                                          ? 32.0
                                          : isCompactPhone
                                          ? 16.0
                                          : 22.0;
                                      final verticalPadding =
                                          isShortViewport || isCompactPhone
                                          ? 12.0
                                          : 20.0;

                                      final coverWidth = isCompactPhone
                                          ? 122.0
                                          : isShortViewport
                                          ? 136.0
                                          : isTablet || isWide
                                          ? 186.0
                                          : 162.0;
                                      final coverHeight = (coverWidth * 4 / 3)
                                          .roundToDouble();
                                      final titleFontSize = isCompactPhone
                                          ? 19.0
                                          : isShortViewport
                                          ? 20.0
                                          : isWide
                                          ? 24.0
                                          : 22.0;

                                      final bookOverviewSection = Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                child: Container(
                                                  width: coverWidth,
                                                  height: coverHeight,
                                                  color: colors.surfaceCard,
                                                  child:
                                                      (displayCoverUrl !=
                                                              null &&
                                                          displayCoverUrl
                                                              .isNotEmpty)
                                                      ? BiblioNetworkImage(
                                                          imageUrl:
                                                              displayCoverUrl,
                                                          width: coverWidth,
                                                          height: coverHeight,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                10,
                                                              ),
                                                          fallbackIcon: Icons
                                                              .menu_book_rounded,
                                                          fallbackLabel:
                                                              displayTitle,
                                                        )
                                                      : Icon(
                                                          Icons
                                                              .menu_book_rounded,
                                                          size: 42,
                                                          color:
                                                              colors.textMuted,
                                                        ),
                                                ),
                                              ),
                                              SizedBox(
                                                width: isCompactPhone ? 14 : 18,
                                              ),
                                              Expanded(
                                                child: Column(
                                                  children: [
                                                    Text(
                                                      displayTitle,
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: TextStyle(
                                                        fontSize: titleFontSize,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color:
                                                            colorScheme.primary,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Text(
                                                      '$displayAuthor • $displayReleaseYear',
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: TextStyle(
                                                        fontSize: isCompactPhone
                                                            ? 13
                                                            : 14,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: colorScheme
                                                            .onSurface,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '$displayTotalIssues issues',
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: colors.textMuted,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 12),
                                                    SizedBox(
                                                      width: double.infinity,
                                                      height: isShortViewport
                                                          ? 38
                                                          : 42,
                                                      child: PrimaryButton(
                                                        onPressed: () =>
                                                            _handleSubscribePressed(
                                                              currentlySubscribed:
                                                                  effectiveSubscribed,
                                                              isPremiumUser:
                                                                  isPremiumUser,
                                                            ),
                                                        isLoading:
                                                            _isSubscribing,
                                                        text:
                                                            effectiveSubscribed
                                                            ? 'Subscribed'
                                                            : 'Subscribe',
                                                      ),
                                                    ),
                                                    const SizedBox(height: 8),
                                                    SizedBox(
                                                      height: isShortViewport
                                                          ? 34
                                                          : 36,
                                                      child: OutlinedButton.icon(
                                                        onPressed: () =>
                                                            _handleAddToTbrPressed(
                                                              _uid,
                                                            ),
                                                        icon: const Icon(
                                                          Icons.bookmark_border,
                                                          size: 18,
                                                        ),
                                                        label: const Text(
                                                          'TBR',
                                                        ),
                                                        style: OutlinedButton.styleFrom(
                                                          backgroundColor:
                                                              colors
                                                                  .surfaceCard,
                                                          foregroundColor:
                                                              colors.textMuted,
                                                          side: BorderSide.none,
                                                          shape: RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  8,
                                                                ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          SizedBox(
                                            height: isShortViewport ? 14 : 20,
                                          ),
                                          Text(
                                            displaySummary,
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: colors.textMuted,
                                              height: 1.45,
                                            ),
                                          ),
                                        ],
                                      );

                                      final reviewsSection = Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    'reviews',
                                                    style: TextStyle(
                                                      fontSize: 15,
                                                      color: colors.textMuted,
                                                    ),
                                                  ),
                                                  if (allReviews
                                                      .isNotEmpty) ...[
                                                    const SizedBox(width: 10),
                                                    Icon(
                                                      Icons.star_rounded,
                                                      size: 16,
                                                      color:
                                                          colorScheme.primary,
                                                    ),
                                                    const SizedBox(width: 3),
                                                    Text(
                                                      '${avgRating.toStringAsFixed(1)} (${allReviews.length})',
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: colorScheme
                                                            .onSurface,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              TextButton.icon(
                                                onPressed: hasAlreadyReviewed
                                                    ? null
                                                    : () =>
                                                          _openWriteReviewDialog(
                                                            uid: _uid,
                                                            reviewerName:
                                                                reviewerName,
                                                          ),
                                                icon: Icon(
                                                  hasAlreadyReviewed
                                                      ? Icons
                                                            .check_circle_outline_rounded
                                                      : Icons
                                                            .rate_review_outlined,
                                                  size: 16,
                                                ),
                                                label: Text(
                                                  hasAlreadyReviewed
                                                      ? 'Reviewed'
                                                      : 'Write review',
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          if (visibleReviews.isEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 12,
                                                  ),
                                              child: Text(
                                                'No reviews yet for this book.',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: colors.textMuted,
                                                ),
                                              ),
                                            )
                                          else
                                            ...List.generate(
                                              visibleReviews.length,
                                              (idx) {
                                                final rev =
                                                    visibleReviews[idx] as Map;
                                                final reviewId =
                                                    (rev['id'] as String?) ??
                                                    '';
                                                final revUserId =
                                                    (rev['reviewerId']
                                                        as String?) ??
                                                    (rev['userId']
                                                        as String?) ??
                                                    '';
                                                final reviewerUser =
                                                    userById[revUserId];
                                                final liveReviewerName =
                                                    (reviewerUser
                                                            ?.username
                                                            .isNotEmpty ??
                                                        false)
                                                    ? reviewerUser!.username
                                                    : ((rev['reviewerName']
                                                              as String?) ??
                                                          (rev['name']
                                                              as String?) ??
                                                          'Reader');
                                                final liveReviewerAvatarUrl =
                                                    (reviewerUser
                                                            ?.profileImageUrl
                                                            .isNotEmpty ??
                                                        false)
                                                    ? reviewerUser!
                                                          .profileImageUrl
                                                    : (rev['reviewerAvatarUrl']
                                                              as String?) ??
                                                          (rev['authorAvatarUrl']
                                                              as String?);

                                                final rawReactions =
                                                    (rev['reactions']
                                                        as Map?) ??
                                                    const {};
                                                final reactions = rawReactions
                                                    .map(
                                                      (k, v) => MapEntry(
                                                        k.toString(),
                                                        (v as num?)?.toInt() ??
                                                            0,
                                                      ),
                                                    );
                                                final userReactions =
                                                    (rev['userReactions']
                                                        as Map?) ??
                                                    const {};
                                                final selectedReaction =
                                                    _uid.isNotEmpty
                                                    ? (userReactions[_uid]
                                                              ?.toString() ??
                                                          '')
                                                    : (rev['selectedReaction']
                                                              ?.toString() ??
                                                          '');

                                                return ReviewCard(
                                                  reviewerName:
                                                      liveReviewerName,
                                                  avatarUrl:
                                                      liveReviewerAvatarUrl,
                                                  formattedDate:
                                                      _formatReviewDate(
                                                        rev['createdAt'],
                                                        rev['date'],
                                                      ),
                                                  reviewText:
                                                      (rev['reviewText']
                                                          as String?) ??
                                                      (rev['text']
                                                          as String?) ??
                                                      '',
                                                  rating:
                                                      (rev['rating'] as num?)
                                                          ?.toInt() ??
                                                      5,
                                                  containsSpoiler:
                                                      (rev['containsSpoiler']
                                                          as bool?) ??
                                                      (rev['spoiler']
                                                          as bool?) ??
                                                      false,
                                                  hideSpoilerByDefault:
                                                      effectiveHideSpoilers,
                                                  reactions: reactions,
                                                  selectedReaction:
                                                      selectedReaction
                                                          .isNotEmpty
                                                      ? selectedReaction
                                                      : null,
                                                  onReact: (key) {
                                                    if (reviewId.isNotEmpty) {
                                                      _authService
                                                          .reactToBookReview(
                                                            bookId:
                                                                widget.bookId,
                                                            reviewId: reviewId,
                                                            reactionKey: key,
                                                          );
                                                    }
                                                  },
                                                );
                                              },
                                            ),
                                          if (!_showAllReviews &&
                                              allReviews.length > 2)
                                            Center(
                                              child: TextButton.icon(
                                                onPressed: () => setState(
                                                  () => _showAllReviews = true,
                                                ),
                                                icon: Icon(
                                                  Icons.keyboard_arrow_down,
                                                  color: colors.textMuted,
                                                ),
                                                label: Text(
                                                  'view more',
                                                  style: TextStyle(
                                                    color: colors.textMuted,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      );

                                      return SingleChildScrollView(
                                        controller: _scrollController,
                                        padding: EdgeInsets.symmetric(
                                          horizontal: horizontalPadding,
                                          vertical: verticalPadding,
                                        ),
                                        child: Center(
                                          child: isWide
                                              ? ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                        maxWidth: 1120,
                                                      ),
                                                  child: Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Expanded(
                                                        flex: 5,
                                                        child:
                                                            bookOverviewSection,
                                                      ),
                                                      const SizedBox(width: 28),
                                                      Expanded(
                                                        flex: 5,
                                                        child: reviewsSection,
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              : ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                        maxWidth: 680,
                                                      ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      bookOverviewSection,
                                                      const SizedBox(
                                                        height: 16,
                                                      ),
                                                      Divider(
                                                        color: colorScheme
                                                            .outlineVariant,
                                                      ),
                                                      const SizedBox(
                                                        height: 10,
                                                      ),
                                                      reviewsSection,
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
      },
    );
  }
}
