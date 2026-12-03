import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import '../../widgets/page_top_bar.dart';
import '../../widgets/book_item_card.dart';

class TbrListsScreen extends StatefulWidget {
  final Function(String listId, String listName) onSelectList;

  const TbrListsScreen({super.key, required this.onSelectList});

  @override
  State<TbrListsScreen> createState() => _TbrListsScreenState();
}

class _TbrListsScreenState extends State<TbrListsScreen> {
  final List _lists = [
    {'id': 'list_1', 'name': 'List 1'},
    {'id': 'list_2', 'name': 'List 2'},
    {'id': 'list_3', 'name': 'List 3'},
  ];

  void _showCreateListDialog() {
    final controller = TextEditingController();
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New TBR List'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'e.g., Summer Classics'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                setState(() {
                  _lists.add({
                    'id': 'list_${DateTime.now().millisecondsSinceEpoch}',
                    'name': controller.text.trim(),
                  });
                });
                Navigator.pop(ctx);
              }
            },
            child: Text(
              'Create',
              style: TextStyle(color: colorScheme.onPrimary),
            ),
          ),
        ],
      ),
    );
  }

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
                icon: Icon(Icons.add, size: 28, color: colorScheme.onSurface),
                onPressed: _showCreateListDialog,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'My TBR Lists',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surfaceCard,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _lists.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: colorScheme.outlineVariant),
                  itemBuilder: (context, index) {
                    final list = _lists[index];
                    return ListTile(
                      title: Text(
                        list['name']!,
                        style: TextStyle(
                          fontSize: 15,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: colors.textMuted,
                      ),
                      onTap: () =>
                          widget.onSelectList(list['id']!, list['name']!),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TbrListDetailScreen extends StatelessWidget {
  final String listId;
  final String listName;
  final Function(String bookId) onSelectBook;

  const TbrListDetailScreen({
    super.key,
    required this.listId,
    required this.listName,
    required this.onSelectBook,
  });

  void _shareListLink(BuildContext context) {
    final shareUrl = 'https://biblio.app/list/$listId';
    Clipboard.setData(ClipboardData(text: shareUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('List link copied to clipboard: $shareUrl')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final books = [
      {
        'id': 'b1',
        'title': 'The Great Gatsby',
        'author': 'F. Scott Fitzgerald',
      },
      {'id': 'b2', 'title': 'Jane Eyre', 'author': 'Charlotte Brontë'},
      {'id': 'b3', 'title': '1984', 'author': 'George Orwell'},
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            PageTopBar(
              showBackButton: true,
              trailingAction: IconButton(
                icon: Icon(
                  Icons.send_outlined,
                  size: 22,
                  color: colorScheme.onSurface,
                ),
                onPressed: () => _shareListLink(context),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              listName,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                itemCount: books.length,
                itemBuilder: (context, index) {
                  final book = books[index];
                  return BookItemCard(
                    title: book['title']!,
                    author: book['author']!,
                    onTap: () => onSelectBook(book['id']!),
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
