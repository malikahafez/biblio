import 'package:flutter/material.dart';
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
  final List<SerialLibraryEntry> entries;
  final ValueChanged<SerialLibraryEntry> onSelectSerial;

  const MySerialsScreen({
    super.key,
    required this.entries,
    required this.onSelectSerial,
  });

  @override
  State<MySerialsScreen> createState() => _MySerialsScreenState();
}

class _MySerialsScreenState extends State<MySerialsScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedTab = 0; // 0: Subscribed, 1: Paused, 2: Completed, 3: All
  String _query = '';

  static const List<String> _tabs = [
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

  List<SerialLibraryEntry> _filteredEntries() {
    return widget.entries.where((entry) {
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
    final visible = _filteredEntries();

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
              tabs: _tabs,
              selectedIndex: _selectedTab,
              onChanged: (idx) => setState(() => _selectedTab = idx),
            ),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Text(
                        'No serials in ${_tabs[_selectedTab].toLowerCase()}.',
                        style: TextStyle(color: colors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final item = visible[index];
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
  }
}