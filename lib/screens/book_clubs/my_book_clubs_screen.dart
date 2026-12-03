import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/club_summary_card.dart';

class BookClubListItem {
  final String clubId;
  final String name;
  final String bookTitle;
  final String? coverUrl;
  final int rating;
  final bool isPrivate;
  final bool isHost;

  const BookClubListItem({
    required this.clubId,
    required this.name,
    required this.bookTitle,
    this.coverUrl,
    this.rating = 0,
    this.isPrivate = false,
    required this.isHost,
  });
}

class MyBookClubsScreen extends StatelessWidget {
  final List<BookClubListItem> participatingClubs;
  final List<BookClubListItem> hostedClubs;
  final VoidCallback onCreateClub;
  final ValueChanged<BookClubListItem> onSelectClub;
  final Function(String sectionTitle, List<BookClubListItem> clubs) onSeeAll;

  const MyBookClubsScreen({
    super.key,
    required this.participatingClubs,
    required this.hostedClubs,
    required this.onCreateClub,
    required this.onSelectClub,
    required this.onSeeAll,
  });

  Widget _buildSectionHeader({
    required BuildContext context,
    required String title,
    required List<BookClubListItem> items,
  }) {
    final colors = context.appColors;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            color: colors.textMuted,
          ),
        ),
        GestureDetector(
          onTap: () => onSeeAll(title, items),
          child: Text(
            'see all',
            style: TextStyle(
              fontSize: 13,
              color: colors.textMuted,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    final previewParticipating = participatingClubs.take(2).toList();
    final previewHosted = hostedClubs.take(2).toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              color: colors.topBarBackground,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.add,
                      size: 30,
                      color: colorScheme.onSurface,
                    ),
                    onPressed: onCreateClub,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Text(
                        'My Book Clubs',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    _buildSectionHeader(
                      context: context,
                      title: 'Participating',
                      items: participatingClubs,
                    ),
                    const SizedBox(height: 12),
                    if (previewParticipating.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'You have not joined any book clubs yet.',
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textMuted,
                          ),
                        ),
                      )
                    else
                      ...previewParticipating.map(
                        (club) => ClubSummaryCard(
                          clubName: club.name,
                          bookTitle: club.bookTitle,
                          coverUrl: club.coverUrl,
                          rating: club.rating,
                          isPrivate: club.isPrivate,
                          onTap: () => onSelectClub(club),
                        ),
                      ),
                    const SizedBox(height: 18),
                    _buildSectionHeader(
                      context: context,
                      title: 'Hosting',
                      items: hostedClubs,
                    ),
                    const SizedBox(height: 12),
                    if (previewHosted.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Tap + above to host your first book club.',
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textMuted,
                          ),
                        ),
                      )
                    else
                      ...previewHosted.map(
                        (club) => ClubSummaryCard(
                          clubName: club.name,
                          bookTitle: club.bookTitle,
                          coverUrl: club.coverUrl,
                          rating: club.rating,
                          isPrivate: club.isPrivate,
                          onTap: () => onSelectClub(club),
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