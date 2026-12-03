import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final isSerialsTab = _selectedTab == 0;

    final trendingSerials = [
      const TrendingItemData(id: 's1', title: 'Dune'),
      const TrendingItemData(id: 's2', title: 'Circe'),
      const TrendingItemData(id: 's3', title: 'Dracula'),
      const TrendingItemData(id: 's4', title: 'Emma'),
    ];

    final trendingClubs = [
      const TrendingItemData(id: 'c1', title: 'Sci-Fi Daily'),
      const TrendingItemData(id: 'c2', title: 'Cozy Classics'),
      const TrendingItemData(id: 'c3', title: 'Mystery Crew'),
      const TrendingItemData(id: 'c4', title: 'Gothic Reads'),
    ];

    final genres = [
      const GenreItemData(id: 'g1', name: 'Classics'),
      const GenreItemData(id: 'g2', name: 'Sci-Fi'),
      const GenreItemData(id: 'g3', name: 'Fantasy'),
      const GenreItemData(id: 'g4', name: 'Mystery'),
      const GenreItemData(id: 'g5', name: 'Romance'),
      const GenreItemData(id: 'g6', name: 'Horror'),
      const GenreItemData(id: 'g7', name: 'History'),
      const GenreItemData(id: 'g8', name: 'Adventure'),
    ];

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
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isSerialsTab ? 'Discover Serials' : 'Discover Book Clubs',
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
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                    ],
                    const SizedBox(height: 20),
                    TrendingStripSection(
                      label: 'trending',
                      items: isSerialsTab ? trendingSerials : trendingClubs,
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
                                  onTap: () => widget.onOpenCollection(
                                    'Popular Books',
                                    false,
                                  ),
                                ),
                                DiscoveryActionTile(
                                  icon: Icons.library_books_outlined,
                                  title: 'All books',
                                  showDivider: true,
                                  onTap: () => widget.onOpenCollection(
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
                                  onTap: () => widget.onOpenCollection(
                                    'Popular Book Clubs',
                                    true,
                                  ),
                                ),
                                DiscoveryActionTile(
                                  icon: Icons.add,
                                  title: 'New book clubs',
                                  showDivider: true,
                                  onTap: () => widget.onOpenCollection(
                                    'New Book Clubs',
                                    true,
                                  ),
                                ),
                                DiscoveryActionTile(
                                  icon: Icons.groups_outlined,
                                  title: 'All book clubs',
                                  onTap: () => widget.onOpenCollection(
                                    'All Book Clubs',
                                    true,
                                  ),
                                ),
                              ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    GenreGridSection(
                      sectionTitle: isSerialsTab ? 'genres' : 'categories',
                      genres: genres,
                      onGenreTap: (genre) => widget.onOpenCollection(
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
  }
}