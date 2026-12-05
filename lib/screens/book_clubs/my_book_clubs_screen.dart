import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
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
  final List participatingClubs;
  final List hostedClubs;
  final VoidCallback onCreateClub;
  final ValueChanged onSelectClub;
  final Function(String sectionTitle, List clubs) onSeeAll;

  const MyBookClubsScreen({
    super.key,
    this.participatingClubs = const [],
    this.hostedClubs = const [],
    required this.onCreateClub,
    required this.onSelectClub,
    required this.onSeeAll,
  });

  Widget _buildSectionHeader({
    required BuildContext context,
    required String title,
    required List items,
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
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamBooks(),
      builder: (context, booksSnap) {
        final allBooks = (booksSnap.data as List?) ?? const [];
        final bookById = {
          for (final item in allBooks) (item as BookModel).id: item,
        };

        return StreamBuilder(
          stream: authService.streamUserClubs(uid),
          builder: (context, clubsSnap) {
            final dbClubs = (clubsSnap.data as List?) ?? const [];

            final List resolvedHosted;
            final List resolvedParticipating;

            if (clubsSnap.hasData) {
              resolvedHosted = dbClubs
                  .where((item) => (item as BookClubModel).hostId == uid)
                  .map((item) {
                final c = item as BookClubModel;
                final book = bookById[c.bookId];
                final coverUrl =
                    (c.coverUrl != null && c.coverUrl!.isNotEmpty)
                        ? c.coverUrl
                        : book?.coverUrl;
                final ratingVal =
                    book != null ? book.rating.round().clamp(0, 5) : 0;

                return BookClubListItem(
                  clubId: c.id,
                  name: c.name,
                  bookTitle: c.bookTitle,
                  coverUrl: coverUrl,
                  rating: ratingVal,
                  isPrivate: c.isPrivate,
                  isHost: true,
                );
              }).toList();

              resolvedParticipating = dbClubs
                  .where((item) => (item as BookClubModel).hostId != uid)
                  .map((item) {
                final c = item as BookClubModel;
                final book = bookById[c.bookId];
                final coverUrl =
                    (c.coverUrl != null && c.coverUrl!.isNotEmpty)
                        ? c.coverUrl
                        : book?.coverUrl;
                final ratingVal =
                    book != null ? book.rating.round().clamp(0, 5) : 0;

                return BookClubListItem(
                  clubId: c.id,
                  name: c.name,
                  bookTitle: c.bookTitle,
                  coverUrl: coverUrl,
                  rating: ratingVal,
                  isPrivate: c.isPrivate,
                  isHost: false,
                );
              }).toList();
            } else {
              resolvedHosted = hostedClubs;
              resolvedParticipating = participatingClubs;
            }

            final previewParticipating = resolvedParticipating.take(2).toList();
            final previewHosted = resolvedHosted.take(2).toList();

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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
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
                              items: resolvedParticipating,
                            ),
                            const SizedBox(height: 12),
                            if (previewParticipating.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Text(
                                  'You have not joined any book clubs yet.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.textMuted,
                                  ),
                                ),
                              )
                            else
                              ...previewParticipating.map((item) {
                                final club = item as BookClubListItem;
                                return ClubSummaryCard(
                                  clubName: club.name,
                                  bookTitle: club.bookTitle,
                                  coverUrl: club.coverUrl,
                                  rating: club.rating,
                                  isPrivate: club.isPrivate,
                                  onTap: () => onSelectClub(club),
                                );
                              }),
                            const SizedBox(height: 18),
                            _buildSectionHeader(
                              context: context,
                              title: 'Hosting',
                              items: resolvedHosted,
                            ),
                            const SizedBox(height: 12),
                            if (previewHosted.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Text(
                                  'Tap + above to host your first book club.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.textMuted,
                                  ),
                                ),
                              )
                            else
                              ...previewHosted.map((item) {
                                final club = item as BookClubListItem;
                                return ClubSummaryCard(
                                  clubName: club.name,
                                  bookTitle: club.bookTitle,
                                  coverUrl: club.coverUrl,
                                  rating: club.rating,
                                  isPrivate: club.isPrivate,
                                  onTap: () => onSelectClub(club),
                                );
                              }),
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
  }
}