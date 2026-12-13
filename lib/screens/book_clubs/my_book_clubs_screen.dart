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

class MyBookClubsScreen extends StatefulWidget {
  final List participatingClubs;
  final List hostedClubs;
  final VoidCallback onCreateClub;
  final ValueChanged onSelectClub;
  final Function(String sectionTitle, List clubs)? onSeeAll;

  const MyBookClubsScreen({
    super.key,
    this.participatingClubs = const [],
    this.hostedClubs = const [],
    required this.onCreateClub,
    required this.onSelectClub,
    this.onSeeAll,
  });

  @override
  State<MyBookClubsScreen> createState() => _MyBookClubsScreenState();
}

class _MyBookClubsScreenState extends State<MyBookClubsScreen> {
  // null = overview ('My Book Clubs'), 'Participating' or 'Hosting' = full section list
  String? _expandedSection;

  void _openSection(String title, List items) {
    setState(() => _expandedSection = title);
    widget.onSeeAll?.call(title, items);
  }

  void _closeSection() {
    setState(() => _expandedSection = null);
  }

  Widget _buildSectionHeader({
    required BuildContext context,
    required String title,
    required List items,
    required double fontSize,
  }) {
    final colors = context.appColors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              color: colors.textMuted,
            ),
          ),
        ),
        TextButton(
          onPressed: () => _openSection(title, items),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: const Size(44, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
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

  Widget _buildClubSection({
    required BuildContext context,
    required String title,
    required List allItems,
    required List previewItems,
    required String emptyMessage,
    required double headerFontSize,
  }) {
    final colors = context.appColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          context: context,
          title: title,
          items: allItems,
          fontSize: headerFontSize,
        ),
        const SizedBox(height: 10),
        if (previewItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              emptyMessage,
              style: TextStyle(
                fontSize: 13,
                color: colors.textMuted,
              ),
            ),
          )
        else
          ...previewItems.map((item) {
            final club = item as BookClubListItem;
            return ClubSummaryCard(
              clubName: club.name,
              bookTitle: club.bookTitle,
              coverUrl: club.coverUrl,
              rating: club.rating,
              isPrivate: club.isPrivate,
              onTap: () => widget.onSelectClub(club),
            );
          }),
      ],
    );
  }

  Widget _buildExpandedSectionContent({
    required BuildContext context,
    required String sectionTitle,
    required List clubs,
    required String emptyMessage,
    required double titleFontSize,
    required bool isWide,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isWide ? 840 : 640),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Text(
              sectionTitle,
              style: TextStyle(
                fontSize: titleFontSize,
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (clubs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: colors.textMuted,
                ),
              ),
            )
          else
            ...clubs.map((item) {
              final club = item as BookClubListItem;
              return ClubSummaryCard(
                clubName: club.name,
                bookTitle: club.bookTitle,
                coverUrl: club.coverUrl,
                rating: club.rating,
                isPrivate: club.isPrivate,
                onTap: () => widget.onSelectClub(club),
              );
            }),
        ],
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
                final coverUrl = (c.coverUrl != null && c.coverUrl!.isNotEmpty)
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
                final coverUrl = (c.coverUrl != null && c.coverUrl!.isNotEmpty)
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
              resolvedHosted = widget.hostedClubs;
              resolvedParticipating = widget.participatingClubs;
            }

            final previewParticipating = resolvedParticipating.take(2).toList();
            final previewHosted = resolvedHosted.take(2).toList();
            final isSectionExpanded = _expandedSection != null;

            return PopScope(
              canPop: !isSectionExpanded,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) return;
                if (isSectionExpanded) {
                  _closeSection();
                }
              },
              child: Scaffold(
                body: SafeArea(
                  child: Column(
                    children: [
                      Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        color: colors.topBarBackground,
                        child: Row(
                          mainAxisAlignment: isSectionExpanded
                              ? MainAxisAlignment.spaceBetween
                              : MainAxisAlignment.end,
                          children: [
                            if (isSectionExpanded)
                              IconButton(
                                icon: Icon(
                                  Icons.arrow_back,
                                  size: 26,
                                  color: colorScheme.onSurface,
                                ),
                                onPressed: _closeSection,
                              ),
                            IconButton(
                              icon: Icon(
                                Icons.add,
                                size: 30,
                                color: colorScheme.onSurface,
                              ),
                              onPressed: widget.onCreateClub,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            final isCompactPhone = width < 380;
                            final isTablet = width >= 600 && width < 840;
                            final isWide = width >= 840;

                            final horizontalPadding = isWide
                                ? 40.0
                                : isTablet
                                    ? 36.0
                                    : isCompactPhone
                                        ? 16.0
                                        : 24.0;
                            final verticalPadding =
                                isCompactPhone ? 14.0 : 20.0;
                            final titleFontSize = isWide
                                ? 30.0
                                : isCompactPhone
                                    ? 24.0
                                    : 28.0;
                            final sectionFontSize =
                                isCompactPhone ? 15.0 : 16.0;

                            if (isSectionExpanded) {
                              final isParticipatingSection =
                                  _expandedSection == 'Participating';
                              return SingleChildScrollView(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                  vertical: verticalPadding,
                                ),
                                child: Center(
                                  child: _buildExpandedSectionContent(
                                    context: context,
                                    sectionTitle: _expandedSection!,
                                    clubs: isParticipatingSection
                                        ? resolvedParticipating
                                        : resolvedHosted,
                                    emptyMessage: isParticipatingSection
                                        ? 'You have not joined any book clubs yet.'
                                        : 'Tap + above to host your first book club.',
                                    titleFontSize: titleFontSize,
                                    isWide: isWide,
                                  ),
                                ),
                              );
                            }

                            final participatingSection = _buildClubSection(
                              context: context,
                              title: 'Participating',
                              allItems: resolvedParticipating,
                              previewItems: previewParticipating,
                              emptyMessage:
                                  'You have not joined any book clubs yet.',
                              headerFontSize: sectionFontSize,
                            );

                            final hostingSection = _buildClubSection(
                              context: context,
                              title: 'Hosting',
                              allItems: resolvedHosted,
                              previewItems: previewHosted,
                              emptyMessage:
                                  'Tap + above to host your first book club.',
                              headerFontSize: sectionFontSize,
                            );

                            return SingleChildScrollView(
                              padding: EdgeInsets.symmetric(
                                horizontal: horizontalPadding,
                                vertical: verticalPadding,
                              ),
                              child: Center(
                                child: isWide
                                    ? ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 1080,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Center(
                                              child: Text(
                                                'My Book Clubs',
                                                style: TextStyle(
                                                  fontSize: titleFontSize,
                                                  fontWeight: FontWeight.bold,
                                                  color: colorScheme.primary,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 24),
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: participatingSection,
                                                ),
                                                const SizedBox(width: 32),
                                                Expanded(
                                                  child: hostingSection,
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      )
                                    : ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 640,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Center(
                                              child: Text(
                                                'My Book Clubs',
                                                style: TextStyle(
                                                  fontSize: titleFontSize,
                                                  fontWeight: FontWeight.bold,
                                                  color: colorScheme.primary,
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              height: isCompactPhone ? 16 : 22,
                                            ),
                                            participatingSection,
                                            SizedBox(
                                              height: isCompactPhone ? 14 : 18,
                                            ),
                                            hostingSection,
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
  }
}