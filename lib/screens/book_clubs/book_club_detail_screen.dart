import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../services/spoiler_detection_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/current_serial_card.dart';
import '../../widgets/discussion_post_card.dart';
import '../../widgets/page_top_bar.dart';

class BookClubDetailScreen extends StatefulWidget {
  final String clubId;
  final String clubName;
  final String bookId;
  final String bookTitle;
  final String? bookCoverUrl;
  final double readingProgress;
  final bool hideSpoilersByDefault;
  final DiscussionPostCard? latestPost;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenReader;
  final VoidCallback onSeeAllDiscussions;
  final Function(String? replyToAuthor) onStartReply;

  const BookClubDetailScreen({
    super.key,
    required this.clubId,
    required this.clubName,
    required this.bookId,
    required this.bookTitle,
    this.bookCoverUrl,
    required this.readingProgress,
    this.hideSpoilersByDefault = true,
    this.latestPost,
    required this.onOpenSettings,
    required this.onOpenReader,
    required this.onSeeAllDiscussions,
    required this.onStartReply,
  });

  @override
  State<BookClubDetailScreen> createState() => _BookClubDetailScreenState();
}

class _BookClubDetailScreenState extends State<BookClubDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;
  bool _streamsInitialized = false;
  late final AuthFirestoreService _authService;
  late final String _uid;
  late final Stream _userProfileStream;
  late final Stream _clubDetailStream;
  late final Stream _booksStream;
  late final Stream _userProgressStream;
  late final Stream _latestPostStream;
  late final Stream _usersStream;
  final Map<String, Stream> _commentStreams = {};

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
      _clubDetailStream = _authService.streamClubDetail(widget.clubId);
      _booksStream = _authService.streamBooks();
      _userProgressStream = _authService.streamUserSerialProgress(_uid);
      _latestPostStream = _authService.streamClubPosts(widget.clubId, limit: 1);
      _usersStream = _authService.streamUsersList();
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

  Stream _getCommentsStream(String postId) {
    return _commentStreams.putIfAbsent(
      postId,
      () => _authService.streamPostComments(widget.clubId, postId),
    );
  }

  void _handleBackFromClubDetail() {
    if (context.canPop()) {
      context.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/clubs');
    }
  }

  String _formatPostDate(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${dt.year} $hh:$min';
  }

  Future<bool> _detectSpoiler(String text, {bool manualFlag = false}) async {
    if (manualFlag) return true;
    try {
      final spoilerService = context.read<SpoilerDetectionService>();
      return await spoilerService
          .isSpoiler(text)
          .timeout(const Duration(seconds: 3), onTimeout: () => false);
    } catch (_) {
      return false;
    }
  }

  Future<void> _openReplyComposer({
    required String authorName,
    required String postId,
    String? replyToAuthor,
    required bool isClubEnded,
  }) async {
    if (isClubEnded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This book club has ended. New replies are locked.'),
        ),
      );
      return;
    }

    final controller = TextEditingController();
    bool manualSpoiler = false;
    bool isSending = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    replyToAuthor != null
                        ? 'Reply to @$replyToAuthor'
                        : 'Add a comment',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    maxLines: 3,
                    enabled: !isSending,
                    decoration: const InputDecoration(
                      hintText: 'Write your thoughts...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Contains spoilers'),
                      value: manualSpoiler,
                      onChanged: isSending
                          ? null
                          : (val) => setSheetState(() => manualSpoiler = val),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton(
                      onPressed: isSending
                          ? null
                          : () async {
                              final text = controller.text.trim();
                              if (text.isEmpty) return;
                              setSheetState(() => isSending = true);
                              try {
                                final detectedSpoiler = await _detectSpoiler(
                                  text,
                                  manualFlag: manualSpoiler,
                                );
                                if (_uid.isNotEmpty) {
                                  await _authService
                                      .addPostComment(
                                        clubId: widget.clubId,
                                        postId: postId,
                                        authorId: _uid,
                                        authorName: authorName,
                                        replyToAuthor: replyToAuthor,
                                        commentText: text,
                                        containsSpoiler: detectedSpoiler,
                                      )
                                      .timeout(const Duration(seconds: 10));
                                }
                                widget.onStartReply(replyToAuthor);
                                if (sheetCtx.mounted) {
                                  FocusScope.of(sheetCtx).unfocus();
                                  Navigator.pop(sheetCtx);
                                }
                              } catch (e) {
                                if (sheetCtx.mounted) {
                                  setSheetState(() => isSending = false);
                                }
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Could not add comment: $e'),
                                    ),
                                  );
                                }
                              }
                            },
                      child: isSending
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Send'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Future.delayed(const Duration(milliseconds: 300), controller.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return StreamBuilder(
      stream: _userProfileStream,
      builder: (context, userSnap) {
        final user = userSnap.data as AppUser?;
        final effectiveHideSpoilers =
            user?.hideSpoilersByDefault ?? widget.hideSpoilersByDefault;
        final currentUsername = (user?.username.isNotEmpty ?? false)
            ? user!.username
            : 'Member';

        return StreamBuilder(
          stream: _clubDetailStream,
          builder: (context, clubSnap) {
            final dbClub = clubSnap.data as BookClubModel?;
            final resolvedClubName = (dbClub?.name.isNotEmpty ?? false)
                ? dbClub!.name
                : widget.clubName;
            final resolvedBookId = (dbClub?.bookId.isNotEmpty ?? false)
                ? dbClub!.bookId
                : widget.bookId;
            final resolvedBookTitle = (dbClub?.bookTitle.isNotEmpty ?? false)
                ? dbClub!.bookTitle
                : widget.bookTitle;
            final isClubEnded = dbClub?.isEnded ?? false;

            return StreamBuilder(
              stream: _booksStream,
              builder: (context, booksSnap) {
                final allBooks = (booksSnap.data as List?) ?? const [];
                final matchedBooks = allBooks
                    .where((b) => (b as BookModel).id == resolvedBookId)
                    .toList();
                final dbBook = matchedBooks.isNotEmpty
                    ? matchedBooks.first as BookModel
                    : null;
                // final resolvedCoverUrl =
                //     (dbClub?.coverUrl != null && dbClub!.coverUrl!.isNotEmpty)
                //         ? dbClub.coverUrl
                //         : (dbBook?.coverUrl ?? widget.bookCoverUrl);
                final resolvedCoverUrl = (dbBook?.coverUrl ?? widget.bookCoverUrl);

                return StreamBuilder(
                  stream: _userProgressStream,
                  builder: (context, progSnap) {
                    final progList = (progSnap.data as List?) ?? const [];
                    final matchedProg = progList
                        .where(
                          (p) =>
                              (p as SerialProgressModel).bookId ==
                              resolvedBookId,
                        )
                        .toList();
                    final resolvedProgress = matchedProg.isNotEmpty
                        ? (matchedProg.first as SerialProgressModel).progress
                        : widget.readingProgress;

                    return StreamBuilder(
                      stream: _usersStream,
                      builder: (context, usersSnap) {
                        final allUsers = (usersSnap.data as List?) ?? const [];
                        final Map<String, AppUser> userById = {
                          for (final u in allUsers) (u as AppUser).uid: u,
                        };

                        return StreamBuilder(
                          stream: _latestPostStream,
                          builder: (context, postsSnap) {
                            final posts =
                                (postsSnap.data as List?) ?? const [];
                            final newestPost = posts.isNotEmpty
                                ? posts.first as DiscussionPostModel
                                : null;

                            Widget buildLatestPostCard(List formattedReplies) {
                              final p = newestPost!;
                              final authorUser = userById[p.authorId];
                              final liveAvatarUrl =
                                  (authorUser?.profileImageUrl.isNotEmpty ??
                                          false)
                                      ? authorUser!.profileImageUrl
                                      : p.authorAvatarUrl;
                              final liveAuthorName =
                                  (authorUser?.username.isNotEmpty ?? false)
                                      ? authorUser!.username
                                      : p.authorName;

                              return DiscussionPostCard(
                                postId: p.id,
                                authorName: liveAuthorName,
                                authorAvatarUrl: liveAvatarUrl,
                                formattedDate: _formatPostDate(p.createdAt),
                                bodyText: p.bodyText,
                                containsSpoiler: p.containsSpoiler,
                                hideSpoilerByDefault: effectiveHideSpoilers,
                                commentCount: formattedReplies.length,
                                postReactions: p.reactions,
                                replies: formattedReplies,
                                onReactPost: (reactionKey) {
                                  _authService.reactToClubPost(
                                    clubId: widget.clubId,
                                    postId: p.id,
                                    reactionKey: reactionKey,
                                  );
                                },
                                onReactComment: (commentId, reactionKey) {
                                  _authService.reactToPostComment(
                                    clubId: widget.clubId,
                                    postId: p.id,
                                    commentId: commentId,
                                    reactionKey: reactionKey,
                                  );
                                },
                                onReply: (replyToAuthor) {
                                  _openReplyComposer(
                                    authorName: currentUsername,
                                    postId: p.id,
                                    replyToAuthor: replyToAuthor,
                                    isClubEnded: isClubEnded,
                                  );
                                },
                              );
                            }

                            final Widget? postWidget;
                            if (newestPost != null) {
                              postWidget = StreamBuilder(
                                stream: _getCommentsStream(newestPost.id),
                                builder: (context, commentsSnap) {
                                  final rawComments =
                                      (commentsSnap.data as List?) ?? const [];
                                  final formattedReplies = rawComments.map((
                                    item,
                                  ) {
                                    final c = item as Map;
                                    final createdAt = c['createdAt'];
                                    final formattedDate = createdAt is Timestamp
                                        ? _formatPostDate(
                                            createdAt.toDate(),
                                          )
                                        : '';
                                    final commentAuthorId =
                                        (c['authorId'] as String?) ?? '';
                                    final commentAuthor =
                                        userById[commentAuthorId];
                                    final liveReplyAuthor =
                                        (commentAuthor?.username.isNotEmpty ??
                                                false)
                                            ? commentAuthor!.username
                                            : ((c['authorName'] as String?) ??
                                                'Member');
                                    return <String, dynamic>{
                                      'id': (c['id'] as String?) ?? '',
                                      'authorName': liveReplyAuthor,
                                      'replyToAuthor':
                                          c['replyToAuthor'] as String?,
                                      'bodyText':
                                          (c['bodyText'] as String?) ?? '',
                                      'containsSpoiler':
                                          (c['containsSpoiler'] as bool?) ??
                                              false,
                                      'formattedDate': formattedDate,
                                      'reactions':
                                          (c['reactions'] as Map?) ?? const {},
                                    };
                                  }).toList();
                                  return buildLatestPostCard(formattedReplies);
                                },
                              );
                            } else {
                              postWidget = widget.latestPost;
                            }

                            final currentIssue = matchedProg.isNotEmpty
                                ? (matchedProg.first as SerialProgressModel)
                                    .currentIssue
                                : 1;

                            void handleOpenReader() {
                              if (resolvedBookId.isNotEmpty) {
                                context.push(
                                  '/reader/$resolvedBookId?issue=$currentIssue',
                                );
                              } else {
                                widget.onOpenReader();
                              }
                            }

                            return PopScope(
                              canPop: false,
                              onPopInvokedWithResult: (didPop, _) {
                                if (didPop) return;
                                _handleBackFromClubDetail();
                              },
                              child: Scaffold(
                                body: SafeArea(
                                  child: Column(
                                    children: [
                                      AnimatedSize(
                                        duration:
                                            const Duration(milliseconds: 220),
                                        curve: Curves.easeInOut,
                                        child: _showChrome
                                            ? PageTopBar(
                                                showBackButton: true,
                                                onBackPressed:
                                                    _handleBackFromClubDetail,
                                                trailingAction: IconButton(
                                                  icon: Icon(
                                                    Icons.settings_outlined,
                                                    size: 26,
                                                    color:
                                                        colorScheme.onSurface,
                                                  ),
                                                  onPressed:
                                                      widget.onOpenSettings,
                                                ),
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                      Expanded(
                                        child: LayoutBuilder(
                                          builder: (context, constraints) {
                                            final width = constraints.maxWidth;
                                            final height =
                                                constraints.maxHeight;

                                            final isCompactPhone = width < 380;
                                            final isTablet =
                                                width >= 600 && width < 840;
                                            final isWide = width >= 840;
                                            final isShortViewport =
                                                height < 520;

                                            final horizontalPadding = isWide
                                                ? 40.0
                                                : isTablet
                                                    ? 36.0
                                                    : isCompactPhone
                                                        ? 16.0
                                                        : 24.0;
                                            final verticalPadding =
                                                isShortViewport ||
                                                        isCompactPhone
                                                    ? 12.0
                                                    : 18.0;
                                            final titleFontSize =
                                                isShortViewport
                                                    ? 22.0
                                                    : isWide
                                                        ? 28.0
                                                        : isCompactPhone
                                                            ? 22.0
                                                            : 26.0;
                                            final sectionFontSize =
                                                isShortViewport
                                                    ? 19.0
                                                    : isWide
                                                        ? 24.0
                                                        : isCompactPhone
                                                            ? 20.0
                                                            : 24.0;

                                            final clubHeaderAndBook = Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: isWide
                                                  ? CrossAxisAlignment.start
                                                  : CrossAxisAlignment.center,
                                              children: [
                                                Text(
                                                  resolvedClubName,
                                                  textAlign: isWide
                                                      ? TextAlign.start
                                                      : TextAlign.center,
                                                  style: TextStyle(
                                                    fontSize: titleFontSize,
                                                    fontWeight: FontWeight.bold,
                                                    color: colorScheme.primary,
                                                  ),
                                                ),
                                                SizedBox(
                                                  height: isShortViewport ||
                                                          isCompactPhone
                                                      ? 12
                                                      : 18,
                                                ),
                                                CurrentSerialCard(
                                                  bookTitle: resolvedBookTitle,
                                                  coverUrl: resolvedCoverUrl,
                                                  progress: resolvedProgress,
                                                  onTap: handleOpenReader,
                                                  onAddNewSerial:
                                                      handleOpenReader,
                                                ),
                                              ],
                                            );

                                            final discussionSection = Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: isWide
                                                  ? CrossAxisAlignment.start
                                                  : CrossAxisAlignment.center,
                                              children: [
                                                Text(
                                                  'Discussion',
                                                  style: TextStyle(
                                                    fontSize: sectionFontSize,
                                                    fontWeight: FontWeight.bold,
                                                    color: colorScheme.primary,
                                                  ),
                                                ),
                                                SizedBox(
                                                  height: isShortViewport ||
                                                          isCompactPhone
                                                      ? 8
                                                      : 14,
                                                ),
                                                if (isClubEnded) ...[
                                                  Container(
                                                    width: double.infinity,
                                                    margin:
                                                        const EdgeInsets.only(
                                                      bottom: 12,
                                                    ),
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 14,
                                                      vertical: 10,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: colors.surfaceCard,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        10,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      'This book club has ended. Discussions are read-only.',
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: colors.textMuted,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                if (postWidget != null)
                                                  postWidget
                                                else
                                                  Container(
                                                    width: double.infinity,
                                                    padding:
                                                        const EdgeInsets.all(
                                                      20,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: colors.surfaceCard,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        12,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      'No discussion posts yet.',
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: TextStyle(
                                                        color: colors.textMuted,
                                                      ),
                                                    ),
                                                  ),
                                                Align(
                                                  alignment:
                                                      Alignment.centerRight,
                                                  child: TextButton(
                                                    onPressed: widget
                                                        .onSeeAllDiscussions,
                                                    child: Text(
                                                      'see all',
                                                      style: TextStyle(
                                                        fontSize: 13,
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
                                                          maxWidth: 1080,
                                                        ),
                                                        child: Row(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Expanded(
                                                              flex: 4,
                                                              child:
                                                                  clubHeaderAndBook,
                                                            ),
                                                            const SizedBox(
                                                              width: 32,
                                                            ),
                                                            Expanded(
                                                              flex: 6,
                                                              child:
                                                                  discussionSection,
                                                            ),
                                                          ],
                                                        ),
                                                      )
                                                    : ConstrainedBox(
                                                        constraints:
                                                            const BoxConstraints(
                                                          maxWidth: 640,
                                                        ),
                                                        child: Column(
                                                          children: [
                                                            clubHeaderAndBook,
                                                            SizedBox(
                                                              height: isShortViewport ||
                                                                      isCompactPhone
                                                                  ? 14
                                                                  : 22,
                                                            ),
                                                            discussionSection,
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