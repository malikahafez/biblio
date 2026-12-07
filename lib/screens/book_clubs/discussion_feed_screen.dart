import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/discussion_post_card.dart';
import '../../widgets/page_top_bar.dart';
import '../../services/spoiler_detection_service.dart';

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
  int _postLimit = 10;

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
      return await spoilerService.isSpoiler(text);
    } catch (_) {
      return false;
    }
  }

  void _showNewHostPostDialog({
    required bool effectiveIsHost,
    required bool isClubEnded,
    required AuthFirestoreService authService,
    required String uid,
    required String authorName,
    String? authorAvatarUrl,
  }) {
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

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('New Discussion Post'),
          content: Column(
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Contains spoilers'),
                value: containsSpoiler,
                onChanged: isSaving
                    ? null
                    : (val) => setDialogState(() => containsSpoiler = val),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      final text = controller.text.trim();
                      if (text.isEmpty) return;

                      setDialogState(() => isSaving = true);
                      final detectedSpoiler = await _detectSpoiler(
                        text,
                        manualFlag: containsSpoiler,
                      );

                      await authService.createClubPost(
                        clubId: widget.clubId,
                        authorId: uid,
                        authorName: authorName,
                        authorAvatarUrl: authorAvatarUrl,
                        bodyText: text,
                        containsSpoiler: detectedSpoiler,
                      );

                      widget.onCreatePost?.call(text);
                      if (dialogCtx.mounted) {
                        Navigator.pop(dialogCtx);
                      }
                    },
              child: const Text('Post'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCommentSheet({
    required bool isClubEnded,
    required String postId,
    String? replyToAuthor,
    required AuthFirestoreService authService,
    required String uid,
    required String authorName,
  }) {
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

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) => Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
            ),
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
                  // autofocus: true,
                  maxLines: 3,
                  enabled: !isSending,
                  decoration: const InputDecoration(
                    hintText: 'Write your thoughts...',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Contains spoilers'),
                  value: manualSpoiler,
                  onChanged: isSending
                      ? null
                      : (val) => setSheetState(() => manualSpoiler = val),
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
                            final detectedSpoiler = await _detectSpoiler(
                              text,
                              manualFlag: manualSpoiler,
                            );

                            await authService.addPostComment(
                              clubId: widget.clubId,
                              postId: postId,
                              authorId: uid,
                              authorName: authorName,
                              replyToAuthor: replyToAuthor,
                              commentText: text,
                              containsSpoiler: detectedSpoiler,
                            );

                            widget.onSubmitComment?.call(
                              postId,
                              text,
                              replyToAuthor,
                            );
                            if (sheetCtx.mounted) {
                              Navigator.pop(sheetCtx);
                            }
                          },
                    child: const Text('Send'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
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
        final user = userSnap.data as AppUser?;
        final hideSpoilersByDefault = user?.hideSpoilersByDefault ?? true;
        final currentUsername = (user?.username.isNotEmpty ?? false)
            ? user!.username
            : 'Member';
        final currentAvatarUrl = (user?.profileImageUrl.isNotEmpty ?? false)
            ? user!.profileImageUrl
            : null;

        return StreamBuilder(
          stream: authService.streamClubDetail(widget.clubId),
          builder: (context, clubSnap) {
            final dbClub = clubSnap.data as BookClubModel?;
            final effectiveIsHost =
                dbClub != null ? (dbClub.hostId == uid) : widget.isHost;
            final isClubEnded = dbClub?.isEnded ?? false;

            return StreamBuilder(
              stream: authService.streamClubPosts(
                widget.clubId,
                limit: _postLimit,
              ),
              builder: (context, postsSnap) {
                final dbPosts = (postsSnap.data as List?) ?? const [];
                final bool usingFallback =
                    dbPosts.isEmpty && widget.posts.isNotEmpty;
                final int postCount =
                    usingFallback ? widget.posts.length : dbPosts.length;

                return Scaffold(
                  body: SafeArea(
                    child: Column(
                      children: [
                        PageTopBar(
                          showBackButton: true,
                          trailingAction: (effectiveIsHost && !isClubEnded)
                              ? IconButton(
                                  icon: Icon(
                                    Icons.add,
                                    size: 28,
                                    color: colorScheme.onSurface,
                                  ),
                                  onPressed: () => _showNewHostPostDialog(
                                    effectiveIsHost: effectiveIsHost,
                                    isClubEnded: isClubEnded,
                                    authService: authService,
                                    uid: uid,
                                    authorName: currentUsername,
                                    authorAvatarUrl: currentAvatarUrl,
                                  ),
                                )
                              : const SizedBox(width: 48),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Discussion',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (isClubEnded)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(10),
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
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            itemCount: postCount + 1,
                            itemBuilder: (context, index) {
                              if (index == postCount) {
                                return Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  child: Column(
                                    children: [
                                      if (postCount == 0)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 16,
                                          ),
                                          child: Text(
                                            'No discussion posts yet.',
                                            style: TextStyle(
                                              color: colors.textMuted,
                                            ),
                                          ),
                                        ),
                                      TextButton(
                                        onPressed: () {
                                          setState(() => _postLimit += 10);
                                          widget.onLoadOlderPosts?.call();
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
                                );
                              }

                              if (usingFallback) {
                                return widget.posts[index] as Widget;
                              }

                              final post =
                                  dbPosts[index] as DiscussionPostModel;

                              return StreamBuilder(
                                stream: authService.streamPostComments(
                                  widget.clubId,
                                  post.id,
                                ),
                                builder: (context, commentsSnap) {
                                  final rawComments =
                                      (commentsSnap.data as List?) ?? const [];

                                  final formattedReplies = rawComments.map((item) {
                                    final c = item as Map;
                                    final createdAt = c['createdAt'];
                                    final formattedDate =
                                        createdAt is Timestamp
                                            ? _formatDateTime(
                                                createdAt.toDate(),
                                              )
                                            : '';
                                    return {
                                      'id': (c['id'] as String?) ?? '',
                                      'authorName':
                                          (c['authorName'] as String?) ??
                                              'Member',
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

                                  return DiscussionPostCard(
                                    postId: post.id,
                                    authorName: post.authorName,
                                    authorAvatarUrl: post.authorAvatarUrl,
                                    formattedDate:
                                        _formatDateTime(post.createdAt),
                                    bodyText: post.bodyText,
                                    containsSpoiler: post.containsSpoiler,
                                    hideSpoilerByDefault: hideSpoilersByDefault,
                                    commentCount: formattedReplies.length,
                                    postReactions: post.reactions,
                                    replies: formattedReplies,
                                    onReactPost: (reactionKey) {
                                      authService.reactToClubPost(
                                        clubId: widget.clubId,
                                        postId: post.id,
                                        reactionKey: reactionKey,
                                      );
                                    },
                                    onReactComment: (commentId, reactionKey) {
                                      authService.reactToPostComment(
                                        clubId: widget.clubId,
                                        postId: post.id,
                                        commentId: commentId,
                                        reactionKey: reactionKey,
                                      );
                                    },
                                    onReply: (replyToAuthor) =>
                                        _showCommentSheet(
                                      isClubEnded: isClubEnded,
                                      postId: post.id,
                                      replyToAuthor: replyToAuthor,
                                      authService: authService,
                                      uid: uid,
                                      authorName: currentUsername,
                                    ),
                                  );
                                },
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
  }
}
