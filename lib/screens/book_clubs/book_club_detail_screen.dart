import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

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
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                child: Column(
                  children: [
                    Text(
                      clubName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    CurrentSerialCard(
                      bookTitle: bookTitle,
                      coverUrl: bookCoverUrl,
                      progress: readingProgress,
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
                    if (latestPost != null)
                      latestPost!
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: colors.surfaceCard,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'No discussion posts yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textMuted),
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
  }
}