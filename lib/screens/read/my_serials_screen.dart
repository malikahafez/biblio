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

  static const List _tabs = [
    'Subscribed',
    'Paused',
    'Completed',
    'All',
  ];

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
      final matchesQuery = q.isEmpty ||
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
              final sorted = rawProgress
                  .map((item) => item as SerialProgressModel)
                  .toList()
                ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

              resolvedEntries = sorted.map((prog) {
                final book = bookById[prog.bookId];
                final effectiveStatus = prog.isPaused && prog.status != 'completed'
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
                child: Column(
                  children: [
                    Container(height: 52, color: colors.topBarBackground),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 14),
                      child: Column(
                        children: [
                          Text(
                            'My Serials',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          DiscoverySearchBar(
                            controller: _searchController,
                            hintText: 'Search by title or author',
                            onChanged: (val) => setState(() => _query = val),
                          ),
                        ],
                      ),
                    ),
                    SegmentedTabStrip(
                      tabs: _tabs.map((t) => t.toString()).toList(),
                      selectedIndex: _selectedTab,
                      onChanged: (idx) => setState(() => _selectedTab = idx),
                    ),
                    Expanded(
                      child: visible.isEmpty
                          ? Center(
                              child: Text(
                                'No serials in ${_tabs[_selectedTab].toString().toLowerCase()}.',
                                style: TextStyle(color: colors.textMuted),
                              ),
                            )
                          : ListView.builder(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 18, 20, 20),
                              itemCount: visible.length,
                              itemBuilder: (context, index) {
                                final item =
                                    visible[index] as SerialLibraryEntry;
                                return BookItemCard(
                                  title: item.title,
                                  author: item.author,
                                  coverUrl: item.coverUrl,
                                  onTap: () => widget.onSelectSerial(item),
                                );
                              },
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