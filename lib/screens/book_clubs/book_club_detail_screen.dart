import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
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
                final dbBook = matchedBooks.isNotEmpty
                    ? matchedBooks.first as BookModel
                    : null;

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
                          (p) =>
                              (p as SerialProgressModel).bookId ==
                              resolvedBookId,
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

                        final Widget? postWidget;

                        if (newestPost != null) {
                          postWidget = DiscussionPostCard(
                            postId: newestPost.id,
                            authorName: newestPost.authorName,
                            authorAvatarUrl: newestPost.authorAvatarUrl,
                            formattedDate: _formatPostDate(
                              newestPost.createdAt,
                            ),
                            bodyText: newestPost.bodyText,
                            containsSpoiler: newestPost.containsSpoiler,
                            hideSpoilerByDefault: effectiveHideSpoilers,
                            commentCount: newestPost.commentCount,
                            postReactions: newestPost.reactions,
                            onReactPost: (reactionKey) {
                              authService.reactToClubPost(
                                clubId: clubId,
                                postId: newestPost.id,
                                reactionKey: reactionKey,
                              );
                            },
                            onReactComment: (_, _) {},
                            onReply: (replyToAuthor) {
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
                              onStartReply(replyToAuthor);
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
