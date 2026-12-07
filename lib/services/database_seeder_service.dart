import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;

class DatabaseSeederService {
  final FirebaseFirestore _db;

  DatabaseSeederService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  static const String premiumEmail = 'premium@biblio.app';
  static const String premiumPassword = 'Biblio123!';

  static const String freeEmail = 'free@biblio.app';
  static const String freePassword = 'Biblio123!';

  Future<String> _ensureAuthUser({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final secondaryApp = await Firebase.initializeApp(
      name: 'BiblioSeederApp_${DateTime.now().millisecondsSinceEpoch}',
      options: Firebase.app().options,
    );

    try {
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      UserCredential cred;
      try {
        cred = await secondaryAuth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          cred = await secondaryAuth.signInWithEmailAndPassword(
            email: email,
            password: password,
          );
        } else {
          rethrow;
        }
      }

      final user = cred.user!;
      await user.updateDisplayName(displayName);
      await secondaryAuth.signOut();
      return user.uid;
    } finally {
      await secondaryApp.delete();
    }
  }

  /// Strips standard Project Gutenberg license header and footer markers.
  String _stripGutenbergBoilerplate(String rawText) {
    String cleaned = rawText.replaceAll('\r\n', '\n');

    final startMatch = RegExp(
      r'\*\*\*\s*START OF (?:THE|THIS) PROJECT GUTENBERG EBOOK[^\n]*\*\*\*',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (startMatch != null) {
      cleaned = cleaned.substring(startMatch.end);
    }

    final endMatch = RegExp(
      r'\*\*\*\s*END OF (?:THE|THIS) PROJECT GUTENBERG EBOOK[^\n]*\*\*\*',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (endMatch != null) {
      cleaned = cleaned.substring(0, endMatch.start);
    }

    return cleaned.trim();
  }

  /// Splits real book text cleanly on paragraph boundaries into [issueCount] issues.
  List _splitIntoRealIssues(String cleanText, int issueCount) {
    if (cleanText.isEmpty) {
      return List.generate(
        issueCount,
        (i) => 'Issue ${i + 1} text could not be downloaded.',
      );
    }

    // Keep up to ~120,000 chars so Firestore issue docs stay well under 1 MB
    // while giving realistic multi-page chapters per issue.
    final cappedText =
        cleanText.length > 120000 ? cleanText.substring(0, 120000) : cleanText;

    final targetChunkSize = (cappedText.length / issueCount).ceil();
    final issues = [];
    int cursor = 0;

    for (int i = 0; i < issueCount; i++) {
      if (cursor >= cappedText.length) {
        issues.add('');
        continue;
      }

      if (i == issueCount - 1) {
        issues.add(cappedText.substring(cursor).trim());
        break;
      }

      int cutIndex = cursor + targetChunkSize;
      if (cutIndex >= cappedText.length) {
        issues.add(cappedText.substring(cursor).trim());
        cursor = cappedText.length;
        continue;
      }

      // Snap to nearest paragraph break (\n\n) so sentences are never cut mid-word
      final nextParagraph = cappedText.indexOf('\n\n', cutIndex);
      if (nextParagraph != -1 && nextParagraph - cutIndex < 2500) {
        cutIndex = nextParagraph;
      } else {
        final nextSpace = cappedText.indexOf(' ', cutIndex);
        if (nextSpace != -1) {
          cutIndex = nextSpace;
        }
      }

      issues.add(cappedText.substring(cursor, cutIndex).trim());
      cursor = cutIndex;
    }

    return issues;
  }

  /// Fetches real book metadata and full plain-text content from Gutendex API.
  Future _fetchRealGutendexBook({
    required int gutendexId,
    required String fallbackTitle,
    required String fallbackAuthor,
    required int fallbackYear,
    required String fallbackSummary,
    required List fallbackGenres,
    required int issueCount,
  }) async {
    String title = fallbackTitle;
    String author = fallbackAuthor;
    int releaseYear = fallbackYear;
    String summary = fallbackSummary;
    String? coverUrl;
    String? textDownloadUrl;
    List genres = fallbackGenres;
    String fullBookText = '';

    try {
      final metaRes = await http
          .get(Uri.parse('https://gutendex.com/books/$gutendexId'))
          .timeout(const Duration(seconds: 20));

      if (metaRes.statusCode == 200) {
        final jsonMap = jsonDecode(metaRes.body) as Map;
        title = (jsonMap['title'] as String?)?.trim() ?? fallbackTitle;

        final authorsList = (jsonMap['authors'] as List?) ?? const [];
        if (authorsList.isNotEmpty) {
          final firstAuthor = authorsList.first as Map;
          final rawName = (firstAuthor['name'] as String?) ?? fallbackAuthor;
          // Gutendex formats names as "Shelley, Mary Wollstonecraft" -> "Mary Wollstonecraft Shelley"
          if (rawName.contains(',')) {
            final parts = rawName.split(',');
            author = '${parts.sublist(1).join(' ').trim()} ${parts.first.trim()}'.trim();
          } else {
            author = rawName;
          }
        }

        final summariesList = (jsonMap['summaries'] as List?) ?? const [];
        if (summariesList.isNotEmpty) {
          summary = summariesList.first.toString().trim();
        }

        final subjects = (jsonMap['subjects'] as List?) ?? const [];
        if (subjects.isNotEmpty) {
          genres = subjects
              .take(3)
              .map((s) => s.toString().split('--').first.trim())
              .where((s) => s.isNotEmpty)
              .toList();
        }

        final formats = (jsonMap['formats'] as Map?) ?? const {};
        coverUrl = formats['image/jpeg'] as String?;

        // Prefer UTF-8 plain text URL from Gutendex formats
        for (final entry in formats.entries) {
          final mime = entry.key.toString();
          final url = entry.value.toString();
          if (mime.startsWith('text/plain') && !url.endsWith('.zip')) {
            textDownloadUrl = url;
            if (mime.contains('utf-8')) break;
          }
        }
      }
    } catch (_) {
      // Fall back to default metadata if Gutendex metadata request fails
    }

    // Download the actual book text from Gutenberg / Gutendex mirror
    textDownloadUrl ??=
        'https://www.gutenberg.org/cache/epub/$gutendexId/pg$gutendexId.txt';

    try {
      final textRes = await http
          .get(Uri.parse(textDownloadUrl))
          .timeout(const Duration(seconds: 30));

      if (textRes.statusCode == 200 && textRes.body.isNotEmpty) {
        fullBookText = _stripGutenbergBoilerplate(textRes.body);
      }
    } catch (_) {
      // Leave fullBookText empty so fallback is handled cleanly
    }

    final issueTexts = _splitIntoRealIssues(fullBookText, issueCount);

    return {
      'gutendexId': gutendexId,
      'title': title,
      'author': author,
      'releaseYear': releaseYear,
      'summary': summary,
      'coverUrl': coverUrl ??
          'https://www.gutenberg.org/cache/epub/$gutendexId/pg$gutendexId.cover.medium.jpg',
      'textDownloadUrl': textDownloadUrl,
      'genres': genres,
      'totalIssues': issueCount,
      'issueTexts': issueTexts,
    };
  }

  Future seedAllTestData() async {
    final now = DateTime.now();

    // 1. Create / resolve both test accounts in Firebase Auth
    final premiumUid = await _ensureAuthUser(
      email: premiumEmail,
      password: premiumPassword,
      displayName: 'Clara Oswald',
    );

    final freeUid = await _ensureAuthUser(
      email: freeEmail,
      password: freePassword,
      displayName: 'Arthur Dent',
    );

    // 2. Seed User Profiles in Firestore
    await _db.collection('users').doc(premiumUid).set({
      'uid': premiumUid,
      'email': premiumEmail,
      'username': 'clara_reads',
      'usernameLower': 'clara_reads',
      'fullName': 'Clara Oswald',
      'subscriptionStatus': 'premium',
      'profileImageUrl': '',
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 120))),
      'badgeNames': ['First Serial', 'Club Host', 'Night Owl', 'Bookworm'],
      'hideSpoilersByDefault': true,
      'pushNotificationsEnabled': true,
    }, SetOptions(merge: true));

    await _db.collection('users').doc(freeUid).set({
      'uid': freeUid,
      'email': freeEmail,
      'username': 'arthur_free',
      'usernameLower': 'arthur_free',
      'fullName': 'Arthur Dent',
      'subscriptionStatus': 'free',
      'profileImageUrl': '',
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 45))),
      'badgeNames': ['First Serial', 'Reviewer'],
      'hideSpoilersByDefault': true,
      'pushNotificationsEnabled': true,
    }, SetOptions(merge: true));

    // 3. Fetch real books & full plain-text content from Gutendex
    final targets = [
      {
        'docId': 'gutendex_84',
        'gutendexId': 84,
        'fallbackTitle': 'Frankenstein; Or, The Modern Prometheus',
        'fallbackAuthor': 'Mary Wollstonecraft Shelley',
        'fallbackYear': 1818,
        'fallbackSummary':
            'Victor Frankenstein assembles a sapient creature in an unorthodox scientific experiment.',
        'fallbackGenres': ['Gothic', 'Science Fiction', 'Classic'],
        'issueCount': 6,
        'rating': 4.8,
        'ratingCount': 2,
      },
      {
        'docId': 'gutendex_1342',
        'gutendexId': 1342,
        'fallbackTitle': 'Pride and Prejudice',
        'fallbackAuthor': 'Jane Austen',
        'fallbackYear': 1813,
        'fallbackSummary':
            'Elizabeth Bennet navigates manners, upbringing, morality, and marriage in Regency England.',
        'fallbackGenres': ['Romance', 'Classic'],
        'issueCount': 6,
        'rating': 4.9,
        'ratingCount': 1,
      },
      {
        'docId': 'gutendex_345',
        'gutendexId': 345,
        'fallbackTitle': 'Dracula',
        'fallbackAuthor': 'Bram Stoker',
        'fallbackYear': 1897,
        'fallbackSummary':
            'Count Dracula attempts to move from Transylvania to England to spread the undead curse.',
        'fallbackGenres': ['Horror', 'Gothic', 'Classic'],
        'issueCount': 6,
        'rating': 4.6,
        'ratingCount': 1,
      },
      {
        'docId': 'gutendex_1661',
        'gutendexId': 1661,
        'fallbackTitle': 'The Adventures of Sherlock Holmes',
        'fallbackAuthor': 'Arthur Conan Doyle',
        'fallbackYear': 1892,
        'fallbackSummary':
            'Twelve detective stories chronicling Sherlock Holmes and Dr. John Watson.',
        'fallbackGenres': ['Mystery', 'Detective', 'Classic'],
        'issueCount': 5,
        'rating': 4.7,
        'ratingCount': 1,
      },
      {
        'docId': 'gutendex_64317',
        'gutendexId': 64317,
        'fallbackTitle': 'The Great Gatsby',
        'fallbackAuthor': 'F. Scott Fitzgerald',
        'fallbackYear': 1925,
        'fallbackSummary':
            'Nick Carraway recounts the mysterious millionaire Jay Gatsby during the Jazz Age.',
        'fallbackGenres': ['Classic', 'Drama'],
        'issueCount': 5,
        'rating': 4.5,
        'ratingCount': 1,
      },
    ];

    final seededBookMeta = {};

    for (final spec in targets) {
      final docId = spec['docId'] as String;
      final gutendexId = spec['gutendexId'] as int;
      final issueCount = spec['issueCount'] as int;

      final fetched = await _fetchRealGutendexBook(
        gutendexId: gutendexId,
        fallbackTitle: spec['fallbackTitle'] as String,
        fallbackAuthor: spec['fallbackAuthor'] as String,
        fallbackYear: spec['fallbackYear'] as int,
        fallbackSummary: spec['fallbackSummary'] as String,
        fallbackGenres: spec['fallbackGenres'] as List,
        issueCount: issueCount,
      );

      seededBookMeta[docId] = fetched;

      await _db.collection('books').doc(docId).set({
        'gutendexId': fetched['gutendexId'],
        'title': fetched['title'],
        'author': fetched['author'],
        'releaseYear': fetched['releaseYear'],
        'summary': fetched['summary'],
        'coverUrl': fetched['coverUrl'],
        'textDownloadUrl': fetched['textDownloadUrl'],
        'genres': fetched['genres'],
        'totalIssues': issueCount,
        'rating': spec['rating'],
        'ratingCount': spec['ratingCount'],
      }, SetOptions(merge: true));

      final issueTexts = fetched['issueTexts'] as List;
      for (int i = 0; i < issueCount; i++) {
        final issueNum = i + 1;
        final content = issueTexts[i].toString();
        final wordCount = content
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .length;

        await _db
            .collection('books')
            .doc(docId)
            .collection('issues')
            .doc('issue_$issueNum')
            .set({
          'bookId': docId,
          'issueNumber': issueNum,
          'title': 'Issue $issueNum',
          'content': content,
          'wordCount': wordCount,
        }, SetOptions(merge: true));
      }
    }

    // 4. Seed Reviews on Frankenstein (1 clean, 1 spoiler)
    await _db
        .collection('books')
        .doc('gutendex_84')
        .collection('reviews')
        .doc('seed_rev_1')
        .set({
      'reviewerId': premiumUid,
      'reviewerName': 'clara_reads',
      'reviewText':
          'Incredible atmosphere and pacing in serial format—each installment ends on a chilling note.',
      'rating': 5,
      'containsSpoiler': false,
      'reactions': {'like': 4, 'heart': 2, 'wow': 1, 'smile': 0},
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 3))),
    }, SetOptions(merge: true));

    await _db
        .collection('books')
        .doc('gutendex_84')
        .collection('reviews')
        .doc('seed_rev_2')
        .set({
      'reviewerId': freeUid,
      'reviewerName': 'arthur_free',
      'reviewText':
          'SPOILER: In the final chapters the creature kills Elizabeth on her wedding night and Victor dies chasing him across the Arctic ice!',
      'rating': 5,
      'containsSpoiler': true,
      'reactions': {'like': 2, 'heart': 0, 'wow': 3, 'smile': 0},
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 1))),
    }, SetOptions(merge: true));

    // 5. Seed Serial Progress
    // Free user: 3 active serials (at the Free limit!) + 1 completed serial
    final freeProgress = [
      {
        'bookId': 'gutendex_84',
        'status': 'subscribed',
        'currentIssue': 2,
        'unlockedIssuesCount': 2,
        'totalIssues': 6,
        'progress': 2 / 6,
        'isPaused': false,
      },
      {
        'bookId': 'gutendex_1342',
        'status': 'subscribed',
        'currentIssue': 1,
        'unlockedIssuesCount': 1,
        'totalIssues': 6,
        'progress': 1 / 6,
        'isPaused': false,
      },
      {
        'bookId': 'gutendex_345',
        'status': 'paused',
        'currentIssue': 2,
        'unlockedIssuesCount': 2,
        'totalIssues': 6,
        'progress': 2 / 6,
        'isPaused': true,
      },
      {
        'bookId': 'gutendex_1661',
        'status': 'completed',
        'currentIssue': 5,
        'unlockedIssuesCount': 5,
        'totalIssues': 5,
        'progress': 1.0,
        'isPaused': false,
      },
    ];

    for (final entry in freeProgress) {
      final bId = entry['bookId'] as String;
      await _db
          .collection('users')
          .doc(freeUid)
          .collection('serial_progress')
          .doc(bId)
          .set({
        ...entry,
        'userId': freeUid,
        'intervalHours': 24,
        'preferredDeliveryHour': 9,
        'updatedAt': Timestamp.fromDate(now),
      }, SetOptions(merge: true));
    }

    // Premium user: 4 active serials (>3 limit) with all issues unlocked for read-ahead testing
    for (final spec in [
      {'bookId': 'gutendex_84', 'total': 6},
      {'bookId': 'gutendex_1342', 'total': 6},
      {'bookId': 'gutendex_345', 'total': 6},
      {'bookId': 'gutendex_64317', 'total': 5},
    ]) {
      final bId = spec['bookId'] as String;
      final total = spec['total'] as int;
      await _db
          .collection('users')
          .doc(premiumUid)
          .collection('serial_progress')
          .doc(bId)
          .set({
        'bookId': bId,
        'userId': premiumUid,
        'status': 'subscribed',
        'currentIssue': 2,
        'unlockedIssuesCount': total,
        'totalIssues': total,
        'progress': 2 / total,
        'isPaused': false,
        'intervalHours': 12,
        'preferredDeliveryHour': 20,
        'updatedAt': Timestamp.fromDate(now),
      }, SetOptions(merge: true));
    }

    // 6. Seed TBR Lists
    await _db
        .collection('users')
        .doc(freeUid)
        .collection('tbr_lists')
        .doc('seed_tbr_free')
        .set({
      'name': 'Weekend Classics',
      'bookIds': ['gutendex_64317', 'gutendex_1342'],
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 10))),
    }, SetOptions(merge: true));

    await _db
        .collection('users')
        .doc(premiumUid)
        .collection('tbr_lists')
        .doc('seed_tbr_premium')
        .set({
      'name': 'Gothic & Mystery Queue',
      'bookIds': ['gutendex_345', 'gutendex_1661'],
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 15))),
    }, SetOptions(merge: true));

    // 7. Seed Monthly Reading Statistics
    final months = [
      {'id': '2026_09', 'label': 'Sep', 'issuesRead': 6},
      {'id': '2026_10', 'label': 'Oct', 'issuesRead': 11},
      {'id': '2026_11', 'label': 'Nov', 'issuesRead': 15},
      {'id': '2026_12', 'label': 'Dec', 'issuesRead': 9},
    ];
    for (final uid in [premiumUid, freeUid]) {
      for (final m in months) {
        await _db
            .collection('users')
            .doc(uid)
            .collection('monthly_stats')
            .doc(m['id'] as String)
            .set({
          'label': m['label'],
          'issuesRead': m['issuesRead'],
        }, SetOptions(merge: true));
      }
    }

    // 8. Seed Book Clubs linked to the Gutendex books
    final frankensteinMeta = seededBookMeta['gutendex_84'] as Map;
    final prideMeta = seededBookMeta['gutendex_1342'] as Map;
    final sherlockMeta = seededBookMeta['gutendex_1661'] as Map;
    final gatsbyMeta = seededBookMeta['gutendex_64317'] as Map;

    await _db.collection('book_clubs').doc('seed_club_gothic').set({
      'name': 'Midnight Gothic Society',
      'hostId': premiumUid,
      'bookId': 'gutendex_84',
      'bookTitle': frankensteinMeta['title'],
      'coverUrl': frankensteinMeta['coverUrl'],
      'genre': 'Gothic',
      'maxParticipants': 25,
      'deadline': Timestamp.fromDate(now.add(const Duration(days: 21))),
      'isPrivate': false,
      'isEnded': false,
      'inviteCode': 'GOTHIC84',
      'memberIds': [premiumUid, freeUid],
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 7))),
    }, SetOptions(merge: true));

    await _db.collection('book_clubs').doc('seed_club_regency').set({
      'name': 'Regency Tea & Chapters',
      'hostId': freeUid,
      'bookId': 'gutendex_1342',
      'bookTitle': prideMeta['title'],
      'coverUrl': prideMeta['coverUrl'],
      'genre': 'Romance',
      'maxParticipants': 15,
      'deadline': Timestamp.fromDate(now.add(const Duration(days: 30))),
      'isPrivate': false,
      'isEnded': false,
      'inviteCode': 'AUSTEN13',
      'memberIds': [freeUid],
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 4))),
    }, SetOptions(merge: true));

    await _db.collection('book_clubs').doc('seed_club_private').set({
      'name': 'Baker Street Secret Circle',
      'hostId': premiumUid,
      'bookId': 'gutendex_1661',
      'bookTitle': sherlockMeta['title'],
      'coverUrl': sherlockMeta['coverUrl'],
      'genre': 'Mystery',
      'maxParticipants': 10,
      'deadline': Timestamp.fromDate(now.add(const Duration(days: 14))),
      'isPrivate': true,
      'isEnded': false,
      'inviteCode': 'BIBLIO2026',
      'memberIds': [premiumUid],
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 2))),
    }, SetOptions(merge: true));

    await _db.collection('book_clubs').doc('seed_club_ended').set({
      'name': 'Jazz Age Archive Club',
      'hostId': freeUid,
      'bookId': 'gutendex_64317',
      'bookTitle': gatsbyMeta['title'],
      'coverUrl': gatsbyMeta['coverUrl'],
      'genre': 'Classic',
      'maxParticipants': 20,
      'deadline': Timestamp.fromDate(now.subtract(const Duration(days: 2))),
      'isPrivate': false,
      'isEnded': true,
      'inviteCode': 'GATSBY25',
      'memberIds': [freeUid, premiumUid],
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 35))),
    }, SetOptions(merge: true));

    // 9. Seed Discussion Posts & Comments
    final gothicPostsRef = _db
        .collection('book_clubs')
        .doc('seed_club_gothic')
        .collection('posts');

    await gothicPostsRef.doc('seed_post_1').set({
      'clubId': 'seed_club_gothic',
      'authorId': premiumUid,
      'authorName': 'clara_reads',
      'authorAvatarUrl': null,
      'bodyText':
          'Welcome to Issue 2! Do you sympathize more with Victor or his creation so far?',
      'containsSpoiler': false,
      'reactions': {'like': 3, 'heart': 2, 'wow': 0, 'smile': 1},
      'commentCount': 2,
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(hours: 18))),
    }, SetOptions(merge: true));

    await gothicPostsRef
        .doc('seed_post_1')
        .collection('comments')
        .doc('seed_comment_1')
        .set({
      'authorId': freeUid,
      'authorName': 'arthur_free',
      'replyToAuthor': null,
      'bodyText':
          'Definitely the creation—he was abandoned the moment he opened his eyes.',
      'containsSpoiler': false,
      'reactions': {'like': 2, 'heart': 1, 'wow': 0, 'smile': 0},
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(hours: 14))),
    }, SetOptions(merge: true));

    await gothicPostsRef
        .doc('seed_post_1')
        .collection('comments')
        .doc('seed_comment_2')
        .set({
      'authorId': premiumUid,
      'authorName': 'clara_reads',
      'replyToAuthor': 'arthur_free',
      'bodyText':
          'SPOILER: Wait until he demands Victor build him a female companion and then murders Clerval!',
      'containsSpoiler': true,
      'reactions': {'like': 1, 'heart': 0, 'wow': 2, 'smile': 0},
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(hours: 10))),
    }, SetOptions(merge: true));

    await gothicPostsRef.doc('seed_post_2').set({
      'clubId': 'seed_club_gothic',
      'authorId': premiumUid,
      'authorName': 'clara_reads',
      'authorAvatarUrl': null,
      'bodyText':
          'SPOILER THREAD: Let us discuss the ending on Walton’s ship in the Arctic!',
      'containsSpoiler': true,
      'reactions': {'like': 1, 'heart': 0, 'wow': 4, 'smile': 0},
      'commentCount': 0,
      'createdAt': Timestamp.fromDate(now.subtract(const Duration(hours: 4))),
    }, SetOptions(merge: true));

    // 10. Seed Notifications for both accounts
    for (final uid in [premiumUid, freeUid]) {
      final notifCol =
          _db.collection('users').doc(uid).collection('notifications');
      await notifCol.doc('seed_notif_1').set({
        'title': 'New Discussion Post',
        'body': 'clara_reads posted a new topic in Midnight Gothic Society',
        'isRead': false,
        'createdAt': Timestamp.fromDate(now.subtract(const Duration(hours: 3))),
      }, SetOptions(merge: true));

      await notifCol.doc('seed_notif_2').set({
        'title': 'New Issue Delivered',
        'body': 'Issue 2 of Frankenstein is ready to read!',
        'isRead': true,
        'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 1))),
      }, SetOptions(merge: true));
    }
  }
}