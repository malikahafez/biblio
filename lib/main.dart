import 'dart:async';

import 'package:biblio/services/push_notification_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'providers/theme_provider.dart';
import 'services/serial_cache_service.dart';
import 'services/serial_importer_and_delivery_service.dart';
import 'router/app_router.dart';
import 'services/auth_firestore_service.dart';
import 'services/spoiler_detection_service.dart';
import 'theme/app_theme.dart';
// import 'services/google_drive_media_service.dart';
import 'services/firebase_storage_media_service.dart';

// import 'screens/auth/login_screen.dart';
// import 'screens/auth/signup_screen.dart';
// import 'screens/book_clubs/book_club_detail_screen.dart';
// import 'screens/book_clubs/book_club_settings_screen.dart';
// import 'screens/book_clubs/create_book_club_screen.dart';
// import 'screens/book_clubs/discussion_feed_screen.dart';
// import 'screens/book_clubs/my_book_clubs_screen.dart';
// import 'screens/explore/book_club_preview_screen.dart';
// import 'screens/explore/book_detail_screen.dart';
// import 'screens/explore/explore_screen.dart';
// import 'screens/home/homepage_screen.dart';
// import 'screens/main_shell.dart';
// import 'screens/notifications/notifications_screen.dart';
// import 'screens/profile/account_screen.dart';
// import 'screens/read/my_serials_screen.dart';
// import 'screens/read/reading_mode_screen.dart';
// import 'screens/read/serial_detail_screen.dart';
// // import 'screens/tbr/tbr_list_detail_screen.dart';
// import 'screens/tbr/tbr_lists_screen.dart';
// import 'widgets/discussion_post_card.dart';
// import 'widgets/monthly_issues_chart.dart';

Future<int> migrateGutenbergBookCoversToFirebaseStorage({
  required FirebaseFirestore firestore,
  required FirebaseStorageMediaService mediaService,
}) async {
  final booksSnap = await firestore.collection('books').get();
  int updatedCount = 0;

  for (final doc in booksSnap.docs) {
    final data = doc.data();
    final currentCover = (data['coverUrl'] as String?)?.trim() ?? '';
    if (currentCover.isEmpty || !currentCover.contains('gutenberg.org')) {
      continue;
    }

    final storageUrl = await mediaService.mirrorBookCoverFromUrl(
      bookId: doc.id,
      sourceUrl: currentCover,
    );

    if (storageUrl != null && storageUrl.isNotEmpty) {
      await doc.reference.update({'coverUrl': storageUrl});
      updatedCount++;
    }
  }

  return updatedCount;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // Enable offline persistence & unlimited cache for social/metadata reads
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    // cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    cacheSizeBytes: 40 * 1024 * 1024, //max caching of 40MB
  );

  await Hive.initFlutter();
  await Hive.openBox('settingsBox');
  await Hive.openBox('serialIssuesCacheBox');

  final authService = AuthFirestoreService();
  final serialService = SerialImporterAndDeliveryService();
  final pushService = PushNotificationService();
  final mediaService = FirebaseStorageMediaService();

  await pushService.initialize();

  // bool coverMigrationStarted = false;

  // Future<void> runCoverMigrationIfNeeded(User? user) async {
  //   if (user == null || coverMigrationStarted) return;
  //   coverMigrationStarted = true;
  //   try {
  //     final count = await migrateGutenbergBookCoversToFirebaseStorage(
  //       firestore: FirebaseFirestore.instance,
  //       mediaService: mediaService,
  //     );
  //     debugPrint(
  //       '[Main] Mirrored $count Gutenberg book covers to Firebase Storage.',
  //     );
  //   } catch (e) {
  //     coverMigrationStarted = false;
  //     debugPrint('[Main] Book cover migration skipped/failed: $e');
  //   }
  // }

  String? lastSyncedUid;
  Future<void> syncUserSession(User? user) async {
    if (user == null) {
      if (lastSyncedUid != null) {
        // await pushService.removeCurrentDeviceRegistration(lastSyncedUid!);
        lastSyncedUid = null;
      }
      return;
    }

    lastSyncedUid = user.uid;
    try {
      final profileSnap = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final pushEnabled =
          (profileSnap.data()?['pushNotificationsEnabled'] as bool?) ?? true;
      await pushService.syncUserRegistration(
        uid: user.uid,
        pushEnabled: pushEnabled,
      );
    } catch (e) {
      debugPrint('[Main] Push registration sync skipped: $e');
    }
  }

  final currentUser = FirebaseAuth.instance.currentUser;
  if (currentUser != null) {
    try {
      await serialService.syncScheduledDeliveries(currentUser.uid);
    } catch (e) {
      debugPrint('[Main] Initial serial delivery sync skipped: $e');
    }
    serialService.startForegroundDeliveryScheduler(currentUser.uid);
    await syncUserSession(currentUser);
    // unawaited(runCoverMigrationIfNeeded(currentUser));
  }

  // Keep FCM Installation ID synced whenever the user signs in or signs out
  FirebaseAuth.instance.authStateChanges().listen((user) {
    unawaited(syncUserSession(user));
  });

  // try {
  //   // await serialService.importCatalogFromGutendex(maxBooksToImport: 5, context.read<FirebaseStorageMediaService>());
  //   // Fire-and-forget after services are created so UI renders immediately
  //   serialService.importCatalogFromGutendex(maxBooksToImport: 10, context.read<FirebaseStorageMediaService>());
  // } catch (e) {
  //   debugPrint('[Main] Gutendex initial import skipped due to error: $e');
  // }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        Provider<AuthFirestoreService>.value(value: authService),
        Provider<SerialImporterAndDeliveryService>.value(value: serialService),
        Provider<PushNotificationService>.value(value: pushService),
        Provider<SerialCacheService>(create: (_) => SerialCacheService()),
        Provider<SpoilerDetectionService>(
          create: (_) => SpoilerDetectionService()..initialize(),
          dispose: (_, service) => service.dispose(),
        ),
        // Provider<GoogleDriveMediaService>(
        //   create: (_) => GoogleDriveMediaService(),
        // ),
        Provider<FirebaseStorageMediaService>.value(value: mediaService),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  // final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  // bool _hideSpoilersByDefault = true;

  late final AppRouter _appRouter;

  @override
  void initState() {
    super.initState();
    final authService = context.read<AuthFirestoreService>();
    final serialService = context.read<SerialImporterAndDeliveryService>();
    final cacheService = context.read<SerialCacheService>();
    final pushService = context.read<PushNotificationService>();

    _appRouter = AppRouter(
      authService: authService,
      serialService: serialService,
      cacheService: cacheService,
      pushService: pushService,
    );

    final uid = authService.currentFirebaseUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      unawaited(serialService.syncScheduledDeliveries(uid).catchError((_) {}));
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      pushService.setNavigationHandler((route) {
        if (route.isNotEmpty) {
          _appRouter.router.push(route);
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();

    return MaterialApp.router(
      title: 'Biblio',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeProvider.themeMode,
      routerConfig: _appRouter.router,
      debugShowCheckedModeBanner: false,
    );
  }
}

// void _push(Widget screen) {
//   _navKey.currentState?.push(
//     MaterialPageRoute(builder: (_) => screen),
//   );
// }

// void _openAuthFlow() {
//   _push(
//     LoginScreen(
//       onNavigateToSignUp: () {
//         _navKey.currentState?.pushReplacement(
//           MaterialPageRoute(
//             builder: (_) => SignUpScreen(
//               onNavigateToLogin: () => _openAuthFlow(),
//             ),
//           ),
//         );
//       },
//     ),
//   );
// }

// void _openReader({
//   required String bookTitle,
//   int issueNumber = 1,
//   int totalIssues = 24,
// }) {
//   _push(
//     ReadingModeScreen(
//       bookTitle: bookTitle,
//       currentIssue: issueNumber,
//       totalIssues: totalIssues,
//       hasNextIssueAvailable: issueNumber < totalIssues,
//       isPremiumUser: true,
//       issueContent:
//           'Sample issue text for "$bookTitle" (Issue $issueNumber of $totalIssues).\n\n'
//           'Scroll through this issue to watch the bottom reading progress bar fill up. '
//           'Tap the gear icon in the top-right bar to customize reader theme, font family, '
//           'font size, line height, and margin width.',
//       onNavigateToIssue: (targetIssue) {
//         _navKey.currentState?.pop();
//         _openReader(
//           bookTitle: bookTitle,
//           issueNumber: targetIssue,
//           totalIssues: totalIssues,
//         );
//       },
//     ),
//   );
// }

// void _openSerialDetail(SerialLibraryEntry entry) {
//   _push(
//     SerialDetailScreen(
//       bookId: entry.bookId,
//       title: entry.title,
//       author: entry.author,
//       releaseYear: 1813,
//       overallProgress: entry.progress,
//       isPremiumUser: true,
//       issues: const [
//         SerialIssueItem(
//           issueNumber: 1,
//           title: 'Opening Dispatch',
//           progress: 1.0,
//           isCompleted: true,
//         ),
//         SerialIssueItem(
//           issueNumber: 2,
//           title: 'Evening Arrival',
//           progress: 0.56,
//           isCompleted: false,
//         ),
//         SerialIssueItem(
//           issueNumber: 3,
//           title: 'Letters & Plans',
//           progress: 0.0,
//           isCompleted: false,
//           isAvailable: false,
//         ),
//       ],
//       onOpenIssue: (issueNum) => _openReader(
//         bookTitle: entry.title,
//         issueNumber: issueNum,
//       ),
//       onDeleteSerial: () => _navKey.currentState?.pop(),
//     ),
//   );
// }

// DiscussionPostCard _samplePost({
//   required String postId,
//   required String authorName,
//   required String bodyText,
//   bool containsSpoiler = false,
// }) {
//   final postReactions = <String, int>{'like': 4, 'heart': 2, 'wow': 1, 'smile': 0};
//   final commentReactions = <String, int>{'like': 1, 'heart': 1, 'wow': 0, 'smile': 0};

//   return DiscussionPostCard(
//     postId: postId,
//     authorName: authorName,
//     formattedDate: '03/12/2026 17:00',
//     bodyText: bodyText,
//     containsSpoiler: containsSpoiler,
//     hideSpoilerByDefault: _hideSpoilersByDefault,
//     commentCount: 2,
//     postReactions: postReactions,
//     previewComments: [
//       DiscussionCommentItem(
//         id: 'c1',
//         authorName: 'Jordan',
//         formattedDate: '03/12/2026 17:12',
//         text: 'Great question — I loved how the pacing built up here.',
//         reactions: commentReactions,
//       ),
//     ],
//     onReactPost: (_) {},
//     onReactComment: (_, _) {},
//     onReply: (_) {},
//   );
// }

// void _openClubDetail(BookClubListItem club) {
//   final latestPost = _samplePost(
//     postId: 'p1',
//     authorName: 'Host',
//     bodyText:
//         'Hey guys, here’s your discussion question of the week:\n\n'
//         'What do you think the main character’s motivations were in this issue?',
//   );

//   _push(
//     BookClubDetailScreen(
//       clubId: club.clubId,
//       clubName: club.name,
//       bookId: 'b1',
//       bookTitle: club.bookTitle,
//       readingProgress: 0.42,
//       hideSpoilersByDefault: _hideSpoilersByDefault,
//       latestPost: latestPost,
//       onOpenReader: () => _openReader(bookTitle: club.bookTitle),
//       onStartReply: (_) {},
//       onSeeAllDiscussions: () => _push(
//         DiscussionFeedScreen(
//           clubId: club.clubId,
//           isHost: club.isHost,
//           posts: [
//             latestPost,
//             _samplePost(
//               postId: 'p2',
//               authorName: 'Host',
//               bodyText: 'Spoiler thoughts on the ending of Issue 12.',
//               containsSpoiler: true,
//             ),
//           ],
//         ),
//       ),
//       onOpenSettings: () => _push(
//         BookClubSettingsScreen(
//           clubId: club.clubId,
//           initialName: club.name,
//           initialIsPrivate: club.isPrivate,
//           inviteLink: 'https://biblio.app/join?clubId=${club.clubId}',
//           currentBookTitle: club.bookTitle,
//           memberNames: const ['Host', 'Jordan', 'Taylor', 'Sam'],
//           isHost: club.isHost,
//           onLeaveClub: () => _navKey.currentState?.pop(),
//         ),
//       ),
//     ),
//   );
// }

// @override
// Widget build(BuildContext context) {
//   final themeProvider = context.watch<ThemeProvider>();

//   final sampleSerials = const [
//     SerialLibraryEntry(
//       bookId: 's1',
//       title: 'Pride and Prejudice',
//       author: 'Jane Austen',
//       status: 'subscribed',
//       progress: 0.42,
//     ),
//     SerialLibraryEntry(
//       bookId: 's2',
//       title: 'Dracula',
//       author: 'Bram Stoker',
//       status: 'paused',
//       progress: 0.25,
//     ),
//     SerialLibraryEntry(
//       bookId: 's3',
//       title: 'The Great Gatsby',
//       author: 'F. Scott Fitzgerald',
//       status: 'completed',
//       progress: 1.0,
//     ),
//   ];

//   final participatingClubs = const [
//     BookClubListItem(
//       clubId: 'club_1',
//       name: 'Cool Book Club',
//       bookTitle: 'Pride and Prejudice',
//       rating: 4,
//       isHost: false,
//     ),
//   ];

//   final hostedClubs = const [
//     BookClubListItem(
//       clubId: 'club_2',
//       name: 'Evening Classics',
//       bookTitle: 'Dracula',
//       rating: 5,
//       isPrivate: true,
//       isHost: true,
//     ),
//   ];

//   final tabPages = <Widget>[
//     // 0: Home
//     HomePageScreen(
//       onOpenExplore: () {},
//       onOpenReader: (bookId) => _openReader(bookTitle: 'Pride and Prejudice'),
//       onOpenAllNotifications: () => _push(const NotificationsScreen()),
//       onOpenTbrLists: () => _push(
//         TbrListsScreen(
//           onSelectList: (listId, listName) => _push(
//             TbrListDetailScreen(
//               listId: listId,
//               listName: listName,
//               onSelectBook: (bId) => _openReader(bookTitle: 'Book $bId'),
//             ),
//           ),
//         ),
//       ),
//     ),
//     // 1: Explore
//     ExploreScreen(
//       isPremiumUser: true,
//       onOpenBook: (bookId) => _push(
//         BookDetailScreen(
//           bookId: bookId,
//           title: 'Pride and Prejudice',
//           author: 'Jane Austen',
//           releaseYear: 1813,
//           totalIssues: 30,
//           summary:
//               'A classic novel of manners, family, and romance delivered in bite-sized daily issues.',
//           hideSpoilersByDefault: _hideSpoilersByDefault,
//         ),
//       ),
//       onOpenClubPreview: (clubId) => _push(
//         BookClubPreviewScreen(
//           clubId: clubId,
//           clubName: 'Awesome Book Club',
//           memberCount: 28,
//           genre: 'Classics',
//           hostName: 'Alex',
//           description:
//               'Daily serialized reading with friendly weekly discussion prompts.',
//         ),
//       ),
//       onOpenCollection: (categoryTitle, isBookClub) {
//         ScaffoldMessenger.of(_navKey.currentContext!).showSnackBar(
//           SnackBar(content: Text('Opened: $categoryTitle')),
//         );
//       },
//     ),
//     // 2: Read (My Serials)
//     MySerialsScreen(
//       entries: sampleSerials,
//       onSelectSerial: _openSerialDetail,
//     ),
//     // 3: Book Clubs
//     MyBookClubsScreen(
//       participatingClubs: participatingClubs,
//       hostedClubs: hostedClubs,
//       onSelectClub: _openClubDetail,
//       onCreateClub: () => _push(
//         CreateBookClubScreen(
//           availableBooks: const [
//             {'id': 'b1', 'title': 'Pride and Prejudice'},
//             {'id': 'b2', 'title': 'Dracula'},
//           ],
//           onSubmit: (payload) {
//             _navKey.currentState?.pop();
//             ScaffoldMessenger.of(_navKey.currentContext!).showSnackBar(
//               SnackBar(content: Text('Created club "${payload.name}"')),
//             );
//           },
//         ),
//       ),
//       onSeeAll: (sectionTitle, clubs) {
//         ScaffoldMessenger.of(_navKey.currentContext!).showSnackBar(
//           SnackBar(content: Text('$sectionTitle (${clubs.length})')),
//         );
//       },
//     ),
//     // 4: Account & Settings
//     AccountScreen(
//       username: 'harryPotter',
//       fullName: 'Harry Potter',
//       email: 'hp@hogwarts.com',
//       joinedDate: '01/09/2025',
//       clubsJoinedCount: participatingClubs.length + hostedClubs.length,
//       badgeNames: const ['7-Day Streak', 'First Club', 'Night Owl'],
//       hideSpoilersByDefault: _hideSpoilersByDefault,
//       onHideSpoilersChanged: (val) =>
//           setState(() => _hideSpoilersByDefault = val),
//       monthlyStats: const [
//         MonthlyIssuePoint(label: 'Aug', issuesRead: 10),
//         MonthlyIssuePoint(label: 'Sep', issuesRead: 18),
//         MonthlyIssuePoint(label: 'Oct', issuesRead: 24),
//         MonthlyIssuePoint(label: 'Nov', issuesRead: 33),
//       ],
//       onLogout: _openAuthFlow,
//     ),
//   ];

//   return MaterialApp(
//     navigatorKey: _navKey,
//     title: 'Biblio',
//     theme: AppTheme.lightTheme,
//     darkTheme: AppTheme.darkTheme,
//     themeMode: themeProvider.themeMode,
//     home: MainShell(tabPages: tabPages),
//   );
// }
