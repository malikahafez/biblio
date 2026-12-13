import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/book_item_card.dart';
import '../../widgets/discovery_widgets.dart';
import '../../widgets/segmented_tab_strip.dart';

class SerialLibraryEntry {
  final String bookId;
  final String title;
  final String author;
  final String? coverUrl;
  final String status; // 'subscribed' | 'paused' | 'completed'
  final double progress;

  const SerialLibraryEntry({
    required this.bookId,
    required this.title,
    required this.author,
    this.coverUrl,
    required this.status,
    required this.progress,
  });
}

class MySerialsScreen extends StatefulWidget {
  final List entries;
  final ValueChanged onSelectSerial;

  const MySerialsScreen({
    super.key,
    this.entries = const [],
    required this.onSelectSerial,
  });

  @override
  State<MySerialsScreen> createState() => _MySerialsScreenState();
}

class _MySerialsScreenState extends State<MySerialsScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedTab = 0; // 0: Subscribed, 1: Paused, 2: Completed, 3: All
  String _query = '';

  static const List _tabs = ['Subscribed', 'Paused', 'Completed', 'All'];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List _filteredEntries(List allEntries) {
    return allEntries.where((raw) {
      final entry = raw as SerialLibraryEntry;
      final matchesTab = switch (_selectedTab) {
        0 => entry.status == 'subscribed',
        1 => entry.status == 'paused',
        2 => entry.status == 'completed',
        _ => true,
      };
      final q = _query.trim().toLowerCase();
      final matchesQuery =
          q.isEmpty ||
          entry.title.toLowerCase().contains(q) ||
          entry.author.toLowerCase().contains(q);
      return matchesTab && matchesQuery;
    }).toList();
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
          stream: authService.streamUserSerialProgress(uid),
          builder: (context, progressSnap) {
            final rawProgress = (progressSnap.data as List?) ?? const [];
            final List resolvedEntries;

            if (progressSnap.hasData) {
              final sorted =
                  rawProgress
                      .map((item) => item as SerialProgressModel)
                      .toList()
                    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

              resolvedEntries = sorted.map((prog) {
                final book = bookById[prog.bookId];
                final effectiveStatus =
                    prog.isPaused && prog.status != 'completed'
                    ? 'paused'
                    : prog.status;
                return SerialLibraryEntry(
                  bookId: prog.bookId,
                  title: book?.title ?? prog.bookId,
                  author: book?.author ?? '',
                  coverUrl: book?.coverUrl,
                  status: effectiveStatus,
                  progress: prog.progress,
                );
              }).toList();
            } else {
              resolvedEntries = widget.entries;
            }

            final visible = _filteredEntries(resolvedEntries);

            return Scaffold(
              body: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final height = constraints.maxHeight;

                    final isCompactPhone = width < 380;
                    final isTablet = width >= 600 && width < 840;
                    final isWide = width >= 840;
                    final isShortViewport = height < 520;

                    final horizontalPadding = isWide
                        ? 36.0
                        : isTablet
                        ? 32.0
                        : isCompactPhone
                        ? 16.0
                        : 20.0;
                    final titleFontSize = isShortViewport
                        ? 20.0
                        : isWide
                        ? 28.0
                        : isCompactPhone
                        ? 22.0
                        : 26.0;

                    final int rowCount = isWide
                        ? (visible.length / 2).ceil()
                        : visible.length;

                    return CustomScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      slivers: [
                        // Only show the 52dp top bar spacer on tall portrait screens
                        if (!isShortViewport)
                          SliverToBoxAdapter(
                            child: Container(
                              height: 52,
                              color: colors.topBarBackground,
                            ),
                          ),

                        // Scrollable header + search bar so it doesn't eat list space
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              isShortViewport ? 10 : 14,
                              horizontalPadding,
                              isShortViewport ? 8 : 12,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: isShortViewport ? 960 : 680,
                                ),
                                child: isShortViewport
                                    ? Row(
                                        children: [
                                          Text(
                                            'My Serials',
                                            style: TextStyle(
                                              fontSize: titleFontSize,
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme.primary,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: DiscoverySearchBar(
                                              controller: _searchController,
                                              hintText:
                                                  'Search by title or author',
                                              onChanged: (val) =>
                                                  setState(() => _query = val),
                                            ),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        children: [
                                          Text(
                                            'My Serials',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: titleFontSize,
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme.primary,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          DiscoverySearchBar(
                                            controller: _searchController,
                                            hintText:
                                                'Search by title or author',
                                            onChanged: (val) =>
                                                setState(() => _query = val),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),

                        // Pinned tab strip stays accessible while scrolling
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _PinnedTabHeaderDelegate(
                            backgroundColor: colorScheme.surface,
                            child: SegmentedTabStrip(
                              tabs: _tabs.map((t) => t.toString()).toList(),
                              selectedIndex: _selectedTab,
                              onChanged: (idx) =>
                                  setState(() => _selectedTab = idx),
                            ),
                          ),
                        ),

                        if (visible.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                  vertical: 20,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 460,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_stories_outlined,
                                        size: isShortViewport ? 32 : 40,
                                        color: colors.textMuted,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        'No serials in ${_tabs[_selectedTab].toString().toLowerCase()}.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              isShortViewport ? 12 : 16,
                              horizontalPadding,
                              20,
                            ),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate((
                                context,
                                index,
                              ) {
                                if (!isWide) {
                                  final item =
                                      visible[index] as SerialLibraryEntry;
                                  return Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 680,
                                      ),
                                      child: BookItemCard(
                                        title: item.title,
                                        author: item.author,
                                        coverUrl: item.coverUrl,
                                        onTap: () =>
                                            widget.onSelectSerial(item),
                                      ),
                                    ),
                                  );
                                }

                                final leftIdx = index * 2;
                                final rightIdx = leftIdx + 1;
                                final leftItem =
                                    visible[leftIdx] as SerialLibraryEntry;
                                final rightItem = rightIdx < visible.length
                                    ? visible[rightIdx] as SerialLibraryEntry
                                    : null;

                                return Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 1080,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: BookItemCard(
                                            title: leftItem.title,
                                            author: leftItem.author,
                                            coverUrl: leftItem.coverUrl,
                                            onTap: () =>
                                                widget.onSelectSerial(leftItem),
                                          ),
                                        ),
                                        const SizedBox(width: 20),
                                        Expanded(
                                          child: rightItem != null
                                              ? BookItemCard(
                                                  title: rightItem.title,
                                                  author: rightItem.author,
                                                  coverUrl: rightItem.coverUrl,
                                                  onTap: () =>
                                                      widget.onSelectSerial(
                                                        rightItem,
                                                      ),
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }, childCount: rowCount),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _PinnedTabHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final Color backgroundColor;

  _PinnedTabHeaderDelegate({
    required this.child,
    required this.backgroundColor,
  });

  @override
  double get minExtent => 46;

  @override
  double get maxExtent => 46;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: backgroundColor,
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _PinnedTabHeaderDelegate oldDelegate) {
    return oldDelegate.child != child ||
        oldDelegate.backgroundColor != backgroundColor;
  }
}
