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

  Future<String> _runAsTestUser({
    required String email,
    required String password,
    required String displayName,
    required Future Function(
      FirebaseFirestore userDb,
      String uid,
      bool profileAlreadyExists,
    ) writeAsUser,
  }) async {
    final secondaryApp = await Firebase.initializeApp(
      name: 'BiblioSeeder_${DateTime.now().microsecondsSinceEpoch}',
      options: Firebase.app().options,
    );

    try {
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final secondaryDb = FirebaseFirestore.instanceFor(app: secondaryApp);

      UserCredential cred;
      try {
        // Prefer signing in if the Auth account already exists
        cred = await secondaryAuth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' || e.code == 'invalid-credential') {
          // Double-check Firestore users collection before creating a new Auth user
          final existingUserQuery = await secondaryDb
              .collection('users')
              .where('email', isEqualTo: email)
              .limit(1)
              .get();
          if (existingUserQuery.docs.isNotEmpty) {
            throw StateError(
              'User record for $email already exists in Firestore; skipping duplicate creation.',
            );
          }

          try {
            cred = await secondaryAuth.createUserWithEmailAndPassword(
              email: email,
              password: password,
            );
          } on FirebaseAuthException catch (createErr) {
            if (createErr.code == 'email-already-in-use') {
              cred = await secondaryAuth.signInWithEmailAndPassword(
                email: email,
                password: password,
              );
            } else {
              rethrow;
            }
          }
        } else {
          rethrow;
        }
      }

      final user = cred.user!;
      if ((user.displayName == null || user.displayName!.isEmpty) &&
          displayName.isNotEmpty) {
        await user.updateDisplayName(displayName);
      }

      final existingProfileSnap =
          await secondaryDb.collection('users').doc(user.uid).get();
      final bool profileAlreadyExists =
          existingProfileSnap.exists && existingProfileSnap.data() != null;

      await writeAsUser(secondaryDb, user.uid, profileAlreadyExists);
      await secondaryAuth.signOut();
      return user.uid;
    } finally {
      await secondaryApp.delete();
    }
  }

  Future<String> _resolveAvailableUsername(
    FirebaseFirestore db,
    String desiredUsername,
    String uid,
  ) async {
    final existingSelf = await db.collection('users').doc(uid).get();
    final existingName = existingSelf.data()?['username'] as String?;
    if (existingName != null && existingName.trim().isNotEmpty) {
      return existingName;
    }

    final lower = desiredUsername.trim().toLowerCase();
    final existing = await db
        .collection('users')
        .where('usernameLower', isEqualTo: lower)
        .limit(1)
        .get();
    if (existing.docs.isEmpty || existing.docs.first.id == uid) {
      return desiredUsername;
    }
    return '${desiredUsername}_${uid.substring(0, 4)}';
  }

  /// Checks whether a seed book club already exists by doc ID or invite code.
  Future<bool> _bookClubExists(
    FirebaseFirestore db, {
    required String clubId,
    required String inviteCode,
  }) async {
    final byId = await db.collection('book_clubs').doc(clubId).get();
    if (byId.exists && byId.data() != null) {
      return true;
    }
    final byCode = await db
        .collection('book_clubs')
        .where('inviteCode', isEqualTo: inviteCode)
        .limit(1)
        .get();
    return byCode.docs.isNotEmpty;
  }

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

  List _splitIntoRealIssues(
    String cleanText,
    int issueCount,
    String fallbackTitle,
  ) {
    if (cleanText.trim().isEmpty) {
      return List.generate(
        issueCount,
        (i) => '$fallbackTitle — Issue ${i + 1}\n\n'
            'Chapter ${i + 1} installment for serial reading mode. '
            'You can test font selection, font size, line height, margins, theme switching, highlights, and notes here.',
      );
    }

    final cappedText =
        cleanText.length > 90000 ? cleanText.substring(0, 90000) : cleanText;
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

  /// Fetches all target books in ONE Gutendex batch request and downloads their
  /// plain-text files in parallel so seeding completes in a few seconds.
  Future _ensureAllGutendexBooks(FirebaseFirestore db, List specs) async {
    final resultsByGutendexId = {};
    final missingSpecs = [];

    // 1. Check which books + issues already exist in Firestore (no duplicates!)
    for (final spec in specs) {
      final gId = spec['gutendexId'] as int;
      final deterministicId = 'gutenberg_$gId';

      final existingByField = await db
          .collection('books')
          .where('gutendexId', isEqualTo: gId)
          .limit(1)
          .get();

      DocumentSnapshot? existingDoc;
      if (existingByField.docs.isNotEmpty) {
        existingDoc = existingByField.docs.first;
      } else {
        final byId = await db.collection('books').doc(deterministicId).get();
        if (byId.exists && byId.data() != null) {
          existingDoc = byId;
        }
      }

      if (existingDoc != null && existingDoc.data() != null) {
        final data = existingDoc.data() as Map;
        if (!data.containsKey('isPrivate')) {
          await existingDoc.reference.set(
            {'isPrivate': false, 'isCustomImport': false},
            SetOptions(merge: true),
          );
        }

        final issuesSnap = await existingDoc.reference
            .collection('issues')
            .limit(1)
            .get();
        if (issuesSnap.docs.isNotEmpty) {
          resultsByGutendexId[gId] = {
            'bookId': existingDoc.id,
            'title': (data['title'] as String?) ?? spec['fallbackTitle'],
            'author': (data['author'] as String?) ?? spec['fallbackAuthor'],
            'coverUrl': (data['coverUrl'] as String?) ?? '',
            'totalIssues':
                (data['totalIssues'] as num?)?.toInt() ?? spec['issues'],
          };
          continue;
        }
      }
      missingSpecs.add({...spec, 'existingDocRef': existingDoc?.reference});
    }

    if (missingSpecs.isEmpty) {
      return resultsByGutendexId;
    }

    // 2. Single batch call to Gutendex for all missing IDs
    final idsParam =
        missingSpecs.map((s) => s['gutendexId'].toString()).join(',');
    final gutendexResultsById = {};
    try {
      final batchUri = Uri.parse('https://gutendex.com/books?ids=$idsParam');
      final batchRes =
          await http.get(batchUri).timeout(const Duration(seconds: 12));
      if (batchRes.statusCode == 200) {
        final decoded = jsonDecode(batchRes.body) as Map;
        final list = (decoded['results'] as List?) ?? const [];
        for (final item in list) {
          final m = item as Map;
          final id = (m['id'] as num?)?.toInt();
          if (id != null) {
            gutendexResultsById[id] = m;
          }
        }
      }
    } catch (_) {
      // Proceed with fallback metadata + direct Gutenberg mirror URLs if Gutendex is slow
    }

    // 3. Download all plain-text files in parallel with graceful timeout fallback
    await Future.wait(
      missingSpecs.map((spec) async {
        final gId = spec['gutendexId'] as int;
        final issueCount = spec['issues'] as int;
        final fallbackTitle = spec['fallbackTitle'] as String;
        final fallbackAuthor = spec['fallbackAuthor'] as String;
        final fallbackYear = spec['year'] as int;
        final fallbackGenres = spec['genres'] as List;
        final existingRef = spec['existingDocRef'] as DocumentReference?;

        final jsonMap = gutendexResultsById[gId] as Map?;
        String title = fallbackTitle;
        String author = fallbackAuthor;
        String summary = spec['fallbackSummary'] as String;
        List genres = fallbackGenres;
        String coverUrl =
            'https://www.gutenberg.org/cache/epub/$gId/pg$gId.cover.medium.jpg';
        String textDownloadUrl =
            'https://www.gutenberg.org/cache/epub/$gId/pg$gId.txt';

        if (jsonMap != null) {
          title = (jsonMap['title'] as String?)?.trim() ?? fallbackTitle;

          final authorsList = (jsonMap['authors'] as List?) ?? const [];
          if (authorsList.isNotEmpty) {
            final firstAuthor = authorsList.first as Map;
            final rawName =
                (firstAuthor['name'] as String?) ?? fallbackAuthor;
            if (rawName.contains(',')) {
              final parts = rawName.split(',');
              author =
                  '${parts.sublist(1).join(' ').trim()} ${parts.first.trim()}'
                      .trim();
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
            final parsedGenres = subjects
                .take(3)
                .map((s) => s.toString().split('--').first.trim())
                .where((s) => s.isNotEmpty)
                .toList();
            if (parsedGenres.isNotEmpty) {
              genres = parsedGenres;
            }
          }

          final formats = (jsonMap['formats'] as Map?) ?? const {};
          final jpeg = formats['image/jpeg'] as String?;
          if (jpeg != null && jpeg.isNotEmpty) {
            coverUrl = jpeg;
          }

          for (final entry in formats.entries) {
            final mime = entry.key.toString();
            final url = entry.value.toString();
            if (mime.startsWith('text/plain') && !url.endsWith('.zip')) {
              textDownloadUrl = url;
              if (mime.contains('utf-8')) break;
            }
          }
        }

        String cleanText = '';
        try {
          final textRes = await http
              .get(Uri.parse(textDownloadUrl))
              .timeout(const Duration(seconds: 12));
          if (textRes.statusCode == 200 && textRes.body.trim().isNotEmpty) {
            cleanText = _stripGutenbergBoilerplate(textRes.body);
          }
        } catch (_) {
          // Graceful fallback if an individual Gutenberg text download times out
        }

        final issueTexts = _splitIntoRealIssues(cleanText, issueCount, title);
        final targetDocRef =
            existingRef ?? db.collection('books').doc('gutenberg_$gId');

        await targetDocRef.set({
          'gutendexId': gId,
          'title': title,
          'author': author,
          'releaseYear': fallbackYear,
          'summary': summary,
          'coverUrl': coverUrl,
          'textDownloadUrl': textDownloadUrl,
          'genres': genres,
          'totalIssues': issueCount,
          'rating': spec['rating'],
          'ratingCount': spec['ratingCount'],
          'isPrivate': false,
          'isCustomImport': false,
        }, SetOptions(merge: true));

        final issueBatch = db.batch();
        for (int i = 0; i < issueCount; i++) {
          final issueNum = i + 1;
          final content = issueTexts[i].toString();
          final wordCount = content
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .length;
          final issueRef =
              targetDocRef.collection('issues').doc('issue_$issueNum');
          issueBatch.set(issueRef, {
            'bookId': targetDocRef.id,
            'issueNumber': issueNum,
            'title': 'Issue $issueNum',
            'content': content,
            'wordCount': wordCount,
          }, SetOptions(merge: true));
        }
        await issueBatch.commit();

        resultsByGutendexId[gId] = {
          'bookId': targetDocRef.id,
          'title': title,
          'author': author,
          'coverUrl': coverUrl,
          'totalIssues': issueCount,
        };
      }),
    );

    return resultsByGutendexId;
  }

  /// Backfills `'isPrivate': false` on public catalog books missing the field
  /// without touching other users' private custom imports.
  Future<void> ensurePublicBooksTagged() async {
    try {
      // Only inspect seeded Gutendex catalog books (guaranteed public)
      final snap = await _db
          .collection('books')
          .where('gutendexId', isGreaterThan: 0)
          .get();
      final batch = _db.batch();
      bool hasUpdates = false;
      for (final doc in snap.docs) {
        final data = doc.data();
        if (!data.containsKey('isPrivate')) {
          batch.set(
            doc.reference,
            {'isPrivate': false, 'isCustomImport': false},
            SetOptions(merge: true),
          );
          hasUpdates = true;
        }
      }
      if (hasUpdates) {
        await batch.commit();
      }
    } catch (_) {
      // Safe no-op
    }
  }

  Future seedAllTestData() async {
    final now = DateTime.now();
    late String premiumUid;
    late String freeUid;
    late String premiumUsername;
    late String freeUsername;
    Map seededBooks = {};

    final gutendexSpecs = [
      {
        'gutendexId': 84,
        'fallbackTitle': 'Frankenstein; Or, The Modern Prometheus',
        'fallbackAuthor': 'Mary Wollstonecraft Shelley',
        'fallbackSummary':
            'Victor Frankenstein assembles a sapient creature in an unorthodox scientific experiment.',
        'genres': ['Gothic', 'Science Fiction', 'Classic'],
        'year': 1818,
        'issues': 6,
        'rating': 4.8,
        'ratingCount': 2,
      },
      {
        'gutendexId': 1342,
        'fallbackTitle': 'Pride and Prejudice',
        'fallbackAuthor': 'Jane Austen',
        'fallbackSummary':
            'Elizabeth Bennet navigates manners, upbringing, morality, and marriage in Regency England.',
        'genres': ['Romance', 'Classic'],
        'year': 1813,
        'issues': 6,
        'rating': 4.9,
        'ratingCount': 1,
      },
      {
        'gutendexId': 345,
        'fallbackTitle': 'Dracula',
        'fallbackAuthor': 'Bram Stoker',
        'fallbackSummary':
            'Count Dracula attempts to move from Transylvania to England to spread the undead curse.',
        'genres': ['Horror', 'Gothic', 'Classic'],
        'year': 1897,
        'issues': 6,
        'rating': 4.6,
        'ratingCount': 1,
      },
      {
        'gutendexId': 1661,
        'fallbackTitle': 'The Adventures of Sherlock Holmes',
        'fallbackAuthor': 'Arthur Conan Doyle',
        'fallbackSummary':
            'Twelve detective stories chronicling Sherlock Holmes and Dr. John Watson.',
        'genres': ['Mystery', 'Detective', 'Classic'],
        'year': 1892,
        'issues': 5,
        'rating': 4.7,
        'ratingCount': 1,
      },
      {
        'gutendexId': 64317,
        'fallbackTitle': 'The Great Gatsby',
        'fallbackAuthor': 'F. Scott Fitzgerald',
        'fallbackSummary':
            'Nick Carraway recounts the mysterious millionaire Jay Gatsby during the Jazz Age.',
        'genres': ['Classic', 'Drama'],
        'year': 1925,
        'issues': 5,
        'rating': 4.5,
        'ratingCount': 1,
      },
    ];

    // 1. Seed Books + Premium User Profile & Private Subcollections (if not already present)
    premiumUid = await _runAsTestUser(
      email: premiumEmail,
      password: premiumPassword,
      displayName: 'Clara Oswald',
      writeAsUser: (userDb, uid, profileAlreadyExists) async {
        seededBooks = await _ensureAllGutendexBooks(userDb, gutendexSpecs);

        premiumUsername = await _resolveAvailableUsername(
          userDb,
          'clara_reads',
          uid,
        );

        // Guard: do not overwrite an existing user profile or reset their progress
        if (profileAlreadyExists) {
          return;
        }

        await userDb.collection('users').doc(uid).set({
          'uid': uid,
          'email': premiumEmail,
          'username': premiumUsername,
          'usernameLower': premiumUsername.toLowerCase(),
          'fullName': 'Clara Oswald',
          'subscriptionStatus': 'premium',
          'profileImageUrl': '',
          'createdAt': Timestamp.fromDate(
            now.subtract(const Duration(days: 120)),
          ),
          'badgeNames': ['First Serial', 'Club Host', 'Night Owl', 'Bookworm'],
          'hideSpoilersByDefault': true,
          'pushNotificationsEnabled': true,
        });

        for (final gId in [84, 1342, 345, 64317]) {
          final meta = seededBooks[gId] as Map;
          final bookId = meta['bookId'] as String;
          final totalIssues = meta['totalIssues'] as int;
          await userDb
              .collection('users')
              .doc(uid)
              .collection('serial_progress')
              .doc(bookId)
              .set({
            'bookId': bookId,
            'userId': uid,
            'status': 'subscribed',
            'currentIssue': 2,
            'unlockedIssuesCount': totalIssues,
            'totalIssues': totalIssues,
            'progress': 2 / totalIssues,
            'isPaused': false,
            'intervalHours': 12,
            'preferredDeliveryHour': 20,
            'lastDeliveredAt': Timestamp.fromDate(
              now.subtract(const Duration(hours: 6)),
            ),
            'nextDeliveryAt': Timestamp.fromDate(
              now.add(const Duration(hours: 6)),
            ),
            'updatedAt': Timestamp.fromDate(now),
          });
        }

        final draculaId = (seededBooks[345] as Map)['bookId'] as String;
        final sherlockId = (seededBooks[1661] as Map)['bookId'] as String;
        await userDb
            .collection('users')
            .doc(uid)
            .collection('tbr_lists')
            .doc('seed_tbr_premium')
            .set({
          'name': 'Gothic & Mystery Queue',
          'bookIds': [draculaId, sherlockId],
          'createdAt': Timestamp.fromDate(
            now.subtract(const Duration(days: 15)),
          ),
        });

        for (final m in [
          {'id': '2026_09', 'label': 'Sep', 'issuesRead': 8},
          {'id': '2026_10', 'label': 'Oct', 'issuesRead': 14},
          {'id': '2026_11', 'label': 'Nov', 'issuesRead': 19},
          {'id': '2026_12', 'label': 'Dec', 'issuesRead': 12},
        ]) {
          await userDb
              .collection('users')
              .doc(uid)
              .collection('monthly_stats')
              .doc(m['id'] as String)
              .set({
            'label': m['label'],
            'issuesRead': m['issuesRead'],
          });
        }

        final notifCol =
            userDb.collection('users').doc(uid).collection('notifications');
        await notifCol.doc('seed_notif_1').set({
          'title': 'New Reply in Midnight Gothic Society',
          'body': 'arthur_free replied in your Frankenstein discussion.',
          'isRead': false,
          'createdAt': Timestamp.fromDate(
            now.subtract(const Duration(hours: 2)),
          ),
        });
      },
    );

    // 2. Seed Free User Profile, Serial Progress, Clubs & Review (guarded)
    freeUid = await _runAsTestUser(
      email: freeEmail,
      password: freePassword,
      displayName: 'Arthur Dent',
      writeAsUser: (userDb, uid, profileAlreadyExists) async {
        freeUsername = await _resolveAvailableUsername(
          userDb,
          'arthur_free',
          uid,
        );

        final frankMeta = seededBooks[84] as Map;
        final prideMeta = seededBooks[1342] as Map;
        final draculaMeta = seededBooks[345] as Map;
        final sherlockMeta = seededBooks[1661] as Map;
        final gatsbyMeta = seededBooks[64317] as Map;

        if (!profileAlreadyExists) {
          await userDb.collection('users').doc(uid).set({
            'uid': uid,
            'email': freeEmail,
            'username': freeUsername,
            'usernameLower': freeUsername.toLowerCase(),
            'fullName': 'Arthur Dent',
            'subscriptionStatus': 'free',
            'profileImageUrl': '',
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 45)),
            ),
            'badgeNames': ['First Serial', 'Reviewer'],
            'hideSpoilersByDefault': true,
            'pushNotificationsEnabled': true,
          });

          final freeSerialEntries = [
            {
              'bookId': frankMeta['bookId'] as String,
              'status': 'subscribed',
              'currentIssue': 2,
              'unlockedIssuesCount': 2,
              'totalIssues': frankMeta['totalIssues'] as int,
              'isPaused': false,
            },
            {
              'bookId': prideMeta['bookId'] as String,
              'status': 'subscribed',
              'currentIssue': 1,
              'unlockedIssuesCount': 1,
              'totalIssues': prideMeta['totalIssues'] as int,
              'isPaused': false,
            },
            {
              'bookId': draculaMeta['bookId'] as String,
              'status': 'paused',
              'currentIssue': 2,
              'unlockedIssuesCount': 2,
              'totalIssues': draculaMeta['totalIssues'] as int,
              'isPaused': true,
            },
            {
              'bookId': sherlockMeta['bookId'] as String,
              'status': 'completed',
              'currentIssue': sherlockMeta['totalIssues'] as int,
              'unlockedIssuesCount': sherlockMeta['totalIssues'] as int,
              'totalIssues': sherlockMeta['totalIssues'] as int,
              'isPaused': false,
            },
          ];

          for (final entry in freeSerialEntries) {
            final bId = entry['bookId'] as String;
            final cur = entry['currentIssue'] as int;
            final tot = entry['totalIssues'] as int;
            await userDb
                .collection('users')
                .doc(uid)
                .collection('serial_progress')
                .doc(bId)
                .set({
              'bookId': bId,
              'userId': uid,
              'status': entry['status'],
              'currentIssue': cur,
              'unlockedIssuesCount': entry['unlockedIssuesCount'],
              'totalIssues': tot,
              'progress': cur / tot,
              'isPaused': entry['isPaused'],
              'intervalHours': 24,
              'preferredDeliveryHour': 9,
              'lastDeliveredAt': Timestamp.fromDate(
                now.subtract(const Duration(hours: 12)),
              ),
              'nextDeliveryAt': Timestamp.fromDate(
                now.add(const Duration(hours: 12)),
              ),
              'updatedAt': Timestamp.fromDate(now),
            });
          }

          await userDb
              .collection('users')
              .doc(uid)
              .collection('tbr_lists')
              .doc('seed_tbr_free')
              .set({
            'name': 'Weekend Classics',
            'bookIds': [
              gatsbyMeta['bookId'] as String,
              prideMeta['bookId'] as String,
            ],
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 10)),
            ),
          });

          for (final m in [
            {'id': '2026_09', 'label': 'Sep', 'issuesRead': 4},
            {'id': '2026_10', 'label': 'Oct', 'issuesRead': 7},
            {'id': '2026_11', 'label': 'Nov', 'issuesRead': 9},
            {'id': '2026_12', 'label': 'Dec', 'issuesRead': 5},
          ]) {
            await userDb
                .collection('users')
                .doc(uid)
                .collection('monthly_stats')
                .doc(m['id'] as String)
                .set({
              'label': m['label'],
              'issuesRead': m['issuesRead'],
            });
          }

          final notifCol =
              userDb.collection('users').doc(uid).collection('notifications');
          await notifCol.doc('seed_notif_1').set({
            'title': 'New Discussion Post',
            'body':
                '$premiumUsername posted a new topic in Midnight Gothic Society',
            'isRead': false,
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(hours: 3)),
            ),
          });

          await notifCol.doc('seed_notif_2').set({
            'title': 'New Issue Delivered',
            'body': 'Issue 2 of ${frankMeta['title']} is ready to read!',
            'isRead': true,
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 1)),
            ),
          });
        }

        final frankId = frankMeta['bookId'] as String;
        final freeRevRef = userDb
            .collection('books')
            .doc(frankId)
            .collection('reviews')
            .doc('seed_rev_free');
        if (!(await freeRevRef.get()).exists) {
          await freeRevRef.set({
            'reviewerId': uid,
            'reviewerName': freeUsername,
            'reviewText':
                'SPOILER: In the final chapters the creature kills Elizabeth on her wedding night and Victor dies chasing him across the Arctic ice!',
            'rating': 5,
            'containsSpoiler': true,
            'reactions': {'like': 2, 'heart': 0, 'wow': 3, 'smile': 0},
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 1)),
            ),
          });
        }

        if (!(await _bookClubExists(
          userDb,
          clubId: 'seed_club_regency',
          inviteCode: 'AUSTEN13',
        ))) {
          await userDb.collection('book_clubs').doc('seed_club_regency').set({
            'name': 'Regency Tea & Chapters',
            'hostId': uid,
            'bookId': prideMeta['bookId'] as String,
            'bookTitle': prideMeta['title'] as String,
            'coverUrl': prideMeta['coverUrl'] as String,
            'genre': 'Romance',
            'maxParticipants': 15,
            'deadline': Timestamp.fromDate(now.add(const Duration(days: 30))),
            'isPrivate': false,
            'isEnded': false,
            'inviteCode': 'AUSTEN13',
            'memberIds': [uid],
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 4)),
            ),
          });
        }

        if (!(await _bookClubExists(
          userDb,
          clubId: 'seed_club_ended',
          inviteCode: 'GATSBY25',
        ))) {
          await userDb.collection('book_clubs').doc('seed_club_ended').set({
            'name': 'Jazz Age Archive Club',
            'hostId': uid,
            'bookId': gatsbyMeta['bookId'] as String,
            'bookTitle': gatsbyMeta['title'] as String,
            'coverUrl': gatsbyMeta['coverUrl'] as String,
            'genre': 'Classic',
            'maxParticipants': 20,
            'deadline':
                Timestamp.fromDate(now.subtract(const Duration(days: 2))),
            'isPrivate': false,
            'isEnded': true,
            'inviteCode': 'GATSBY25',
            'memberIds': [uid, premiumUid],
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 35)),
            ),
          });
        }

        final freeCommentRef = userDb
            .collection('book_clubs')
            .doc('seed_club_gothic')
            .collection('posts')
            .doc('seed_post_1')
            .collection('comments')
            .doc('seed_comment_1');
        if (!(await freeCommentRef.get()).exists) {
          await freeCommentRef.set({
            'authorId': uid,
            'authorName': freeUsername,
            'replyToAuthor': null,
            'bodyText':
                'Definitely the creation—he was abandoned the moment he opened his eyes.',
            'containsSpoiler': false,
            'reactions': {'like': 2, 'heart': 1, 'wow': 0, 'smile': 0},
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(hours: 14)),
            ),
          });
        }
      },
    );

    // 3. Complete Premium User's Clubs, Posts, Spoiler Reply & Review (guarded)
    await _runAsTestUser(
      email: premiumEmail,
      password: premiumPassword,
      displayName: 'Clara Oswald',
      writeAsUser: (userDb, uid, _) async {
        final frankMeta = seededBooks[84] as Map;
        final sherlockMeta = seededBooks[1661] as Map;
        final frankId = frankMeta['bookId'] as String;

        final premRevRef = userDb
            .collection('books')
            .doc(frankId)
            .collection('reviews')
            .doc('seed_rev_premium');
        if (!(await premRevRef.get()).exists) {
          await premRevRef.set({
            'reviewerId': uid,
            'reviewerName': premiumUsername,
            'reviewText':
                'Incredible atmosphere and pacing in serial format—each installment ends on a chilling note.',
            'rating': 5,
            'containsSpoiler': false,
            'reactions': {'like': 4, 'heart': 2, 'wow': 1, 'smile': 0},
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 3)),
            ),
          });
        }

        final gothicExists = await _bookClubExists(
          userDb,
          clubId: 'seed_club_gothic',
          inviteCode: 'GOTHIC84',
        );
        if (!gothicExists) {
          await userDb.collection('book_clubs').doc('seed_club_gothic').set({
            'name': 'Midnight Gothic Society',
            'hostId': uid,
            'bookId': frankId,
            'bookTitle': frankMeta['title'] as String,
            'coverUrl': frankMeta['coverUrl'] as String,
            'genre': 'Gothic',
            'maxParticipants': 25,
            'deadline': Timestamp.fromDate(now.add(const Duration(days: 21))),
            'isPrivate': false,
            'isEnded': false,
            'inviteCode': 'GOTHIC84',
            'memberIds': [uid, freeUid],
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 7)),
            ),
          });

          final gothicPostsRef = userDb
              .collection('book_clubs')
              .doc('seed_club_gothic')
              .collection('posts');

          await gothicPostsRef.doc('seed_post_1').set({
            'clubId': 'seed_club_gothic',
            'authorId': uid,
            'authorName': premiumUsername,
            'authorAvatarUrl': null,
            'bodyText':
                'Welcome to Issue 2! Do you sympathize more with Victor or his creation so far?',
            'containsSpoiler': false,
            'reactions': {'like': 3, 'heart': 2, 'wow': 0, 'smile': 1},
            'commentCount': 2,
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(hours: 18)),
            ),
          });

          await gothicPostsRef
              .doc('seed_post_1')
              .collection('comments')
              .doc('seed_comment_2')
              .set({
            'authorId': uid,
            'authorName': premiumUsername,
            'replyToAuthor': freeUsername,
            'bodyText':
                'SPOILER: Wait until he demands Victor build him a female companion and then murders Clerval!',
            'containsSpoiler': true,
            'reactions': {'like': 1, 'heart': 0, 'wow': 2, 'smile': 0},
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(hours: 10)),
            ),
          });

          await gothicPostsRef.doc('seed_post_2').set({
            'clubId': 'seed_club_gothic',
            'authorId': uid,
            'authorName': premiumUsername,
            'authorAvatarUrl': null,
            'bodyText':
                'SPOILER THREAD: Let us discuss the ending on Walton’s ship in the Arctic!',
            'containsSpoiler': true,
            'reactions': {'like': 1, 'heart': 0, 'wow': 4, 'smile': 0},
            'commentCount': 0,
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(hours: 4)),
            ),
          });
        }

        if (!(await _bookClubExists(
          userDb,
          clubId: 'seed_club_private',
          inviteCode: 'BIBLIO2026',
        ))) {
          await userDb.collection('book_clubs').doc('seed_club_private').set({
            'name': 'Baker Street Secret Circle',
            'hostId': uid,
            'bookId': sherlockMeta['bookId'] as String,
            'bookTitle': sherlockMeta['title'] as String,
            'coverUrl': sherlockMeta['coverUrl'] as String,
            'genre': 'Mystery',
            'maxParticipants': 10,
            'deadline': Timestamp.fromDate(now.add(const Duration(days: 14))),
            'isPrivate': true,
            'isEnded': false,
            'inviteCode': 'BIBLIO2026',
            'memberIds': [uid],
            'createdAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 2)),
            ),
          });
        }
      },
    );
  }
}