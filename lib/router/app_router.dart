import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/app_models.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/signup_screen.dart';
import '../screens/book_clubs/book_club_detail_screen.dart';
import '../screens/book_clubs/book_club_settings_screen.dart';
import '../screens/book_clubs/club_invite_resolver_screen.dart';
import '../screens/book_clubs/create_book_club_screen.dart';
import '../screens/book_clubs/discussion_feed_screen.dart';
import '../screens/book_clubs/my_book_clubs_screen.dart';
import '../screens/explore/book_club_preview_screen.dart';
import '../screens/explore/book_detail_screen.dart';
import '../screens/explore/explore_screen.dart';
import '../screens/home/homepage_screen.dart';
import '../screens/library/shared_tbr_screen.dart';
import '../screens/notifications/notifications_screen.dart';
import '../screens/profile/account_screen.dart';
import '../screens/read/my_serials_screen.dart';
import '../screens/read/reading_mode_screen.dart';
import '../screens/read/serial_detail_screen.dart';
// import '../screens/tbr/tbr_list_detail_screen.dart';
import '../screens/tbr/tbr_lists_screen.dart';
import '../services/auth_firestore_service.dart';
import '../services/serial_cache_service.dart';
import '../services/serial_importer_and_delivery_service.dart';
import '../utils/share_links.dart';
import '../widgets/monthly_issues_chart.dart';

class GoRouterRefreshStream extends ChangeNotifier {
  late final StreamSubscription<dynamic> _subscription;

  GoRouterRefreshStream(Stream<User?> stream) {
    _subscription = stream
        .map((user) => user?.uid)
        .distinct()
        .listen((_) => notifyListeners());
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

class AppRouter {
  AppRouter({
    required this.authService,
    required this.serialService,
    required this.cacheService,
  });

  final AuthFirestoreService authService;
  final SerialImporterAndDeliveryService serialService;
  final SerialCacheService cacheService;

  static final rootNavigatorKey = GlobalKey<NavigatorState>(
    debugLabel: 'biblioRootNav',
  );

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  late final GoRouter router = GoRouter(
    refreshListenable: GoRouterRefreshStream(authService.authStateChanges),
    redirect: (context, state) {
      final isLoggedIn = authService.currentFirebaseUser != null;
      final path = state.matchedLocation;
      final isAuthRoute = path == '/login' || path == '/signup';

      // Normalize custom scheme deep links (biblio://...) if received directly
      final normalized = BiblioShareLinks.normalizeIncomingUriToRoute(
        state.uri,
      );
      if (normalized != null && normalized != state.uri.toString()) {
        if (!isLoggedIn) {
          final encoded = Uri.encodeComponent(normalized);
          return '/login?redirect=$encoded';
        }
        return normalized;
      }

      if (!isLoggedIn && !isAuthRoute) {
        final fullTarget = state.uri.toString();
        if (fullTarget.isNotEmpty && fullTarget != '/home') {
          final encoded = Uri.encodeComponent(fullTarget);
          return '/login?redirect=$encoded';
        }
        return '/login';
      }

      if (isLoggedIn && isAuthRoute) {
        final redirectParam = state.uri.queryParameters['redirect'];
        if (redirectParam != null && redirectParam.isNotEmpty) {
          return Uri.decodeComponent(redirectParam);
        }
        return '/home';
      }

      return null;
    },
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    errorBuilder: (context, state) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.go('/home');
        }
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    },
    routes: [
      GoRoute(
        path: '/login',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final redirectParam = state.uri.queryParameters['redirect'];
          final signupTarget = (redirectParam != null && redirectParam.isNotEmpty)
              ? '/signup?redirect=${Uri.encodeComponent(redirectParam)}'
              : '/signup';
          return LoginScreen(
            onNavigateToSignUp: () => context.go(signupTarget),
          );
        },
      ),
      GoRoute(
        path: '/signup',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final redirectParam = state.uri.queryParameters['redirect'];
          final loginTarget = (redirectParam != null && redirectParam.isNotEmpty)
              ? '/login?redirect=${Uri.encodeComponent(redirectParam)}'
              : '/login';
          return SignUpScreen(
            onNavigateToLogin: () => context.go(loginTarget),
          );
        },
      ),

      // 1. Shared Book Link: https://biblio.app/book/:bookId
      GoRoute(
        path: '/book/:bookId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final uid = authService.currentFirebaseUser?.uid ?? '';
          final bookId = state.pathParameters['bookId'] ?? '';
          return StreamBuilder(
            stream: authService.streamUserProfile(uid),
            builder: (context, userSnap) {
              final user = userSnap.data as AppUser?;
              final hideSpoilers = user?.hideSpoilersByDefault ?? true;
              return StreamBuilder(
                stream: authService.streamBooks(),
                builder: (context, booksSnap) {
                  final books = (booksSnap.data as List?)?.cast<BookModel>() ??
                      const <BookModel>[];
                  final matched = books.where((b) => b.id == bookId).toList();
                  final book = matched.isNotEmpty ? matched.first : null;
                  return BookDetailScreen(
                    bookId: bookId,
                    title: book?.title ?? 'Loading...',
                    author: book?.author ?? '',
                    releaseYear: book?.releaseYear ?? 0,
                    totalIssues: book?.totalIssues ?? 1,
                    summary: book?.summary ?? '',
                    hideSpoilersByDefault: hideSpoilers,
                  );
                },
              );
            },
          );
        },
      ),

      // 2. Shared TBR List Link: https://biblio.app/tbr?uid=...&listId=...
      GoRoute(
        path: '/tbr',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final parsed = BiblioShareLinks.parseTbrUri(state.uri);
          final ownerUid = parsed?['uid']?.toString() ??
              state.uri.queryParameters['uid'] ??
              '';
          final listId = parsed?['listId']?.toString() ??
              state.uri.queryParameters['listId'] ??
              '';
          return SharedTbrScreen(
            ownerUid: ownerUid,
            listId: listId,
            onOpenBook: (bookId) => context.push('/explore/book/$bookId'),
          );
        },
      ),

      // 2b. Path-style TBR Link: https://biblio.app/tbr/:ownerUid/:listId
      GoRoute(
        path: '/tbr/:ownerUid/:listId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final ownerUid = state.pathParameters['ownerUid'] ?? '';
          final listId = state.pathParameters['listId'] ?? '';
          return SharedTbrScreen(
            ownerUid: ownerUid,
            listId: listId,
            onOpenBook: (bookId) => context.push('/explore/book/$bookId'),
          );
        },
      ),

      // 3. Public & Private Book Club Invite Link: https://biblio.app/club/:clubId?code=...
      GoRoute(
        path: '/club/:clubId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final clubId = state.pathParameters['clubId'] ?? '';
          final code = state.uri.queryParameters['code'];
          return ClubInviteResolverScreen(
            clubId: clubId,
            inviteCode: code,
          );
        },
      ),

      // 4. Invite-Code Direct Link: https://biblio.app/join/:inviteCode or /join?code=...
      GoRoute(
        path: '/join',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final code = state.uri.queryParameters['code'] ?? '';
          return ClubInviteResolverScreen(inviteCode: code);
        },
      ),
      GoRoute(
        path: '/join/:inviteCode',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final code = state.pathParameters['inviteCode'] ?? '';
          return ClubInviteResolverScreen(inviteCode: code);
        },
      ),

      // Reader Route
      GoRoute(
        path: '/reader/:bookId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final uid = authService.currentFirebaseUser?.uid ?? '';
          final bookId = state.pathParameters['bookId'] ?? '';
          final issueParam =
              int.tryParse(state.uri.queryParameters['issue'] ?? '1') ?? 1;

          return StreamBuilder(
            stream: authService.streamUserProfile(uid),
            builder: (context, userSnap) {
              final user = userSnap.data as AppUser?;
              final isPremium = user?.subscriptionStatus == 'premium';

              return StreamBuilder(
                stream: authService.streamBooks(),
                builder: (context, booksSnap) {
                  final books = (booksSnap.data as List?) ?? const [];
                  final matched = books
                      .where((b) => (b as BookModel).id == bookId)
                      .toList();
                  final book =
                      matched.isNotEmpty ? matched.first as BookModel : null;
                  final totalIssues = (book?.totalIssues ?? 1).clamp(1, 9999);
                  final clampedIssue = issueParam.clamp(1, totalIssues);

                  return StreamBuilder(
                    stream: serialService.streamSchedule(uid, bookId),
                    builder: (context, schedSnap) {
                      final schedule =
                          schedSnap.data as SerialSubscriptionSchedule?;
                      final isPaused = schedule?.status == 'paused';
                      final highestDownloaded =
                          schedule?.highestDownloadedIssue ?? 1;

                      final cachedIssue = cacheService.getCachedIssue(
                        bookId,
                        clampedIssue,
                      );
                      final contentToDisplay = cachedIssue != null
                          ? cachedIssue.content
                          : 'Issue $clampedIssue has not been downloaded yet.\n\n'
                              'Issues are delivered on your schedule and cached locally once downloaded.';

                      return ReadingModeScreen(
                        bookId: bookId,
                        bookTitle: book?.title ?? 'Serial',
                        currentIssue: clampedIssue,
                        totalIssues: totalIssues,
                        hasNextIssueAvailable: clampedIssue < highestDownloaded,
                        isPremiumUser: isPremium,
                        isPaused: isPaused,
                        intervalHours: schedule?.intervalHours ?? 24,
                        preferredDeliveryHour:
                            schedule?.preferredDeliveryHour ?? 9,
                        issueContent: contentToDisplay,
                        onNavigateToIssue: (targetIssue) =>
                            context.pushReplacement(
                          '/reader/$bookId?issue=$targetIssue',
                        ),
                        onTogglePause: (pauseValue) async {
                          await serialService.setSerialPaused(
                            uid: uid,
                            bookId: bookId,
                            isPaused: pauseValue,
                          );
                        },
                        onSaveCustomSchedule:
                            (intervalHours, preferredHour) async {
                          await serialService.updateCustomSchedule(
                            uid: uid,
                            bookId: bookId,
                            isPremiumUser: isPremium,
                            intervalHours: intervalHours,
                            preferredDeliveryHour: preferredHour,
                          );
                        },
                        onDeleteSerial: () async {
                          await serialService.deleteSerial(
                            uid: uid,
                            bookId: bookId,
                          );
                          if (context.mounted) {
                            context.go('/read');
                          }
                        },
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),

      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return Scaffold(
            body: navigationShell,
            bottomNavigationBar: BottomNavigationBar(
              currentIndex: navigationShell.currentIndex,
              type: BottomNavigationBarType.fixed,
              onTap: (index) => navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              ),
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.home_outlined),
                  activeIcon: Icon(Icons.home),
                  label: 'Home',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.search),
                  label: 'Explore',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.menu_book_outlined),
                  activeIcon: Icon(Icons.menu_book),
                  label: 'Read',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.groups_outlined),
                  activeIcon: Icon(Icons.groups),
                  label: 'Clubs',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.person_outline),
                  activeIcon: Icon(Icons.person),
                  label: 'Account',
                ),
              ],
            ),
          );
        },
        branches: [
          // Tab 0: Home
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => HomePageScreen(
                  onOpenExplore: () => context.go('/explore'),
                  onOpenReader: (bookId) =>
                      context.push('/reader/$bookId?issue=1'),
                  onOpenAllNotifications: () =>
                      context.push('/home/notifications'),
                  onOpenTbrLists: () => context.push('/home/tbr'),
                ),
                routes: [
                  GoRoute(
                    path: 'notifications',
                    builder: (context, state) => const NotificationsScreen(),
                  ),
                  GoRoute(
                    path: 'tbr',
                    builder: (context, state) => TbrListsScreen(
                      onSelectList: (listId, listName) => context.push(
                        '/home/tbr/$listId?name=${Uri.encodeComponent(listName)}',
                      ),
                    ),
                    routes: [
                      GoRoute(
                        path: ':listId',
                        builder: (context, state) {
                          final listId = state.pathParameters['listId'] ?? '';
                          final listName =
                              state.uri.queryParameters['name'] ?? 'TBR List';
                          return TbrListDetailScreen(
                            listId: listId,
                            listName: listName,
                            onSelectBook: (bookId) =>
                                context.push('/explore/book/$bookId'),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),

          // Tab 1: Explore
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (context, state) {
                  final uid = authService.currentFirebaseUser?.uid ?? '';
                  return StreamBuilder(
                    stream: authService.streamUserProfile(uid),
                    builder: (context, userSnap) {
                      final user = userSnap.data as AppUser?;
                      final isPremium = user?.subscriptionStatus == 'premium';
                      return ExploreScreen(
                        isPremiumUser: isPremium,
                        onOpenBook: (bookId) =>
                            context.push('/explore/book/$bookId'),
                        onOpenClubPreview: (clubId) =>
                            context.push('/explore/club/$clubId'),
                        onOpenCollection: (categoryTitle, isBookClub) {},
                      );
                    },
                  );
                },
                routes: [
                  GoRoute(
                    path: 'book/:bookId',
                    builder: (context, state) {
                      final uid = authService.currentFirebaseUser?.uid ?? '';
                      final bookId = state.pathParameters['bookId'] ?? '';
                      return StreamBuilder(
                        stream: authService.streamUserProfile(uid),
                        builder: (context, userSnap) {
                          final user = userSnap.data as AppUser?;
                          final hideSpoilers =
                              user?.hideSpoilersByDefault ?? true;
                          return StreamBuilder(
                            stream: authService.streamBooks(),
                            builder: (context, booksSnap) {
                              final books =
                                  (booksSnap.data as List?)?.cast<BookModel>() ??
                                      const <BookModel>[];
                              final matched =
                                  books.where((b) => b.id == bookId).toList();
                              final book =
                                  matched.isNotEmpty ? matched.first : null;
                              return BookDetailScreen(
                                bookId: bookId,
                                title: book?.title ?? '',
                                author: book?.author ?? '',
                                releaseYear: book?.releaseYear ?? 0,
                                totalIssues: book?.totalIssues ?? 0,
                                summary: book?.summary ?? '',
                                hideSpoilersByDefault: hideSpoilers,
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                  GoRoute(
                    path: 'club/:clubId',
                    builder: (context, state) {
                      final clubId = state.pathParameters['clubId'] ?? '';
                      return StreamBuilder(
                        stream: authService.streamPublicClubs(),
                        builder: (context, clubsSnap) {
                          final clubs = (clubsSnap.data as List?)
                                  ?.cast<BookClubModel>() ??
                              const <BookClubModel>[];
                          final matched =
                              clubs.where((c) => c.id == clubId).toList();
                          final club =
                              matched.isNotEmpty ? matched.first : null;
                          return BookClubPreviewScreen(
                            clubId: clubId,
                            clubName: club?.name ?? '',
                            memberCount: club?.memberIds.length ?? 0,
                            genre: club?.genre ?? 'General',
                            hostName: club?.hostId ?? '',
                            description: club?.bookTitle ?? '',
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ],
          ),

          // Tab 2: Read (My Serials)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/read',
                builder: (context, state) {
                  final uid = authService.currentFirebaseUser?.uid ?? '';
                  return StreamBuilder(
                    stream: authService.streamBooks(),
                    builder: (context, booksSnap) {
                      final books =
                          (booksSnap.data as List?)?.cast<BookModel>() ??
                              const <BookModel>[];
                      final bookById = {for (final b in books) b.id: b};
                      return StreamBuilder(
                        stream: authService.streamUserSerialProgress(uid),
                        builder: (context, progressSnap) {
                          final progressList = (progressSnap.data as List?)
                                  ?.cast<SerialProgressModel>() ??
                              const <SerialProgressModel>[];
                          final entries = progressList.map((p) {
                            final book = bookById[p.bookId];
                            return SerialLibraryEntry(
                              bookId: p.bookId,
                              title: book?.title ?? p.bookId,
                              author: book?.author ?? '',
                              status: p.status,
                              progress: p.progress,
                            );
                          }).toList();
                          return MySerialsScreen(
                            entries: entries,
                            onSelectSerial: (entry) =>
                                context.push('/read/serial/${entry.bookId}'),
                          );
                        },
                      );
                    },
                  );
                },
                routes: [
                  GoRoute(
                    path: 'serial/:bookId',
                    builder: (context, state) {
                      final uid = authService.currentFirebaseUser?.uid ?? '';
                      final bookId = state.pathParameters['bookId'] ?? '';
                      return StreamBuilder(
                        stream: authService.streamUserProfile(uid),
                        builder: (context, userSnap) {
                          final user = userSnap.data as AppUser?;
                          final isPremium =
                              user?.subscriptionStatus == 'premium';
                          return StreamBuilder(
                            stream: authService.streamBooks(),
                            builder: (context, booksSnap) {
                              final books =
                                  (booksSnap.data as List?) ?? const [];
                              final matched = books
                                  .where((b) => (b as BookModel).id == bookId)
                                  .toList();
                              final book = matched.isNotEmpty
                                  ? matched.first as BookModel
                                  : null;
                              final totalIssues = book?.totalIssues ?? 1;
                              return StreamBuilder(
                                stream: authService.streamUserSerialProgress(
                                  uid,
                                ),
                                builder: (context, progSnap) {
                                  final progList =
                                      (progSnap.data as List?) ?? const [];
                                  final matchedProg = progList
                                      .where(
                                        (p) =>
                                            (p as SerialProgressModel).bookId ==
                                            bookId,
                                      )
                                      .toList();
                                  final prog = matchedProg.isNotEmpty
                                      ? matchedProg.first
                                          as SerialProgressModel
                                      : null;
                                  final downloadedNums = cacheService
                                      .getDownloadedIssueNumbers(bookId);
                                  final issueItems = List.generate(
                                    totalIssues,
                                    (idx) {
                                      final issueNum = idx + 1;
                                      final isDownloaded =
                                          downloadedNums.contains(issueNum);
                                      final isCompleted = prog != null &&
                                          issueNum < prog.currentIssue;
                                      return SerialIssueItem(
                                        issueNumber: issueNum,
                                        title: isDownloaded
                                            ? 'Issue $issueNum (Downloaded)'
                                            : 'Issue $issueNum (Scheduled)',
                                        progress: isCompleted ? 1.0 : 0.0,
                                        isCompleted: isCompleted,
                                      );
                                    },
                                  );
                                  return SerialDetailScreen(
                                    bookId: bookId,
                                    title: book?.title ?? '',
                                    author: book?.author ?? '',
                                    releaseYear: book?.releaseYear ?? 0,
                                    overallProgress: prog?.progress ?? 0.0,
                                    isPremiumUser: isPremium,
                                    isPaused: prog?.isPaused ?? false,
                                    highestDownloadedIssue:
                                        downloadedNums.isNotEmpty
                                            ? (downloadedNums.last as int)
                                            : 1,
                                    issues: issueItems,
                                    onOpenIssue: (issueNum) => context.push(
                                      '/reader/$bookId?issue=$issueNum',
                                    ),
                                    onDeleteSerial: () async {
                                      await serialService.deleteSerial(
                                        uid: uid,
                                        bookId: bookId,
                                      );
                                      if (context.mounted) {
                                        context.pop();
                                      }
                                    },
                                  );
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ],
          ),

          // Tab 3: Book Clubs
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/clubs',
                builder: (context, state) {
                  final uid = authService.currentFirebaseUser?.uid ?? '';
                  return StreamBuilder(
                    stream: authService.streamUserClubs(uid),
                    builder: (context, clubsSnap) {
                      final clubs = (clubsSnap.data as List?)
                              ?.cast<BookClubModel>() ??
                          const <BookClubModel>[];
                      final hosted = clubs
                          .where((c) => c.hostId == uid)
                          .map(
                            (c) => BookClubListItem(
                              clubId: c.id,
                              name: c.name,
                              bookTitle: c.bookTitle,
                              coverUrl: c.coverUrl,
                              isPrivate: c.isPrivate,
                              isHost: true,
                            ),
                          )
                          .toList();
                      final participating = clubs
                          .where((c) => c.hostId != uid)
                          .map(
                            (c) => BookClubListItem(
                              clubId: c.id,
                              name: c.name,
                              bookTitle: c.bookTitle,
                              coverUrl: c.coverUrl,
                              isPrivate: c.isPrivate,
                              isHost: false,
                            ),
                          )
                          .toList();
                      return MyBookClubsScreen(
                        participatingClubs: participating,
                        hostedClubs: hosted,
                        onSelectClub: (club) =>
                            context.push('/clubs/${club.clubId}'),
                        onCreateClub: () => context.push('/clubs/create'),
                        onSeeAll: (sectionTitle, list) =>
                            ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$sectionTitle (${list.length})'),
                          ),
                        ),
                      );
                    },
                  );
                },
                routes: [
                  GoRoute(
                    path: 'create',
                    builder: (context, state) {
                      final uid = authService.currentFirebaseUser?.uid ?? '';
                      return StreamBuilder(
                        stream: authService.streamBooks(),
                        builder: (context, booksSnap) {
                          final books =
                              (booksSnap.data as List?)?.cast<BookModel>() ??
                                  const <BookModel>[];
                          final availableBooks = books
                              .map((b) => {'id': b.id, 'title': b.title})
                              .toList();
                          return CreateBookClubScreen(
                            availableBooks: availableBooks,
                            onSubmit: (payload) async {
                              final selected = books
                                  .where(
                                      (b) => b.id == payload.selectedBookId)
                                  .toList();
                              final bookTitle = selected.isNotEmpty
                                  ? selected.first.title
                                  : '';
                              final newClub = BookClubModel(
                                id: '',
                                name: payload.name,
                                hostId: uid,
                                bookId: payload.selectedBookId,
                                bookTitle: bookTitle,
                                genre: payload.genre,
                                maxParticipants: payload.maxParticipants,
                                deadline: payload.deadline,
                                isPrivate: payload.isPrivate,
                                inviteCode: payload.inviteCode,
                                memberIds: [uid],
                                createdAt: DateTime.now(),
                              );
                              await authService.createBookClub(newClub);
                              if (context.mounted) {
                                context.pop();
                              }
                            },
                          );
                        },
                      );
                    },
                  ),
                  GoRoute(
                    path: ':clubId',
                    builder: (context, state) {
                      final uid = authService.currentFirebaseUser?.uid ?? '';
                      final clubId = state.pathParameters['clubId'] ?? '';
                      return StreamBuilder(
                        stream: authService.streamUserProfile(uid),
                        builder: (context, userSnap) {
                          final user = userSnap.data as AppUser?;
                          final hideSpoilers =
                              user?.hideSpoilersByDefault ?? true;
                          return StreamBuilder(
                            stream: authService.streamUserClubs(uid),
                            builder: (context, clubsSnap) {
                              final clubs = (clubsSnap.data as List?)
                                      ?.cast<BookClubModel>() ??
                                  const <BookClubModel>[];
                              final matched =
                                  clubs.where((c) => c.id == clubId).toList();
                              final club =
                                  matched.isNotEmpty ? matched.first : null;
                              return StreamBuilder(
                                stream: authService.streamUserSerialProgress(
                                  uid,
                                ),
                                builder: (context, progSnap) {
                                  final progList = (progSnap.data as List?)
                                          ?.cast<SerialProgressModel>() ??
                                      const <SerialProgressModel>[];
                                  final matchedProg = progList
                                      .where((p) => p.bookId == club?.bookId)
                                      .toList();
                                  final progress = matchedProg.isNotEmpty
                                      ? matchedProg.first.progress
                                      : 0.0;
                                  return BookClubDetailScreen(
                                    clubId: clubId,
                                    clubName: club?.name ?? '',
                                    bookId: club?.bookId ?? '',
                                    bookTitle: club?.bookTitle ?? '',
                                    bookCoverUrl: club?.coverUrl,
                                    readingProgress: progress,
                                    hideSpoilersByDefault: hideSpoilers,
                                    latestPost: null,
                                    onOpenReader: () => context.push(
                                      '/reader/${club?.bookId ?? ''}?issue=1',
                                    ),
                                    onStartReply: (_) => context.push(
                                      '/clubs/$clubId/discussions',
                                    ),
                                    onSeeAllDiscussions: () => context.push(
                                      '/clubs/$clubId/discussions',
                                    ),
                                    onOpenSettings: () => context.push(
                                      '/clubs/$clubId/settings',
                                    ),
                                  );
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                    routes: [
                      GoRoute(
                        path: 'discussions',
                        builder: (context, state) {
                          final uid =
                              authService.currentFirebaseUser?.uid ?? '';
                          final clubId = state.pathParameters['clubId'] ?? '';
                          return StreamBuilder(
                            stream: authService.streamUserClubs(uid),
                            builder: (context, clubsSnap) {
                              final clubs = (clubsSnap.data as List?)
                                      ?.cast<BookClubModel>() ??
                                  const <BookClubModel>[];
                              final matched =
                                  clubs.where((c) => c.id == clubId).toList();
                              final isHost = matched.isNotEmpty &&
                                  matched.first.hostId == uid;
                              return DiscussionFeedScreen(
                                clubId: clubId,
                                isHost: isHost,
                                posts: const [],
                              );
                            },
                          );
                        },
                      ),
                      GoRoute(
                        path: 'settings',
                        builder: (context, state) {
                          final uid =
                              authService.currentFirebaseUser?.uid ?? '';
                          final clubId = state.pathParameters['clubId'] ?? '';
                          return StreamBuilder(
                            stream: authService.streamUserClubs(uid),
                            builder: (context, clubsSnap) {
                              final clubs = (clubsSnap.data as List?)
                                      ?.cast<BookClubModel>() ??
                                  const <BookClubModel>[];
                              final matched =
                                  clubs.where((c) => c.id == clubId).toList();
                              final club =
                                  matched.isNotEmpty ? matched.first : null;
                              return BookClubSettingsScreen(
                                clubId: clubId,
                                initialName: club?.name ?? '',
                                initialIsPrivate: club?.isPrivate ?? false,
                                inviteLink: 'https://biblio.app/clubs/$clubId',
                                currentBookTitle: club?.bookTitle ?? '',
                                genre: club?.genre,
                                maxParticipants: club?.maxParticipants,
                                deadline: club?.deadline,
                                memberNames: club?.memberIds ?? const [],
                                isHost: club?.hostId == uid,
                                onLeaveClub: () => context.go('/clubs'),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),

          // Tab 4: Account
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/account',
                builder: (context, state) {
                  final uid = authService.currentFirebaseUser?.uid ?? '';
                  return StreamBuilder(
                    stream: authService.streamUserProfile(uid),
                    builder: (context, userSnap) {
                      if (userSnap.connectionState == ConnectionState.waiting &&
                          !userSnap.hasData) {
                        return const Scaffold(
                          body: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final user = userSnap.data as AppUser?;
                      final username = user?.username ?? '';
                      final fullName = (user?.fullName.isNotEmpty ?? false)
                          ? user!.fullName
                          : username;
                      final email = user?.email ??
                          authService.currentFirebaseUser?.email ??
                          '';
                      final joinedDate =
                          user != null ? _formatDate(user.createdAt) : '';
                      return StreamBuilder(
                        stream: authService.streamUserClubs(uid),
                        builder: (context, clubsSnap) {
                          final clubs = (clubsSnap.data as List?)
                                  ?.cast<BookClubModel>() ??
                              const <BookClubModel>[];
                          return StreamBuilder(
                            stream: authService.streamUserMonthlyStats(uid),
                            builder: (context, statsSnap) {
                              final rawStats =
                                  (statsSnap.data as List?) ?? const [];
                              final monthlyPoints = rawStats.map((item) {
                                final m = item as Map;
                                return MonthlyIssuePoint(
                                  label: (m['label'] as String?) ?? '',
                                  issuesRead:
                                      (m['issuesRead'] as num?)?.toInt() ?? 0,
                                );
                              }).toList();
                              return AccountScreen(
                                username: username,
                                fullName: fullName,
                                email: email,
                                joinedDate: joinedDate,
                                avatarUrl:
                                    (user?.profileImageUrl.isNotEmpty ?? false)
                                        ? user!.profileImageUrl
                                        : null,
                                clubsJoinedCount: clubs.length,
                                badgeNames: user?.badgeNames ?? const [],
                                hideSpoilersByDefault:
                                    user?.hideSpoilersByDefault ?? true,
                                onHideSpoilersChanged: (val) {
                                  if (uid.isNotEmpty) {
                                    authService.updateSpoilerPreference(
                                      uid,
                                      val,
                                    );
                                  }
                                },
                                monthlyStats: monthlyPoints,
                                onLogout: () async {
                                  await authService.signOut();
                                  if (context.mounted) {
                                    context.go('/login');
                                  }
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ],
      ),
    ],
  );
}