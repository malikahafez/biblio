import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/book_item_card.dart';
import '../../widgets/page_top_bar.dart';

class TbrListsScreen extends StatefulWidget {
  final Function(String listId, String listName) onSelectList;

  const TbrListsScreen({super.key, required this.onSelectList});

  @override
  State<TbrListsScreen> createState() => _TbrListsScreenState();
}

class _TbrListsScreenState extends State<TbrListsScreen> {
  void _showCreateListDialog(AuthFirestoreService authService, String uid) {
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
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isNotEmpty && uid.isNotEmpty) {
                await authService.createUserTbrList(uid: uid, name: name);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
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
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamUserTbrLists(uid),
      builder: (context, snapshot) {
        final lists = (snapshot.data as List?) ?? const [];

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                PageTopBar(
                  showBackButton: true,
                  trailingAction: IconButton(
                    icon: Icon(Icons.add, size: 28, color: colorScheme.onSurface),
                    onPressed: () => _showCreateListDialog(authService, uid),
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
                  child: lists.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Text(
                            'No TBR lists yet. Tap + to create one.',
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.textMuted,
                            ),
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            color: colors.surfaceCard,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: lists.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              color: colorScheme.outlineVariant,
                            ),
                            itemBuilder: (context, index) {
                              final list = lists[index] as Map;
                              final id = (list['id'] as String?) ?? '';
                              final name =
                                  (list['name'] as String?) ?? 'Untitled List';

                              return ListTile(
                                title: Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                                trailing: Icon(
                                  Icons.chevron_right,
                                  color: colors.textMuted,
                                ),
                                onTap: () => widget.onSelectList(id, name),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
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
    final colors = context.appColors;
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamUserTbrListDetail(uid, listId),
      builder: (context, listSnap) {
        final listData = listSnap.data as Map?;
        final resolvedName = (listData?['name'] as String?) ?? listName;
        final rawBookIds = (listData?['bookIds'] as List?) ?? const [];
        final bookIds = rawBookIds.map((id) => id.toString()).toList();

        return StreamBuilder(
          stream: authService.streamBooks(),
          builder: (context, booksSnap) {
            final allBooks = (booksSnap.data as List?) ?? const [];
            final bookById = {
              for (final item in allBooks) (item as BookModel).id: item,
            };

            final resolvedBooks = bookIds
                .map((id) => bookById[id])
                .where((b) => b != null)
                .toList();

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
                      resolvedName,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Expanded(
                      child: resolvedBooks.isEmpty
                          ? Center(
                              child: Text(
                                'No books in this list yet.',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: colors.textMuted,
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              itemCount: resolvedBooks.length,
                              itemBuilder: (context, index) {
                                final book = resolvedBooks[index] as BookModel;
                                return BookItemCard(
                                  title: book.title,
                                  author: book.author,
                                  coverUrl: book.coverUrl,
                                  rating: book.rating,
                                  onTap: () => onSelectBook(book.id),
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