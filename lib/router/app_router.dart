import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../screens/auth/login_screen.dart';
import '../screens/auth/signup_screen.dart';
import '../screens/book_clubs/book_club_detail_screen.dart';
import '../screens/book_clubs/book_club_settings_screen.dart';
import '../screens/book_clubs/create_book_club_screen.dart';
import '../screens/book_clubs/discussion_feed_screen.dart';
import '../screens/book_clubs/my_book_clubs_screen.dart';
import '../screens/explore/book_club_preview_screen.dart';
import '../screens/explore/book_detail_screen.dart';
import '../screens/explore/explore_screen.dart';
import '../screens/home/homepage_screen.dart';
import '../screens/notifications/notifications_screen.dart';
import '../screens/profile/account_screen.dart';
import '../screens/read/my_serials_screen.dart';
import '../screens/read/reading_mode_screen.dart';
import '../screens/read/serial_detail_screen.dart';
// import '../screens/tbr/tbr_list_detail_screen.dart';
import '../screens/tbr/tbr_lists_screen.dart';
import '../widgets/discussion_post_card.dart';
import '../widgets/monthly_issues_chart.dart';

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
// import 'package:flutter/material.dart';
// import 'package:go_router/go_router.dart';

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

class AppRouter {
  AppRouter({
    required this.hideSpoilersByDefault,
    required this.onHideSpoilersChanged,
  });

  final bool hideSpoilersByDefault;
  final ValueChanged<bool> onHideSpoilersChanged;

  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>(debugLabel: 'biblioRootNav');

  late final GoRouter router = GoRouter(
    refreshListenable: GoRouterRefreshStream(
      FirebaseAuth.instance.authStateChanges(),
    ),
    redirect: (context, state) {
      final isLoggedIn = FirebaseAuth.instance.currentUser != null;
      final path = state.matchedLocation;
      final isAuthRoute = path == '/login' || path == '/signup';

      if (!isLoggedIn && !isAuthRoute) {
        return '/login';
      }
      if (isLoggedIn && isAuthRoute) {
        return '/home';
      }
      return null;
    },
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Biblio')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('No route found for: ${state.uri}'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => context.go('/home'),
              child: const Text('Go to Home'),
            ),
          ],
        ),
      ),
    ),
    routes: [
      GoRoute(
        path: '/login',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) =>
            LoginScreen(onNavigateToSignUp: () => context.go('/signup')),
      ),
      GoRoute(
        path: '/signup',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) =>
            SignUpScreen(onNavigateToLogin: () => context.go('/login')),
      ),
      GoRoute(
        path: '/reader/:bookId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? 'book_1';
          final issueParam =
              int.tryParse(state.uri.queryParameters['issue'] ?? '1') ?? 1;
          const totalIssues = 24;

          return ReadingModeScreen(
            bookTitle: 'Serial ($bookId)',
            currentIssue: issueParam.clamp(1, totalIssues),
            totalIssues: totalIssues,
            hasNextIssueAvailable: issueParam < totalIssues,
            isPremiumUser: true,
            issueContent:
                'Reading "$bookId" — Issue $issueParam of $totalIssues.\n\n'
                'Deep-linked via /reader/$bookId?issue=$issueParam.',
            onNavigateToIssue: (targetIssue) =>
                context.go('/reader/$bookId?issue=$targetIssue'),
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          // Adapt your MainShell widget to receive `navigationShell` or
          // use `navigationShell.currentIndex` and `navigationShell.goBranch(...)`.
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
                builder: (context, state) => ExploreScreen(
                  isPremiumUser: true,
                  onOpenBook: (bookId) => context.push('/explore/book/$bookId'),
                  onOpenClubPreview: (clubId) =>
                      context.push('/explore/club/$clubId'),
                  onOpenCollection: (categoryTitle, isBookClub) =>
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Collection: $categoryTitle')),
                      ),
                ),
                routes: [
                  GoRoute(
                    path: 'book/:bookId',
                    builder: (context, state) {
                      final bookId = state.pathParameters['bookId'] ?? 'b1';
                      return BookDetailScreen(
                        bookId: bookId,
                        title: 'Pride and Prejudice',
                        author: 'Jane Austen',
                        releaseYear: 1813,
                        totalIssues: 30,
                        summary: 'Serialized classic loaded via deep link or Explore.',
                        hideSpoilersByDefault: hideSpoilersByDefault,
                      );
                    },
                  ),
                  GoRoute(
                    path: 'club/:clubId',
                    builder: (context, state) {
                      final clubId = state.pathParameters['clubId'] ?? 'c1';
                      return BookClubPreviewScreen(
                        clubId: clubId,
                        clubName: 'Biblio Readers Club',
                        memberCount: 24,
                        genre: 'Classics',
                        hostName: 'Alex',
                        description: 'Weekly serialized issue discussions and reading check-ins.',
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
                builder: (context, state) => MySerialsScreen(
                  entries: const [
                    SerialLibraryEntry(
                      bookId: 's1',
                      title: 'Pride and Prejudice',
                      author: 'Jane Austen',
                      status: 'subscribed',
                      progress: 0.42,
                    ),
                    SerialLibraryEntry(
                      bookId: 's2',
                      title: 'Dracula',
                      author: 'Bram Stoker',
                      status: 'paused',
                      progress: 0.25,
                    ),
                    SerialLibraryEntry(
                      bookId: 's3',
                      title: 'The Great Gatsby',
                      author: 'F. Scott Fitzgerald',
                      status: 'completed',
                      progress: 1.0,
                    ),
                  ],
                  onSelectSerial: (entry) =>
                      context.push('/read/serial/${entry.bookId}'),
                ),
                routes: [
                  GoRoute(
                    path: 'serial/:bookId',
                    builder: (context, state) {
                      final bookId = state.pathParameters['bookId'] ?? 's1';
                      return SerialDetailScreen(
                        bookId: bookId,
                        title: 'Pride and Prejudice',
                        author: 'Jane Austen',
                        releaseYear: 1813,
                        overallProgress: 0.42,
                        isPremiumUser: true,
                        issues: const [
                          SerialIssueItem(
                            issueNumber: 1,
                            title: 'Opening Dispatch',
                            progress: 1.0,
                            isCompleted: true,
                          ),
                          SerialIssueItem(
                            issueNumber: 2,
                            title: 'Evening Arrival',
                            progress: 0.56,
                            isCompleted: false,
                          ),
                        ],
                        onOpenIssue: (issueNum) =>
                            context.push('/reader/$bookId?issue=$issueNum'),
                        onDeleteSerial: () => context.pop(),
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
                builder: (context, state) => MyBookClubsScreen(
                  participatingClubs: const [
                    BookClubListItem(
                      clubId: 'club_1',
                      name: 'Cool Book Club',
                      bookTitle: 'Pride and Prejudice',
                      rating: 4,
                      isHost: false,
                    ),
                  ],
                  hostedClubs: const [
                    BookClubListItem(
                      clubId: 'club_2',
                      name: 'Evening Classics',
                      bookTitle: 'Dracula',
                      rating: 5,
                      isPrivate: true,
                      isHost: true,
                    ),
                  ],
                  onSelectClub: (club) => context.push('/clubs/${club.clubId}'),
                  onCreateClub: () => context.push('/clubs/create'),
                  onSeeAll: (sectionTitle, clubs) =>
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('$sectionTitle (${clubs.length})'),
                        ),
                      ),
                ),
                routes: [
                  GoRoute(
                    path: 'create',
                    builder: (context, state) => CreateBookClubScreen(
                      availableBooks: const [
                        {'id': 'b1', 'title': 'Pride and Prejudice'},
                        {'id': 'b2', 'title': 'Dracula'},
                      ],
                      onSubmit: (payload) {
                        context.pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Created "${payload.name}"')),
                        );
                      },
                    ),
                  ),
                  GoRoute(
                    path: ':clubId',
                    builder: (context, state) {
                      final clubId = state.pathParameters['clubId'] ?? 'club_1';
                      final samplePost = DiscussionPostCard(
                        postId: 'post_1',
                        authorName: 'Host',
                        formattedDate: '03/12/2026 17:00',
                        bodyText: 'Discussion question of the week: What stood out in this issue?',
                        hideSpoilerByDefault: hideSpoilersByDefault,
                        commentCount: 1,
                        postReactions: const {'like': 3, 'heart': 2},
                        onReactPost: (_) {},
                        onReactComment: (_, _) {},
                        onReply: (_) {},
                      );

                      return BookClubDetailScreen(
                        clubId: clubId,
                        clubName: 'Cool Book Club',
                        bookId: 'b1',
                        bookTitle: 'Pride and Prejudice',
                        readingProgress: 0.42,
                        hideSpoilersByDefault: hideSpoilersByDefault,
                        latestPost: samplePost,
                        onOpenReader: () => context.push('/reader/b1?issue=1'),
                        onStartReply: (_) =>
                            context.push('/clubs/$clubId/discussions'),
                        onSeeAllDiscussions: () =>
                            context.push('/clubs/$clubId/discussions'),
                        onOpenSettings: () =>
                            context.push('/clubs/$clubId/settings'),
                      );
                    },
                    routes: [
                      GoRoute(
                        path: 'discussions',
                        builder: (context, state) {
                          final clubId = state.pathParameters['clubId'] ?? '';
                          return DiscussionFeedScreen(
                            clubId: clubId,
                            isHost: true,
                            posts: const [],
                          );
                        },
                      ),
                      GoRoute(
                        path: 'settings',
                        builder: (context, state) {
                          final clubId = state.pathParameters['clubId'] ?? '';
                          return BookClubSettingsScreen(
                            clubId: clubId,
                            initialName: 'Cool Book Club',
                            initialIsPrivate: false,
                            inviteLink: 'https://biblio.app/clubs/$clubId',
                            currentBookTitle: 'Pride and Prejudice',
                            memberNames: const ['Host', 'Jordan', 'Taylor'],
                            isHost: true,
                            onLeaveClub: () => context.go('/clubs'),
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
                builder: (context, state) => AccountScreen(
                  username: 'JiaraMartins',
                  fullName: 'Jiara Martins',
                  email: 'hello@biblio.app',
                  joinedDate: '01/09/2025',
                  clubsJoinedCount: 2,
                  badgeNames: const ['7-Day Streak', 'First Club'],
                  hideSpoilersByDefault: hideSpoilersByDefault,
                  onHideSpoilersChanged: onHideSpoilersChanged,
                  monthlyStats: const [
                    MonthlyIssuePoint(label: 'Aug', issuesRead: 10),
                    MonthlyIssuePoint(label: 'Sep', issuesRead: 18),
                    MonthlyIssuePoint(label: 'Oct', issuesRead: 24),
                    MonthlyIssuePoint(label: 'Nov', issuesRead: 33),
                  ],
                  onLogout: () => context.go('/login'),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
