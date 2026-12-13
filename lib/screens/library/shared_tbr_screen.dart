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
                                      : 20.0;
                          final titleFontSize = isWide
                              ? 28.0
                              : isCompactPhone
                                  ? 22.0
                                  : 26.0;

                          if (listSnap.connectionState ==
                                  ConnectionState.waiting &&
                              listData == null) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          if (listData == null) {
                            return Center(
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                  vertical: 24,
                                ),
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 460),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.playlist_remove_outlined,
                                        size: isCompactPhone ? 36 : 44,
                                        color: colors.textMuted,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Shared TBR list not found or unavailable.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: isCompactPhone ? 14 : 15,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }

                          final int rowCount = isWide
                              ? (booksInList.length / 2).ceil()
                              : booksInList.length;

                          return ListView.builder(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              isCompactPhone ? 12 : 16,
                              horizontalPadding,
                              24,
                            ),
                            itemCount: rowCount + 1,
                            itemBuilder: (context, index) {
                              if (index == 0) {
                                return Center(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: isWide ? 1080 : 680,
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        bottom: isCompactPhone ? 14 : 18,
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            listName,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: titleFontSize,
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme.primary,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${booksInList.length} ${booksInList.length == 1 ? 'book' : 'books'} in list',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: colors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }

                              if (!isWide) {
                                final book = booksInList[index - 1];
                                return Center(
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 680),
                                    child: BookItemCard(
                                      title: book.title,
                                      author: book.author,
                                      coverUrl: book.coverUrl,
                                      onTap: () => onOpenBook(book.id),
                                    ),
                                  ),
                                );
                              }

                              final leftIdx = (index - 1) * 2;
                              final rightIdx = leftIdx + 1;
                              final leftBook = booksInList[leftIdx];
                              final rightBook = rightIdx < booksInList.length
                                  ? booksInList[rightIdx]
                                  : null;

                              return Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 1080),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: BookItemCard(
                                          title: leftBook.title,
                                          author: leftBook.author,
                                          coverUrl: leftBook.coverUrl,
                                          onTap: () => onOpenBook(leftBook.id),
                                        ),
                                      ),
                                      const SizedBox(width: 24),
                                      Expanded(
                                        child: rightBook != null
                                            ? BookItemCard(
                                                title: rightBook.title,
                                                author: rightBook.author,
                                                coverUrl: rightBook.coverUrl,
                                                onTap: () =>
                                                    onOpenBook(rightBook.id),
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    if (currentUid.isNotEmpty && booksInList.isNotEmpty)
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isCompactPhone = constraints.maxWidth < 380;
                          final isWide = constraints.maxWidth >= 600;
                          return Padding(
                            padding: EdgeInsets.fromLTRB(
                              isCompactPhone ? 16 : 20,
                              0,
                              isCompactPhone ? 16 : 20,
                              16,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: isWide ? 420 : double.infinity,
                                ),
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 44,
                                  child: OutlinedButton.icon(
                                    onPressed: () async {
                                      final tbrSnap = await authService
                                          .streamUserTbrLists(currentUid)
                                          .first;
                                      final userLists =
                                          (tbrSnap as List?) ?? const [];
                                      String targetListId;
                                      if (userLists.isNotEmpty) {
                                        targetListId =
                                            ((userLists.first as Map)['id']
                                                    as String?) ??
                                                '';
                                      } else {
                                        targetListId =
                                            await authService.createUserTbrList(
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
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Saved ${booksInList.length} books to your TBR list.',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.bookmark_add_outlined,
                                    ),
                                    label: const Text('Save All to My TBR'),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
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