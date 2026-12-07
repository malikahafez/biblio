import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/share_links.dart';
import '../../widgets/book_item_card.dart';
import '../../widgets/page_top_bar.dart';

class SharedTbrScreen extends StatelessWidget {
  final String ownerUid;
  final String listId;
  final Function(String bookId) onOpenBook;
  final VoidCallback? onBackToApp;

  const SharedTbrScreen({
    super.key,
    required this.ownerUid,
    required this.listId,
    required this.onOpenBook,
    this.onBackToApp,
  });

  void _handleBack(BuildContext context) {
    if (onBackToApp != null) {
      onBackToApp!.call();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/explore');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final authService = context.read<AuthFirestoreService>();
    final currentUid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamSharedTbrList(
        ownerUid: ownerUid,
        listId: listId,
      ),
      builder: (context, listSnap) {
        final listData = listSnap.data as Map?;

        return StreamBuilder(
          stream: authService.streamBooks(),
          builder: (context, booksSnap) {
            final allBooks = (booksSnap.data as List?) ?? const [];
            final bookById = {
              for (final item in allBooks) (item as BookModel).id: item,
            };

            final listName =
                (listData?['name'] as String?) ?? 'Shared Reading List';
            final rawBookIds = (listData?['bookIds'] as List?) ?? const [];
            final booksInList = rawBookIds
                .map((id) => bookById[id.toString()])
                .where((b) => b != null)
                .map((b) => b as BookModel)
                .toList();

            return Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    PageTopBar(
                      showBackButton: true,
                      onBackPressed: () => _handleBack(context),
                      trailingAction: IconButton(
                        icon: Icon(
                          Icons.share_outlined,
                          color: colorScheme.onSurface,
                        ),
                        onPressed: () => BiblioShareLinks.copyTbrShareLink(
                          context: context,
                          ownerUid: ownerUid,
                          listId: listId,
                          listName: listName,
                        ),
                      ),
                    ),
                    Expanded(
                      child:
                          listSnap.connectionState == ConnectionState.waiting &&
                              listData == null
                          ? const Center(child: CircularProgressIndicator())
                          : listData == null
                          ? Center(
                              child: Text(
                                'Shared TBR list not found or unavailable.',
                                style: TextStyle(color: colors.textMuted),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                16,
                                20,
                                24,
                              ),
                              itemCount: booksInList.length + 1,
                              itemBuilder: (context, index) {
                                if (index == 0) {
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 18),
                                    child: Column(
                                      children: [
                                        Text(
                                          listName,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 26,
                                            fontWeight: FontWeight.bold,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${booksInList.length} books in list',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: colors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                final book = booksInList[index - 1];
                                return BookItemCard(
                                  title: book.title,
                                  author: book.author,
                                  coverUrl: book.coverUrl,
                                  onTap: () => onOpenBook(book.id),
                                );
                              },
                            ),
                    ),
                    if (currentUid.isNotEmpty && booksInList.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final tbrSnap = await authService
                                .streamUserTbrLists(currentUid)
                                .first;
                            final userLists = (tbrSnap as List?) ?? const [];
                            String targetListId;
                            if (userLists.isNotEmpty) {
                              targetListId =
                                  ((userLists.first as Map)['id'] as String?) ??
                                  '';
                            } else {
                              targetListId = await authService
                                  .createUserTbrList(
                                    uid: currentUid,
                                    name: listName,
                                  );
                            }
                            for (final b in booksInList) {
                              await authService.addBookToTbrList(
                                uid: currentUid,
                                listId: targetListId,
                                bookId: b.id,
                              );
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Saved ${booksInList.length} books to your TBR list.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.bookmark_add_outlined),
                          label: const Text('Save All to My TBR'),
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
