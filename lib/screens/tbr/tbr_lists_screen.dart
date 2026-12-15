import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final maxExtent = _scrollController.position.maxScrollExtent;
    final direction = _scrollController.position.userScrollDirection;

    bool nextShowChrome = _showChrome;
    if (offset <= 12 || (maxExtent > 0 && offset >= maxExtent - 24)) {
      nextShowChrome = true;
    } else if (direction == ScrollDirection.reverse && offset > 32) {
      nextShowChrome = false;
    } else if (direction == ScrollDirection.forward) {
      nextShowChrome = true;
    }

    if (nextShowChrome != _showChrome) {
      setState(() => _showChrome = nextShowChrome);
    }
  }

  void _showCreateListDialog(AuthFirestoreService authService, String uid) {
    final controller = TextEditingController();
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New TBR List'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'e.g., Summer Classics',
            ),
          ),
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
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOut,
                  child: _showChrome
                      ? PageTopBar(
                          showBackButton: true,
                          trailingAction: IconButton(
                            icon: Icon(
                              Icons.add,
                              size: 28,
                              color: colorScheme.onSurface,
                            ),
                            onPressed: () =>
                                _showCreateListDialog(authService, uid),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final height = constraints.maxHeight;

                      final isCompactPhone = width < 380;
                      final isTablet = width >= 600 && width < 840;
                      final isWide = width >= 840;
                      final isShortViewport = height < 520;

                      final horizontalPadding = isWide
                          ? 40.0
                          : isTablet
                          ? 36.0
                          : isCompactPhone
                          ? 16.0
                          : 28.0;
                      final titleFontSize = isShortViewport
                          ? 21.0
                          : isWide
                          ? 28.0
                          : isCompactPhone
                          ? 22.0
                          : 26.0;
                      final sectionGap = isShortViewport || isCompactPhone
                          ? 14.0
                          : 20.0;

                      return SingleChildScrollView(
                        controller: _scrollController,
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          sectionGap,
                          horizontalPadding,
                          24,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: Column(
                              children: [
                                Text(
                                  'My TBR Lists',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: titleFontSize,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                SizedBox(height: sectionGap),
                                if (lists.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 28,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.bookmark_border_rounded,
                                          size: isCompactPhone ? 36 : 42,
                                          color: colors.textMuted,
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'No TBR lists yet. Tap + to create one.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: colors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Container(
                                    decoration: BoxDecoration(
                                      color: colors.surfaceCard,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: ListView.separated(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      itemCount: lists.length,
                                      separatorBuilder: (_, _) => Divider(
                                        height: 1,
                                        color: colorScheme.outlineVariant,
                                      ),
                                      itemBuilder: (context, index) {
                                        final list = lists[index] as Map;
                                        final id =
                                            (list['id'] as String?) ?? '';
                                        final name =
                                            (list['name'] as String?) ??
                                            'Untitled List';

                                        return ListTile(
                                          contentPadding: EdgeInsets.symmetric(
                                            horizontal: isCompactPhone
                                                ? 16
                                                : 20,
                                            vertical: isShortViewport ? 2 : 4,
                                          ),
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
                                          onTap: () =>
                                              widget.onSelectList(id, name),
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

class TbrListDetailScreen extends StatefulWidget {
  final String listId;
  final String listName;
  final Function(String bookId) onSelectBook;

  const TbrListDetailScreen({
    super.key,
    required this.listId,
    required this.listName,
    required this.onSelectBook,
  });

  @override
  State<TbrListDetailScreen> createState() => _TbrListDetailScreenState();
}

class _TbrListDetailScreenState extends State<TbrListDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final maxExtent = _scrollController.position.maxScrollExtent;
    final direction = _scrollController.position.userScrollDirection;

    bool nextShowChrome = _showChrome;
    if (offset <= 12 || (maxExtent > 0 && offset >= maxExtent - 24)) {
      nextShowChrome = true;
    } else if (direction == ScrollDirection.reverse && offset > 32) {
      nextShowChrome = false;
    } else if (direction == ScrollDirection.forward) {
      nextShowChrome = true;
    }

    if (nextShowChrome != _showChrome) {
      setState(() => _showChrome = nextShowChrome);
    }
  }

  void _shareListLink(BuildContext context) {
    final ownerUid = (FirebaseAuth.instance.currentUser?.uid ?? '');

    if (ownerUid.isEmpty || widget.listId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not generate share link for this list.'),
        ),
      );
      return;
    }

    final shareUri = Uri.https('biblio.app', '/tbr', {
      'uid': ownerUid,
      'listId': widget.listId.trim(),
    });
    final shareUrl = shareUri.toString();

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
      stream: authService.streamUserTbrListDetail(uid, widget.listId),
      builder: (context, listSnap) {
        final listData = listSnap.data as Map?;
        final resolvedName = (listData?['name'] as String?) ?? widget.listName;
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
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeInOut,
                      child: _showChrome
                          ? PageTopBar(
                              showBackButton: true,
                              trailingAction: IconButton(
                                icon: Icon(
                                  Icons.send_outlined,
                                  size: 22,
                                  color: colorScheme.onSurface,
                                ),
                                onPressed: () => _shareListLink(context),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final height = constraints.maxHeight;

                          final isCompactPhone = width < 380;
                          final isTablet = width >= 600 && width < 840;
                          final isWide = width >= 840;
                          final isShortViewport = height < 520;

                          final horizontalPadding = isWide
                              ? 40.0
                              : isTablet
                              ? 36.0
                              : isCompactPhone
                              ? 16.0
                              : 24.0;
                          final titleFontSize = isShortViewport
                              ? 21.0
                              : isWide
                              ? 28.0
                              : isCompactPhone
                              ? 22.0
                              : 26.0;
                          final headerGap = isShortViewport || isCompactPhone
                              ? 12.0
                              : 18.0;

                          final int rowCount = isWide
                              ? (resolvedBooks.length / 2).ceil()
                              : resolvedBooks.length;

                          return SingleChildScrollView(
                            controller: _scrollController,
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              headerGap,
                              horizontalPadding,
                              24,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: isWide ? 1080 : 680,
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      resolvedName,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: titleFontSize,
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                    SizedBox(height: headerGap),
                                    if (resolvedBooks.isEmpty)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 32,
                                        ),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 460,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.menu_book_outlined,
                                                size: isShortViewport ? 34 : 40,
                                                color: colors.textMuted,
                                              ),
                                              const SizedBox(height: 10),
                                              Text(
                                                'No books in this list yet.',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: colors.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      )
                                    else
                                      ListView.builder(
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        itemCount: rowCount,
                                        itemBuilder: (context, index) {
                                          if (!isWide) {
                                            final book =
                                                resolvedBooks[index]
                                                    as BookModel;
                                            return BookItemCard(
                                              title: book.title,
                                              author: book.author,
                                              coverUrl: book.coverUrl,
                                              rating: book.rating,
                                              onTap: () =>
                                                  widget.onSelectBook(book.id),
                                            );
                                          }

                                          final leftIdx = index * 2;
                                          final rightIdx = leftIdx + 1;
                                          final leftBook =
                                              resolvedBooks[leftIdx]
                                                  as BookModel;
                                          final rightBook =
                                              rightIdx < resolvedBooks.length
                                              ? resolvedBooks[rightIdx]
                                                    as BookModel
                                              : null;

                                          return Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                child: BookItemCard(
                                                  title: leftBook.title,
                                                  author: leftBook.author,
                                                  coverUrl: leftBook.coverUrl,
                                                  rating: leftBook.rating,
                                                  onTap: () =>
                                                      widget.onSelectBook(
                                                        leftBook.id,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(width: 24),
                                              Expanded(
                                                child: rightBook != null
                                                    ? BookItemCard(
                                                        title: rightBook.title,
                                                        author:
                                                            rightBook.author,
                                                        coverUrl:
                                                            rightBook.coverUrl,
                                                        rating:
                                                            rightBook.rating,
                                                        onTap: () =>
                                                            widget.onSelectBook(
                                                              rightBook.id,
                                                            ),
                                                      )
                                                    : const SizedBox.shrink(),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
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
            );
          },
        );
      },
    );
  }
}
