import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../services/spoiler_detection_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/current_serial_card.dart';
import '../../widgets/discussion_post_card.dart';
import '../../widgets/page_top_bar.dart';

class BookClubDetailScreen extends StatelessWidget {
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

  String _formatPostDate(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${dt.year} $hh:$min';
  }

  Future<bool> _detectSpoiler(
    BuildContext context,
    String text, {
    bool manualFlag = false,
  }) async {
    if (manualFlag) return true;
    try {
      final spoilerService = context.read<SpoilerDetectionService>();
      return await spoilerService.isSpoiler(text);
    } catch (_) {
      return false;
    }
  }

  void _openReplyComposer({
    required BuildContext context,
    required AuthFirestoreService authService,
    required String uid,
    required String authorName,
    required String postId,
    String? replyToAuthor,
    required bool isClubEnded,
  }) {
    if (isClubEnded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This book club has ended. New replies are locked.',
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
      builder: (ctx) => StatefulBuilder(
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
                            context,
                            text,
                            manualFlag: manualSpoiler,
                          );

                          if (uid.isNotEmpty) {
                            await authService.addPostComment(
                              clubId: clubId,
                              postId: postId,
                              authorId: uid,
                              authorName: authorName,
                              replyToAuthor: replyToAuthor,
                              commentText: text,
                              containsSpoiler: detectedSpoiler,
                            );
                          }

                          onStartReply(replyToAuthor);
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
      ),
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
        final effectiveHideSpoilers =
            user?.hideSpoilersByDefault ?? hideSpoilersByDefault;
        final currentUsername = (user?.username.isNotEmpty ?? false)
            ? user!.username
            : 'Member';

        return StreamBuilder(
          stream: authService.streamClubDetail(clubId),
          builder: (context, clubSnap) {
            final dbClub = clubSnap.data as BookClubModel?;
            final resolvedClubName = (dbClub?.name.isNotEmpty ?? false)
                ? dbClub!.name
                : clubName;
            final resolvedBookId = (dbClub?.bookId.isNotEmpty ?? false)
                ? dbClub!.bookId
                : bookId;
            final resolvedBookTitle = (dbClub?.bookTitle.isNotEmpty ?? false)
                ? dbClub!.bookTitle
                : bookTitle;
            final isClubEnded = dbClub?.isEnded ?? false;

            return StreamBuilder(
              stream: authService.streamBooks(),
              builder: (context, booksSnap) {
                final allBooks = (booksSnap.data as List?) ?? const [];
                final matchedBooks = allBooks
                    .where((b) => (b as BookModel).id == resolvedBookId)
                    .toList();
                final dbBook =
                    matchedBooks.isNotEmpty ? matchedBooks.first as BookModel : null;
                final resolvedCoverUrl =
                    (dbClub?.coverUrl != null && dbClub!.coverUrl!.isNotEmpty)
                        ? dbClub.coverUrl
                        : (dbBook?.coverUrl ?? bookCoverUrl);

                return StreamBuilder(
                  stream: authService.streamUserSerialProgress(uid),
                  builder: (context, progSnap) {
                    final progList = (progSnap.data as List?) ?? const [];
                    final matchedProg = progList
                        .where(
                          (p) => (p as SerialProgressModel).bookId == resolvedBookId,
                        )
                        .toList();
                    final resolvedProgress = matchedProg.isNotEmpty
                        ? (matchedProg.first as SerialProgressModel).progress
                        : readingProgress;

                    return StreamBuilder(
                      stream: authService.streamClubPosts(clubId, limit: 1),
                      builder: (context, postsSnap) {
                        final posts = (postsSnap.data as List?) ?? const [];
                        final newestPost = posts.isNotEmpty
                            ? posts.first as DiscussionPostModel
                            : null;

                        Widget buildLatestPostCard(List formattedReplies) {
                          final p = newestPost!;
                          return DiscussionPostCard(
                            postId: p.id,
                            authorName: p.authorName,
                            authorAvatarUrl: p.authorAvatarUrl,
                            formattedDate: _formatPostDate(p.createdAt),
                            bodyText: p.bodyText,
                            containsSpoiler: p.containsSpoiler,
                            hideSpoilerByDefault: effectiveHideSpoilers,
                            commentCount: formattedReplies.length,
                            postReactions: p.reactions,
                            replies: formattedReplies,
                            onReactPost: (reactionKey) {
                              authService.reactToClubPost(
                                clubId: clubId,
                                postId: p.id,
                                reactionKey: reactionKey,
                              );
                            },
                            onReactComment: (commentId, reactionKey) {
                              authService.reactToPostComment(
                                clubId: clubId,
                                postId: p.id,
                                commentId: commentId,
                                reactionKey: reactionKey,
                              );
                            },
                            onReply: (replyToAuthor) {
                              _openReplyComposer(
                                context: context,
                                authService: authService,
                                uid: uid,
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
                            stream: authService.streamPostComments(
                              clubId,
                              newestPost.id,
                            ),
                            builder: (context, commentsSnap) {
                              final rawComments =
                                  (commentsSnap.data as List?) ?? const [];
                              final formattedReplies = rawComments.map((item) {
                                final c = item as Map;
                                final createdAt = c['createdAt'];
                                final formattedDate = createdAt is Timestamp
                                    ? _formatPostDate(createdAt.toDate())
                                    : '';
                                return {
                                  'id': (c['id'] as String?) ?? '',
                                  'authorName':
                                      (c['authorName'] as String?) ?? 'Member',
                                  'replyToAuthor': c['replyToAuthor'] as String?,
                                  'bodyText': (c['bodyText'] as String?) ?? '',
                                  'containsSpoiler':
                                      (c['containsSpoiler'] as bool?) ?? false,
                                  'formattedDate': formattedDate,
                                  'reactions':
                                      (c['reactions'] as Map?) ?? const {},
                                };
                              }).toList();
                              return buildLatestPostCard(formattedReplies);
                            },
                          );
                        } else {
                          postWidget = latestPost;
                        }

                        return Scaffold(
                          body: SafeArea(
                            child: Column(
                              children: [
                                PageTopBar(
                                  showBackButton: true,
                                  trailingAction: IconButton(
                                    icon: Icon(
                                      Icons.settings_outlined,
                                      size: 26,
                                      color: colorScheme.onSurface,
                                    ),
                                    onPressed: onOpenSettings,
                                  ),
                                ),
                                Expanded(
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                      vertical: 18,
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          resolvedClubName,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 26,
                                            fontWeight: FontWeight.bold,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        CurrentSerialCard(
                                          bookTitle: resolvedBookTitle,
                                          coverUrl: resolvedCoverUrl,
                                          progress: resolvedProgress,
                                          onTap: onOpenReader,
                                          onAddNewSerial: onOpenReader,
                                        ),
                                        const SizedBox(height: 22),
                                        Text(
                                          'Discussion',
                                          style: TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.bold,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        if (isClubEnded) ...[
                                          Container(
                                            width: double.infinity,
                                            margin: const EdgeInsets.only(
                                              bottom: 12,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colors.surfaceCard,
                                              borderRadius:
                                                  BorderRadius.circular(10),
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
                                        ],
                                        if (postWidget != null)
                                          postWidget
                                        else
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(20),
                                            decoration: BoxDecoration(
                                              color: colors.surfaceCard,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              'No discussion posts yet.',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: colors.textMuted,
                                              ),
                                            ),
                                          ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton(
                                            onPressed: onSeeAllDiscussions,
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
}