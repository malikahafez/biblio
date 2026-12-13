import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/discovery_widgets.dart';
import '../../widgets/page_top_bar.dart';
import '../../widgets/custom_epub_import_sheet.dart';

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
  String? _activeCollectionTitle;
  bool _activeCollectionIsClub = false;
  final bool _isImportingEpub = false;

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

  void _clearResultsView() {
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _activeCollectionTitle = null;
    });
  }

  Future<void> _onImportCustomEpubPressed({
    required String uid,
    required bool isPremiumUser,
  }) async {
    if (!isPremiumUser) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Premium Feature'),
          content: const Text(
            'Uploading and serializing your own .epub files into weekly issues is exclusive to Biblio Premium members.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            if (widget.onPromptUpgrade != null)
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.onPromptUpgrade!.call();
                },
                child: const Text('Learn More'),
              ),
          ],
        ),
      );
      return;
    }

    final imported = await CustomEpubImportSheet.show(
      context,
      uid: uid,
      isPremiumUser: isPremiumUser,
    );
    if (imported != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Serialized "${imported.title}" into ${imported.totalIssues} issues!',
          ),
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

  List _getCollectionItems({
    required String collectionTitle,
    required bool isBookClub,
    required List books,
    required List clubs,
  }) {
    if (!isBookClub) {
      final sortedBooks = List.from(books);
      if (collectionTitle == 'Popular Books') {
        sortedBooks.sort((a, b) {
          final ba = a as BookModel;
          final bb = b as BookModel;
          final countCmp = bb.ratingCount.compareTo(ba.ratingCount);
          return countCmp != 0 ? countCmp : bb.rating.compareTo(ba.rating);
        });
        return sortedBooks.map((item) {
          final b = item as BookModel;
          return TrendingItemData(
            id: b.id,
            title: b.title,
            imageUrl: b.coverUrl,
          );
        }).toList();
      } else if (collectionTitle == 'All Books') {
        sortedBooks.sort(
          (a, b) => (a as BookModel).title.compareTo((b as BookModel).title),
        );
        return sortedBooks.map((item) {
          final b = item as BookModel;
          return TrendingItemData(
            id: b.id,
            title: b.title,
            imageUrl: b.coverUrl,
          );
        }).toList();
      } else {
        final target = collectionTitle.toLowerCase();
        return sortedBooks
            .where((item) {
              final b = item as BookModel;
              return b.genres.any((g) => g.toLowerCase() == target);
            })
            .map((item) {
              final b = item as BookModel;
              return TrendingItemData(
                id: b.id,
                title: b.title,
                imageUrl: b.coverUrl,
              );
            })
            .toList();
      }
    } else {
      final sortedClubs = List.from(clubs);
      if (collectionTitle == 'Popular Book Clubs') {
        sortedClubs.sort(
          (a, b) => (b as BookClubModel).memberIds.length.compareTo(
                (a as BookClubModel).memberIds.length,
              ),
        );
        return sortedClubs.map((item) {
          final c = item as BookClubModel;
          return TrendingItemData(
            id: c.id,
            title: c.name,
            imageUrl: c.coverUrl,
          );
        }).toList();
      } else if (collectionTitle == 'New Book Clubs') {
        sortedClubs.sort(
          (a, b) => (b as BookClubModel).createdAt.compareTo(
                (a as BookClubModel).createdAt,
              ),
        );
        return sortedClubs.map((item) {
          final c = item as BookClubModel;
          return TrendingItemData(
            id: c.id,
            title: c.name,
            imageUrl: c.coverUrl,
          );
        }).toList();
      } else if (collectionTitle == 'All Book Clubs') {
        sortedClubs.sort(
          (a, b) => (a as BookClubModel).name.compareTo((b as BookClubModel).name),
        );
        return sortedClubs.map((item) {
          final c = item as BookClubModel;
          return TrendingItemData(
            id: c.id,
            title: c.name,
            imageUrl: c.coverUrl,
          );
        }).toList();
      } else {
        final target = collectionTitle.toLowerCase();
        return sortedClubs
            .where((item) {
              final c = item as BookClubModel;
              return (c.genre ?? '').toLowerCase() == target;
            })
            .map((item) {
              final c = item as BookClubModel;
              return TrendingItemData(
                id: c.id,
                title: c.name,
                imageUrl: c.coverUrl,
              );
            })
            .toList();
      }
    }
  }

  Widget _buildTrendingStyleGrid({
    required BuildContext context,
    required List items,
    required bool isClubItems,
    required double availableWidth,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Text(
            'No matching items found.',
            style: TextStyle(fontSize: 14, color: colors.textMuted),
          ),
        ),
      );
    }

    final int crossAxisCount;
    if (availableWidth < 340) {
      crossAxisCount = 2;
    } else if (availableWidth < 600) {
      crossAxisCount = 3;
    } else if (availableWidth < 840) {
      crossAxisCount = 4;
    } else if (availableWidth < 1080) {
      crossAxisCount = 5;
    } else {
      crossAxisCount = 6;
    }

    final isCompactPhone = availableWidth < 380;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: isCompactPhone ? 10 : 14,
        mainAxisSpacing: isCompactPhone ? 14 : 18,
        childAspectRatio: isCompactPhone ? 0.58 : 0.62,
      ),
      itemBuilder: (context, index) {
        final item = items[index] as TrendingItemData;
        final hasImage = item.imageUrl != null && item.imageUrl!.isNotEmpty;

        return GestureDetector(
          onTap: () {
            if (isClubItems) {
              widget.onOpenClubPreview(item.id);
            } else {
              widget.onOpenBook(item.id);
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceCard,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: hasImage
                      ? Image.network(
                          item.imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            isClubItems
                                ? Icons.groups_outlined
                                : Icons.menu_book_outlined,
                            color: colorScheme.primary,
                            size: 28,
                          ),
                        )
                      : Icon(
                          isClubItems
                              ? Icons.groups_outlined
                              : Icons.menu_book_outlined,
                          color: colorScheme.primary,
                          size: 28,
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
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
    final isSerialsTab = _selectedTab == 0;
    final isShowingResultsPage =
        _searchQuery.isNotEmpty || _activeCollectionTitle != null;
    final uid = authService.currentFirebaseUser?.uid ?? '';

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
                (a, b) => (b as BookClubModel).memberIds.length.compareTo(
                      (a as BookClubModel).memberIds.length,
                    ),
              );
            final trendingClubs = rankedClubs.take(6).map((item) {
              final c = item as BookClubModel;
              return TrendingItemData(
                id: c.id,
                title: c.name,
                imageUrl: c.coverUrl,
              );
            }).toList();

            // Build items for either active search query or selected collection/genre
            final String resultsHeading;
            final List resultsItems;
            final bool resultsAreClubs;

            if (_searchQuery.isNotEmpty) {
              final queryLower = _searchQuery.toLowerCase();
              resultsHeading = 'Results for "$_searchQuery"';
              resultsAreClubs = !isSerialsTab;
              if (isSerialsTab) {
                resultsItems = allBooks
                    .where((item) {
                      final b = item as BookModel;
                      return b.title.toLowerCase().contains(queryLower) ||
                          b.author.toLowerCase().contains(queryLower) ||
                          b.genres.any(
                            (g) => g.toLowerCase().contains(queryLower),
                          );
                    })
                    .map((item) {
                      final b = item as BookModel;
                      return TrendingItemData(
                        id: b.id,
                        title: b.title,
                        imageUrl: b.coverUrl,
                      );
                    })
                    .toList();
              } else {
                resultsItems = allClubs
                    .where((item) {
                      final c = item as BookClubModel;
                      return c.name.toLowerCase().contains(queryLower) ||
                          c.bookTitle.toLowerCase().contains(queryLower) ||
                          (c.genre ?? '').toLowerCase().contains(queryLower);
                    })
                    .map((item) {
                      final c = item as BookClubModel;
                      return TrendingItemData(
                        id: c.id,
                        title: c.name,
                        imageUrl: c.coverUrl,
                      );
                    })
                    .toList();
              }
            } else if (_activeCollectionTitle != null) {
              resultsHeading = _activeCollectionTitle!;
              resultsAreClubs = _activeCollectionIsClub;
              resultsItems = _getCollectionItems(
                collectionTitle: _activeCollectionTitle!,
                isBookClub: _activeCollectionIsClub,
                books: allBooks,
                clubs: allClubs,
              );
            } else {
              resultsHeading = '';
              resultsAreClubs = false;
              resultsItems = const [];
            }

            final genres = _buildGenreItems(
              isSerialsTab: isSerialsTab,
              books: allBooks,
              clubs: allClubs,
            );

            void openCollection(String title, bool isClubCollection) {
              widget.onOpenCollection(title, isClubCollection);
              setState(() {
                _activeCollectionTitle = title;
                _activeCollectionIsClub = isClubCollection;
              });
            }

            return PopScope(
              canPop: !isShowingResultsPage,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && isShowingResultsPage) {
                  _clearResultsView();
                }
              },
              child: Scaffold(
                body: SafeArea(
                  child: Column(
                    children: [
                      if (isShowingResultsPage)
                        PageTopBar(
                          showBackButton: true,
                          onBackPressed: _clearResultsView,
                        )
                      else
                        Container(height: 52, color: colors.topBarBackground),
                      DiscoveryTabSwitcher(
                        selectedIndex: _selectedTab,
                        onChanged: (idx) => setState(() {
                          _selectedTab = idx;
                          _searchController.clear();
                          _searchQuery = '';
                          _activeCollectionTitle = null;
                        }),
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
                                ? 28.0
                                : isCompactPhone
                                    ? 22.0
                                    : 26.0;
                            final resultsTitleFontSize =
                                isCompactPhone ? 20.0 : 24.0;
                            final contentWidth =
                                (width - (horizontalPadding * 2))
                                    .clamp(0.0, 1120.0);

                            final quickActionsCard = Container(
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
                                          icon: _isImportingEpub
                                              ? Icons.hourglass_top_rounded
                                              : Icons.add,
                                          title: _isImportingEpub
                                              ? 'Importing EPUB...'
                                              : 'Add your book',
                                          onTap: () =>
                                              _onImportCustomEpubPressed(
                                            uid: uid,
                                            isPremiumUser: widget.isPremiumUser,
                                          ),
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
                            );

                            final trendingSection = TrendingStripSection(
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
                            );

                            final genreSection = GenreGridSection(
                              sectionTitle:
                                  isSerialsTab ? 'genres' : 'categories',
                              genres: genres.cast(),
                              onGenreTap: (genre) => openCollection(
                                genre.name,
                                !isSerialsTab,
                              ),
                            );

                            return SingleChildScrollView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: EdgeInsets.symmetric(
                                horizontal: horizontalPadding,
                                vertical: verticalPadding,
                              ),
                              child: Center(
                                child: isShowingResultsPage
                                    ? ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 1120,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Text(
                                              resultsHeading,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: resultsTitleFontSize,
                                                fontWeight: FontWeight.bold,
                                                color: colorScheme.primary,
                                              ),
                                            ),
                                            const SizedBox(height: 18),
                                            Center(
                                              child: ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                  maxWidth: 680,
                                                ),
                                                child: DiscoverySearchBar(
                                                  controller: _searchController,
                                                  hintText: isSerialsTab
                                                      ? 'Search by title or author'
                                                      : 'Search book clubs by name',
                                                  onChanged: (value) =>
                                                      setState(() {
                                                    _searchQuery = value.trim();
                                                    if (_searchQuery
                                                        .isNotEmpty) {
                                                      _activeCollectionTitle =
                                                          null;
                                                    }
                                                  }),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 20),
                                            _buildTrendingStyleGrid(
                                              context: context,
                                              items: resultsItems,
                                              isClubItems: resultsAreClubs,
                                              availableWidth: contentWidth,
                                            ),
                                          ],
                                        ),
                                      )
                                    : isWide
                                        ? ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 1120,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Text(
                                                  isSerialsTab
                                                      ? 'Discover Serials'
                                                      : 'Discover Book Clubs',
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    fontSize: titleFontSize,
                                                    fontWeight: FontWeight.bold,
                                                    color: colorScheme.primary,
                                                  ),
                                                ),
                                                const SizedBox(height: 18),
                                                Center(
                                                  child: ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                      maxWidth: 680,
                                                    ),
                                                    child: DiscoverySearchBar(
                                                      controller:
                                                          _searchController,
                                                      hintText: isSerialsTab
                                                          ? 'Search by title or author'
                                                          : 'Search book clubs by name',
                                                      onChanged: (value) =>
                                                          setState(
                                                        () => _searchQuery =
                                                            value.trim(),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: 24),
                                                Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Expanded(
                                                      flex: 5,
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .stretch,
                                                        children: [
                                                          trendingSection,
                                                          const SizedBox(
                                                            height: 18,
                                                          ),
                                                          quickActionsCard,
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(width: 32),
                                                    Expanded(
                                                      flex: 5,
                                                      child: genreSection,
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          )
                                        : ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 720,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Text(
                                                  isSerialsTab
                                                      ? 'Discover Serials'
                                                      : 'Discover Book Clubs',
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    fontSize: titleFontSize,
                                                    fontWeight: FontWeight.bold,
                                                    color: colorScheme.primary,
                                                  ),
                                                ),
                                                SizedBox(
                                                  height:
                                                      isCompactPhone ? 14 : 18,
                                                ),
                                                DiscoverySearchBar(
                                                  controller: _searchController,
                                                  hintText: isSerialsTab
                                                      ? 'Search by title or author'
                                                      : 'Search book clubs by name',
                                                  onChanged: (value) =>
                                                      setState(
                                                    () => _searchQuery =
                                                        value.trim(),
                                                  ),
                                                ),
                                                SizedBox(
                                                  height:
                                                      isCompactPhone ? 16 : 20,
                                                ),
                                                trendingSection,
                                                SizedBox(
                                                  height:
                                                      isCompactPhone ? 14 : 18,
                                                ),
                                                quickActionsCard,
                                                SizedBox(
                                                  height:
                                                      isCompactPhone ? 16 : 20,
                                                ),
                                                genreSection,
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