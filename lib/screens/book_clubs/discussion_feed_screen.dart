import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../services/spoiler_detection_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/discussion_post_card.dart';
import '../../widgets/page_top_bar.dart';

class DiscussionFeedScreen extends StatefulWidget {
  final String clubId;
  final bool isHost;
  final List posts;
  final ValueChanged? onCreatePost; // Host only
  final Function(String postId, String commentText, String? replyToAuthor)?
      onSubmitComment;
  final VoidCallback? onLoadOlderPosts;

  const DiscussionFeedScreen({
    super.key,
    required this.clubId,
    required this.isHost,
    this.posts = const [],
    this.onCreatePost,
    this.onSubmitComment,
    this.onLoadOlderPosts,
  });

  @override
  State<DiscussionFeedScreen> createState() => _DiscussionFeedScreenState();
}

class _DiscussionFeedScreenState extends State<DiscussionFeedScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;
  int _postLimit = 10;
  bool _streamsInitialized = false;
  late final AuthFirestoreService _authService;
  late final String _uid;
  late final Stream _userProfileStream;
  late final Stream _clubDetailStream;
  late final Stream _usersStream;
  late Stream _clubPostsStream;
  final Map<String, Stream> _commentStreams = {};

  // Prevents double-tap race conditions while Firestore transaction completes
  final Set<String> _inFlightReactions = {};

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
      _usersStream = _authService.streamUsersList();
      _clubPostsStream = _authService.streamClubPosts(
        widget.clubId,
        limit: _postLimit,
      );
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

  void _handleBackFromDiscussions() {
    if (context.canPop()) {
      context.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/clubs/${widget.clubId}');
    }
  }

  String _formatDateTime(DateTime dt) {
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

  Future<void> _togglePostReaction(String postId, String reactionKey) async {
    final lockKey = 'post:$postId';
    if (_uid.isEmpty || _inFlightReactions.contains(lockKey)) return;
    _inFlightReactions.add(lockKey);
    try {
      await _authService.reactToClubPost(
        clubId: widget.clubId,
        postId: postId,
        reactionKey: reactionKey,
        reactorUid: _uid,
      );
    } finally {
      _inFlightReactions.remove(lockKey);
    }
  }

  Future<void> _toggleCommentReaction(
    String postId,
    String commentId,
    String reactionKey,
  ) async {
    final lockKey = 'comment:$commentId';
    if (_uid.isEmpty || _inFlightReactions.contains(lockKey)) return;
    _inFlightReactions.add(lockKey);
    try {
      await _authService.reactToPostComment(
        clubId: widget.clubId,
        postId: postId,
        commentId: commentId,
        reactionKey: reactionKey,
        reactorUid: _uid,
      );
    } finally {
      _inFlightReactions.remove(lockKey);
    }
  }

  Future<void> _showNewHostPostDialog({
    required bool effectiveIsHost,
    required bool isClubEnded,
    required String authorName,
    String? authorAvatarUrl,
  }) async {
    if (isClubEnded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This book club has ended. New posts are locked.'),
        ),
      );
      return;
    }
    if (!effectiveIsHost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Only the book club host can create discussion posts.'),
        ),
      );
      return;
    }

    final controller = TextEditingController();
    bool containsSpoiler = false;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('New Discussion Post'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: controller,
                    maxLines: 4,
                    enabled: !isSaving,
                    decoration: const InputDecoration(
                      hintText: 'Share a discussion question or prompt...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Contains spoilers'),
                      value: containsSpoiler,
                      onChanged: isSaving
                          ? null
                          : (val) =>
                              setDialogState(() => containsSpoiler = val),
                    ),
                  ),
                ],
              ),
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
                      final text = controller.text.trim();
                      if (text.isEmpty) return;
                      setDialogState(() => isSaving = true);
                      try {
                        final detectedSpoiler = await _detectSpoiler(
                          text,
                          manualFlag: containsSpoiler,
                        );
                        await _authService
                            .createClubPost(
                              clubId: widget.clubId,
                              authorId: _uid,
                              authorName: authorName,
                              authorAvatarUrl: authorAvatarUrl,
                              bodyText: text,
                              containsSpoiler: detectedSpoiler,
                            )
                            .timeout(const Duration(seconds: 10));
                        widget.onCreatePost?.call(text);
                        if (dialogCtx.mounted) {
                          FocusScope.of(dialogCtx).unfocus();
                          Navigator.pop(dialogCtx);
                        }
                      } catch (e) {
                        if (dialogCtx.mounted) {
                          setDialogState(() => isSaving = false);
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Could not create post: $e'),
                            ),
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
                  : const Text('Post'),
            ),
          ],
        ),
      ),
    );

    Future.delayed(const Duration(milliseconds: 300), controller.dispose);
  }

  Future<void> _showCommentSheet({
    required bool isClubEnded,
    required String postId,
    String? replyToAuthor,
    required String authorName,
  }) async {
    if (isClubEnded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This book club has ended. New comments and replies are locked.',
          ),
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
      builder: (ctx) {
        return StatefulBuilder(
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
                            : (val) =>
                                setSheetState(() => manualSpoiler = val),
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
                                  widget.onSubmitComment?.call(
                                    postId,
                                    text,
                                    replyToAuthor,
                                  );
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
                                        content: Text(
                                          'Could not add comment: $e',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                        child: isSending
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Send'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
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
        final hideSpoilersByDefault = user?.hideSpoilersByDefault ?? true;
        final currentUsername = (user?.username.isNotEmpty ?? false)
            ? user!.username
            : 'Member';
        final currentAvatarUrl = (user?.profileImageUrl.isNotEmpty ?? false)
            ? user!.profileImageUrl
            : null;

        return StreamBuilder(
          stream: _clubDetailStream,
          builder: (context, clubSnap) {
            final dbClub = clubSnap.data as BookClubModel?;
            final effectiveIsHost =
                dbClub != null ? (dbClub.hostId == _uid) : widget.isHost;
            final isClubEnded = dbClub?.isEnded ?? false;

            return StreamBuilder(
              stream: _usersStream,
              builder: (context, usersSnap) {
                final allUsers = (usersSnap.data as List?) ?? const [];
                final Map<String, AppUser> userById = {
                  for (final u in allUsers) (u as AppUser).uid: u,
                };

                return StreamBuilder(
                  stream: _clubPostsStream,
                  builder: (context, postsSnap) {
                    final dbPosts = (postsSnap.data as List?) ?? const [];
                    final bool usingFallback =
                        dbPosts.isEmpty && widget.posts.isNotEmpty;
                    final int postCount =
                        usingFallback ? widget.posts.length : dbPosts.length;

                    return PopScope(
                      canPop: false,
                      onPopInvokedWithResult: (didPop, _) {
                        if (didPop) return;
                        _handleBackFromDiscussions();
                      },
                      child: Scaffold(
                        body: SafeArea(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.maxWidth;
                              final height = constraints.maxHeight;

                              final isCompactPhone = width < 380;
                              final isTablet = width >= 600 && width < 900;
                              final isDesktop = width >= 900;
                              final isShortViewport = height < 620;

                              final horizontalPadding = isDesktop
                                  ? 48.0
                                  : isTablet
                                      ? 36.0
                                      : isCompactPhone
                                          ? 16.0
                                          : 24.0;
                              final titleFontSize = isDesktop
                                  ? 28.0
                                  : isCompactPhone
                                      ? 22.0
                                      : 26.0;

                              return Column(
                                children: [
                                  AnimatedSize(
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeInOut,
                                    child: _showChrome
                                        ? PageTopBar(
                                            showBackButton: true,
                                            onBackPressed:
                                                _handleBackFromDiscussions,
                                            trailingAction: (effectiveIsHost &&
                                                    !isClubEnded)
                                                ? IconButton(
                                                    icon: Icon(
                                                      Icons.add,
                                                      size: 28,
                                                      color:
                                                          colorScheme.onSurface,
                                                    ),
                                                    onPressed: () =>
                                                        _showNewHostPostDialog(
                                                      effectiveIsHost:
                                                          effectiveIsHost,
                                                      isClubEnded: isClubEnded,
                                                      authorName:
                                                          currentUsername,
                                                      authorAvatarUrl:
                                                          currentAvatarUrl,
                                                    ),
                                                  )
                                                : const SizedBox(width: 48),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                  SizedBox(height: isShortViewport ? 8 : 14),
                                  Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: horizontalPadding,
                                    ),
                                    child: Text(
                                      'Discussion',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: titleFontSize,
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: isShortViewport ? 10 : 16),
                                  if (isClubEnded)
                                    Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 720,
                                        ),
                                        child: Container(
                                          width: double.infinity,
                                          margin: EdgeInsets.fromLTRB(
                                            horizontalPadding,
                                            0,
                                            horizontalPadding,
                                            12,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.surfaceCard,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Text(
                                            'This book club has ended. Discussions are read-only.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: colors.textMuted,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Expanded(
                                    child: ListView.builder(
                                      controller: _scrollController,
                                      padding: EdgeInsets.symmetric(
                                        horizontal: horizontalPadding,
                                      ),
                                      itemCount: postCount + 1,
                                      itemBuilder: (context, index) {
                                        Widget wrapFeedItem(Widget child) {
                                          return Center(
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 720,
                                              ),
                                              child: child,
                                            ),
                                          );
                                        }

                                        if (index == postCount) {
                                          return wrapFeedItem(
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 12,
                                              ),
                                              child: Column(
                                                children: [
                                                  if (postCount == 0)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                        bottom: 16,
                                                      ),
                                                      child: Text(
                                                        'No discussion posts yet.',
                                                        style: TextStyle(
                                                          color:
                                                              colors.textMuted,
                                                        ),
                                                      ),
                                                    ),
                                                  TextButton(
                                                    onPressed: () {
                                                      setState(() {
                                                        _postLimit += 10;
                                                        _clubPostsStream =
                                                            _authService
                                                                .streamClubPosts(
                                                          widget.clubId,
                                                          limit: _postLimit,
                                                        );
                                                      });
                                                      widget.onLoadOlderPosts
                                                          ?.call();
                                                    },
                                                    child: Text(
                                                      'older posts',
                                                      style: TextStyle(
                                                        color: colors.textMuted,
                                                      ),
                                                    ),
                                                  ),
                                                  Icon(
                                                    Icons.keyboard_arrow_down,
                                                    color: colors.textMuted,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        }

                                        if (usingFallback) {
                                          return wrapFeedItem(
                                            widget.posts[index] as Widget,
                                          );
                                        }

                                        final post = dbPosts[index]
                                            as DiscussionPostModel;
                                        final authorUser =
                                            userById[post.authorId];
                                        final liveAvatarUrl = (authorUser
                                                    ?.profileImageUrl
                                                    .isNotEmpty ??
                                                false)
                                            ? authorUser!.profileImageUrl
                                            : post.authorAvatarUrl;
                                        final liveAuthorName =
                                            (authorUser?.username.isNotEmpty ??
                                                    false)
                                                ? authorUser!.username
                                                : post.authorName;

                                        return wrapFeedItem(
                                          StreamBuilder(
                                            stream: _getCommentsStream(post.id),
                                            builder: (context, commentsSnap) {
                                              final rawComments =
                                                  (commentsSnap.data as List?) ??
                                                      const [];
                                              final formattedReplies =
                                                  rawComments.map((item) {
                                                final c = item as Map;
                                                final createdAt =
                                                    c['createdAt'];
                                                final formattedDate =
                                                    createdAt is Timestamp
                                                        ? _formatDateTime(
                                                            createdAt.toDate(),
                                                          )
                                                        : '';
                                                final commentAuthorId =
                                                    (c['authorId']
                                                            as String?) ??
                                                        '';
                                                final commentAuthor =
                                                    userById[commentAuthorId];
                                                final liveReplyAuthor =
                                                    (commentAuthor?.username
                                                                .isNotEmpty ??
                                                            false)
                                                        ? commentAuthor!
                                                            .username
                                                        : ((c['authorName']
                                                                as String?) ??
                                                            'Member');
                                                final userReactions =
                                                    (c['userReactions']
                                                            as Map?) ??
                                                        const {};
                                                final selectedReaction =
                                                    _uid.isNotEmpty
                                                        ? (userReactions[_uid]
                                                                ?.toString() ??
                                                            '')
                                                        : '';
                                                return <String, dynamic>{
                                                  'id':
                                                      (c['id'] as String?) ??
                                                          '',
                                                  'authorName':
                                                      liveReplyAuthor,
                                                  'replyToAuthor':
                                                      c['replyToAuthor']
                                                          as String?,
                                                  'bodyText':
                                                      (c['bodyText']
                                                              as String?) ??
                                                          '',
                                                  'containsSpoiler':
                                                      (c['containsSpoiler']
                                                              as bool?) ??
                                                          false,
                                                  'formattedDate':
                                                      formattedDate,
                                                  'reactions': (c['reactions']
                                                          as Map?) ??
                                                      const {},
                                                  'selectedReaction':
                                                      selectedReaction
                                                              .isNotEmpty
                                                          ? selectedReaction
                                                          : null,
                                                };
                                              }).toList();

                                              return DiscussionPostCard(
                                                postId: post.id,
                                                authorName: liveAuthorName,
                                                authorAvatarUrl: liveAvatarUrl,
                                                formattedDate: _formatDateTime(
                                                  post.createdAt,
                                                ),
                                                bodyText: post.bodyText,
                                                containsSpoiler:
                                                    post.containsSpoiler,
                                                hideSpoilerByDefault:
                                                    hideSpoilersByDefault,
                                                commentCount:
                                                    formattedReplies.length,
                                                postReactions: post.reactions,
                                                replies: formattedReplies,
                                                onReactPost: (reactionKey) =>
                                                    _togglePostReaction(
                                                  post.id,
                                                  reactionKey,
                                                ),
                                                onReactComment: (
                                                  commentId,
                                                  reactionKey,
                                                ) =>
                                                    _toggleCommentReaction(
                                                  post.id,
                                                  commentId,
                                                  reactionKey,
                                                ),
                                                onReply: (replyToAuthor) =>
                                                    _showCommentSheet(
                                                  isClubEnded: isClubEnded,
                                                  postId: post.id,
                                                  replyToAuthor: replyToAuthor,
                                                  authorName: currentUsername,
                                                ),
                                              );
                                            },
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              );
                            },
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
  }
}