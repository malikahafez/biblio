import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/discovery_widgets.dart';

class ExploreScreen extends StatefulWidget {
  final int initialTabIndex; // 0 = Serials, 1 = Book Clubs
  final bool isPremiumUser;
  final Function(String bookId) onOpenBook;
  final Function(String clubId) onOpenClubPreview;
  final Function(String categoryTitle, bool isBookClub) onOpenCollection;
  final VoidCallback? onUploadEpub;
  final VoidCallback? onPromptUpgrade;

  const ExploreScreen({
    super.key,
    this.initialTabIndex = 0,
    this.isPremiumUser = false,
    required this.onOpenBook,
    required this.onOpenClubPreview,
    required this.onOpenCollection,
    this.onUploadEpub,
    this.onPromptUpgrade,
  });

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late int _selectedTab;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTabIndex;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _handleAddYourBookTap() {
    if (widget.isPremiumUser) {
      widget.onUploadEpub?.call();
    } else {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Premium Feature'),
          content: const Text(
            'Uploading and serializing your own .epub files is available for Premium subscribers.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onPromptUpgrade?.call();
              },
              child: const Text('Learn More'),
            ),
          ],
        ),
      );
    }
  }

  List _buildGenreItems({
    required bool isSerialsTab,
    required List books,
    required List clubs,
  }) {
    final uniqueNames = <String>{};

    if (isSerialsTab) {
      for (final item in books) {
        final book = item as BookModel;
        for (final g in book.genres) {
          if (g.trim().isNotEmpty) uniqueNames.add(g.trim());
        }
      }
    } else {
      for (final item in clubs) {
        final club = item as BookClubModel;
        final g = club.genre?.trim() ?? '';
        if (g.isNotEmpty) uniqueNames.add(g);
      }
    }

    if (uniqueNames.isEmpty) {
      uniqueNames.addAll(const [
        'Classics',
        'Fiction',
        'Adventure',
        'Mystery',
        'Romance',
        'Science Fiction',
      ]);
    }

    final sortedNames = uniqueNames.toList()..sort();
    return sortedNames
        .take(8)
        .map((name) => GenreItemData(id: name.toLowerCase(), name: name))
        .toList();
  }

  void _showCollectionResultsSheet({
    required BuildContext context,
    required String collectionTitle,
    required bool isBookClub,
    required List books,
    required List clubs,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    final List filteredItems;
    if (!isBookClub) {
      final sortedBooks = List.from(books);
      if (collectionTitle == 'Popular Books') {
        sortedBooks.sort((a, b) {
          final ba = a as BookModel;
          final bb = b as BookModel;
          final countCmp = bb.ratingCount.compareTo(ba.ratingCount);
          return countCmp != 0 ? countCmp : bb.rating.compareTo(ba.rating);
        });
        filteredItems = sortedBooks;
      } else if (collectionTitle == 'All Books') {
        sortedBooks.sort(
          (a, b) => (a as BookModel).title.compareTo((b as BookModel).title),
        );
        filteredItems = sortedBooks;
      } else {
        // Filter by genre name
        final target = collectionTitle.toLowerCase();
        filteredItems = sortedBooks.where((item) {
          final b = item as BookModel;
          return b.genres.any((g) => g.toLowerCase() == target);
        }).toList();
      }
    } else {
      final sortedClubs = List.from(clubs);
      if (collectionTitle == 'Popular Book Clubs') {
        sortedClubs.sort(
          (a, b) => (b as BookClubModel)
              .memberIds
              .length
              .compareTo((a as BookClubModel).memberIds.length),
        );
        filteredItems = sortedClubs;
      } else if (collectionTitle == 'New Book Clubs') {
        sortedClubs.sort(
          (a, b) => (b as BookClubModel)
              .createdAt
              .compareTo((a as BookClubModel).createdAt),
        );
        filteredItems = sortedClubs;
      } else if (collectionTitle == 'All Book Clubs') {
        sortedClubs.sort(
          (a, b) =>
              (a as BookClubModel).name.compareTo((b as BookClubModel).name),
        );
        filteredItems = sortedClubs;
      } else {
        // Filter by category/genre
        final target = collectionTitle.toLowerCase();
        filteredItems = sortedClubs.where((item) {
          final c = item as BookClubModel;
          return (c.genre ?? '').toLowerCase() == target;
        }).toList();
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                collectionTitle,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filteredItems.isEmpty
                    ? Center(
                        child: Text(
                          'No items found in $collectionTitle yet.',
                          style: TextStyle(color: colors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: filteredItems.length,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: colorScheme.outlineVariant),
                        itemBuilder: (_, idx) {
                          if (!isBookClub) {
                            final book = filteredItems[idx] as BookModel;
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: colors.surfaceCard,
                                backgroundImage: (book.coverUrl != null &&
                                        book.coverUrl!.isNotEmpty)
                                    ? NetworkImage(book.coverUrl!)
                                    : null,
                                child: (book.coverUrl == null ||
                                        book.coverUrl!.isEmpty)
                                    ? Icon(Icons.menu_book,
                                        color: colorScheme.primary)
                                    : null,
                              ),
                              title: Text(
                                book.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${book.author} • ${book.totalIssues} issues',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () {
                                Navigator.pop(sheetCtx);
                                widget.onOpenBook(book.id);
                              },
                            );
                          } else {
                            final club = filteredItems[idx] as BookClubModel;
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: colors.surfaceCard,
                                child: Icon(Icons.groups,
                                    color: colorScheme.primary),
                              ),
                              title: Text(
                                club.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${club.bookTitle} • ${club.memberIds.length} members',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () {
                                Navigator.pop(sheetCtx);
                                widget.onOpenClubPreview(club.id);
                              },
                            );
                          }
                        },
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
    final isSerialsTab = _selectedTab == 0;

    return StreamBuilder(
      stream: authService.streamBooks(),
      builder: (context, booksSnap) {
        final allBooks = (booksSnap.data as List?) ?? const [];

        return StreamBuilder(
          stream: authService.streamPublicClubs(),
          builder: (context, clubsSnap) {
            final allClubs = (clubsSnap.data as List?) ?? const [];

            // Trending serials sorted by ratingCount / rating
            final rankedBooks = List.from(allBooks)
              ..sort((a, b) {
                final ba = a as BookModel;
                final bb = b as BookModel;
                final countCmp = bb.ratingCount.compareTo(ba.ratingCount);
                return countCmp != 0 ? countCmp : bb.rating.compareTo(ba.rating);
              });
            final trendingSerials = rankedBooks.take(6).map((item) {
              final b = item as BookModel;
              return TrendingItemData(
                id: b.id,
                title: b.title,
                imageUrl: b.coverUrl,
              );
            }).toList();

            // Trending book clubs sorted by member count
            final rankedClubs = List.from(allClubs)
              ..sort(
                (a, b) => (b as BookClubModel)
                    .memberIds
                    .length
                    .compareTo((a as BookClubModel).memberIds.length),
              );
            final trendingClubs = rankedClubs.take(6).map((item) {
              final c = item as BookClubModel;
              return TrendingItemData(
                id: c.id,
                title: c.name,
                imageUrl: c.coverUrl,
              );
            }).toList();

            // Live search filtering across books or clubs
            final queryLower = _searchQuery.toLowerCase();
            final matchingBooks = queryLower.isEmpty
                ? const []
                : allBooks.where((item) {
                    final b = item as BookModel;
                    return b.title.toLowerCase().contains(queryLower) ||
                        b.author.toLowerCase().contains(queryLower) ||
                        b.genres.any((g) => g.toLowerCase().contains(queryLower));
                  }).toList();

            final matchingClubs = queryLower.isEmpty
                ? const []
                : allClubs.where((item) {
                    final c = item as BookClubModel;
                    return c.name.toLowerCase().contains(queryLower) ||
                        c.bookTitle.toLowerCase().contains(queryLower) ||
                        (c.genre ?? '').toLowerCase().contains(queryLower);
                  }).toList();

            final genres = _buildGenreItems(
              isSerialsTab: isSerialsTab,
              books: allBooks,
              clubs: allClubs,
            );

            void openCollection(String title, bool isClubCollection) {
              widget.onOpenCollection(title, isClubCollection);
              _showCollectionResultsSheet(
                context: context,
                collectionTitle: title,
                isBookClub: isClubCollection,
                books: allBooks,
                clubs: allClubs,
              );
            }

            return Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    Container(height: 52, color: colors.topBarBackground),
                    DiscoveryTabSwitcher(
                      selectedIndex: _selectedTab,
                      onChanged: (idx) => setState(() {
                        _selectedTab = idx;
                        _searchController.clear();
                        _searchQuery = '';
                      }),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              isSerialsTab
                                  ? 'Discover Serials'
                                  : 'Discover Book Clubs',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 18),
                            DiscoverySearchBar(
                              controller: _searchController,
                              hintText: isSerialsTab
                                  ? 'Search by title or author'
                                  : 'Search book clubs by name',
                              onChanged: (value) =>
                                  setState(() => _searchQuery = value.trim()),
                            ),
                            if (_searchQuery.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                'Showing results for "$_searchQuery"',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                decoration: BoxDecoration(
                                  color: colors.surfaceCard,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: (isSerialsTab
                                        ? matchingBooks.isEmpty
                                        : matchingClubs.isEmpty)
                                    ? Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Text(
                                          'No matching results found.',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: colors.textMuted,
                                          ),
                                        ),
                                      )
                                    : ListView.separated(
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        itemCount: isSerialsTab
                                            ? matchingBooks.length
                                            : matchingClubs.length,
                                        separatorBuilder: (_, _) => Divider(
                                          height: 1,
                                          color: colorScheme.outlineVariant,
                                        ),
                                        itemBuilder: (_, idx) {
                                          if (isSerialsTab) {
                                            final book = matchingBooks[idx]
                                                as BookModel;
                                            return ListTile(
                                              title: Text(book.title),
                                              subtitle: Text(book.author),
                                              trailing:
                                                  const Icon(Icons.chevron_right),
                                              onTap: () =>
                                                  widget.onOpenBook(book.id),
                                            );
                                          } else {
                                            final club = matchingClubs[idx]
                                                as BookClubModel;
                                            return ListTile(
                                              title: Text(club.name),
                                              subtitle: Text(club.bookTitle),
                                              trailing:
                                                  const Icon(Icons.chevron_right),
                                              onTap: () => widget
                                                  .onOpenClubPreview(club.id),
                                            );
                                          }
                                        },
                                      ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            TrendingStripSection(
                              label: 'trending',
                              items: isSerialsTab
                                  ? trendingSerials.cast()
                                  : trendingClubs.cast(),
                              onItemTap: (item) {
                                if (isSerialsTab) {
                                  widget.onOpenBook(item.id);
                                } else {
                                  widget.onOpenClubPreview(item.id);
                                }
                              },
                            ),
                            const SizedBox(height: 18),
                            Container(
                              decoration: BoxDecoration(
                                color: colors.surfaceCard,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                children: isSerialsTab
                                    ? [
                                        DiscoveryActionTile(
                                          icon: Icons.star_border_rounded,
                                          title: 'Popular books',
                                          showDivider: true,
                                          onTap: () => openCollection(
                                            'Popular Books',
                                            false,
                                          ),
                                        ),
                                        DiscoveryActionTile(
                                          icon: Icons.library_books_outlined,
                                          title: 'All books',
                                          showDivider: true,
                                          onTap: () => openCollection(
                                            'All Books',
                                            false,
                                          ),
                                        ),
                                        DiscoveryActionTile(
                                          icon: Icons.add,
                                          title: 'Add your book',
                                          onTap: _handleAddYourBookTap,
                                        ),
                                      ]
                                    : [
                                        DiscoveryActionTile(
                                          icon: Icons.star_border_rounded,
                                          title: 'Popular book clubs',
                                          showDivider: true,
                                          onTap: () => openCollection(
                                            'Popular Book Clubs',
                                            true,
                                          ),
                                        ),
                                        DiscoveryActionTile(
                                          icon: Icons.add,
                                          title: 'New book clubs',
                                          showDivider: true,
                                          onTap: () => openCollection(
                                            'New Book Clubs',
                                            true,
                                          ),
                                        ),
                                        DiscoveryActionTile(
                                          icon: Icons.groups_outlined,
                                          title: 'All book clubs',
                                          onTap: () => openCollection(
                                            'All Book Clubs',
                                            true,
                                          ),
                                        ),
                                      ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            GenreGridSection(
                              sectionTitle:
                                  isSerialsTab ? 'genres' : 'categories',
                              genres: genres.cast(),
                              onGenreTap: (genre) => openCollection(
                                genre.name,
                                !isSerialsTab,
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
  }
}