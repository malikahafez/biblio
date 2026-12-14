import 'dart:async';
import 'dart:typed_data';

import 'package:biblio/services/firebase_storage_media_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:epubx/epubx.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
// import 'google_drive_media_service.dart';
import 'gutendex_service.dart';
import 'serial_cache_service.dart';
import 'serial_splitter_service.dart';

class CustomEpubImportResult {
  final String bookId;
  final String title;
  final String author;
  final int totalIssues;
  final String driveFileUrl;

  const CustomEpubImportResult({
    required this.bookId,
    required this.title,
    required this.author,
    required this.totalIssues,
    required this.driveFileUrl,
  });
}

class OfflineIssueUnavailableException implements Exception {
  final String message;
  const OfflineIssueUnavailableException(this.message);

  @override
  String toString() => message;
}

class EpubUploadCancelledException implements Exception {
  @override
  String toString() => 'EPUB import was cancelled.';
}

class EpubUploadCancellationToken {
  bool _isCancelled = false;
  bool get isCancelled => _isCancelled;

  void cancel() {
    _isCancelled = true;
  }

  void throwIfCancelled() {
    if (_isCancelled) {
      throw EpubUploadCancelledException();
    }
  }
}

class SerialImporterAndDeliveryService with WidgetsBindingObserver {
  SerialImporterAndDeliveryService({
    FirebaseFirestore? firestore,
    GutendexService? gutendexService,
    SerialSplitterService? splitterService,
    SerialCacheService? cacheService,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _gutendex = gutendexService ?? GutendexService(),
       _splitter = splitterService ?? const SerialSplitterService(),
       _cache = cacheService ?? SerialCacheService();

  final FirebaseFirestore _db;
  final GutendexService _gutendex;
  final SerialSplitterService _splitter;
  final SerialCacheService _cache;

  late final _booksCol = _db.collection('books');
  late final _usersCol = _db.collection('users');

  Timer? _schedulerTimer;
  String? _scheduledUid;
  bool _isSyncingDeliveries = false;
  bool _observerAttached = false;

  /// Starts an active foreground & app-resume scheduler so due serial issues
  /// download automatically on time and emit push notifications.
  void startForegroundDeliveryScheduler(String uid) {
    if (uid.isEmpty) return;
    _scheduledUid = uid;

    if (!_observerAttached) {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    }

    _schedulerTimer?.cancel();
    // Run an immediate check, then poll every 60 seconds while app is active
    unawaited(syncScheduledDeliveries(uid).catchError((_) {}));
    _schedulerTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final activeUid = _scheduledUid;
      if (activeUid != null && activeUid.isNotEmpty) {
        unawaited(syncScheduledDeliveries(activeUid).catchError((_) {}));
      }
    });
  }

  /// Stops the foreground scheduler (call on sign-out or service disposal).
  void stopForegroundDeliveryScheduler() {
    _schedulerTimer?.cancel();
    _schedulerTimer = null;
    _scheduledUid = null;
    if (_observerAttached) {
      WidgetsBinding.instance.removeObserver(this);
      _observerAttached = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final activeUid = _scheduledUid;
      if (activeUid != null && activeUid.isNotEmpty) {
        unawaited(syncScheduledDeliveries(activeUid).catchError((_) {}));
      }
    }
  }

  static const List _defaultStarterCatalog = [
    {
      'id': 1342,
      'title': 'Pride and Prejudice',
      'author': 'Jane Austen',
      'year': 1813,
      'genres': ['Classics', 'Romance', 'Fiction'],
      'summary': 'Elizabeth Bennet navigates pride, prejudice, and social expectations in Regency England.',
    },
    {
      'id': 84,
      'title': 'Frankenstein; Or, The Modern Prometheus',
      'author': 'Mary Shelley',
      'year': 1818,
      'genres': ['Classics', 'Gothic', 'Science Fiction'],
      'summary': 'Victor Frankenstein brings a creature to life with tragic consequences for creator and creation alike.',
    },
    {
      'id': 11,
      'title': "Alice's Adventures in Wonderland",
      'author': 'Lewis Carroll',
      'year': 1865,
      'genres': ['Fantasy', 'Classics', 'Adventure'],
      'summary': 'Alice tumbles down a rabbit hole into a whimsical world of riddles and eccentric characters.',
    },
    {
      'id': 1661,
      'title': 'The Adventures of Sherlock Holmes',
      'author': 'Arthur Conan Doyle',
      'year': 1892,
      'genres': ['Mystery', 'Detective', 'Classics'],
      'summary': 'Twelve classic mysteries solved by detective Sherlock Holmes and Dr. John Watson.',
    },
    {
      'id': 2701,
      'title': 'Moby-Dick; or, The Whale',
      'author': 'Herman Melville',
      'year': 1851,
      'genres': ['Adventure', 'Classics', 'Sea Stories'],
      'summary': 'Captain Ahab leads the crew of the Pequod on an obsessive voyage across the seas.',
    },
  ];

  /// 1. Populates Firestore `books` + `books/{bookId}/issues` from Gutendex API
  /// (with direct Project Gutenberg fallback if Gutendex times out) and mirrors
  /// book cover images into Firebase Storage.
  Future<int> importCatalogFromGutendex({
    String? searchQuery,
    String? topic,
    int page = 1,
    int maxBooksToImport = 5,
    FirebaseStorageMediaService? storageMediaService,
  }) async {
    final mediaService = storageMediaService ?? FirebaseStorageMediaService();

    debugPrint(
      '[GutendexImporter] Starting catalog import '
      '(searchQuery: $searchQuery, topic: $topic, page: $page, maxBooks: $maxBooksToImport)',
    );

    List dtos = [];
    final useStarterIds =
        (searchQuery == null || searchQuery.trim().isEmpty) &&
        (topic == null || topic.trim().isEmpty);

    try {
      final starterIds = _defaultStarterCatalog
          .take(maxBooksToImport)
          .map((item) => (item as Map)['id'])
          .toList();
      debugPrint(
        '[GutendexImporter] Requesting book list from Gutendex API...',
      );
      final fetched = await _gutendex.fetchBooks(
        searchQuery: searchQuery,
        topic: topic,
        bookIds: useStarterIds ? starterIds : null,
        page: page,
      );
      dtos = fetched as List;
      debugPrint(
        '[GutendexImporter] Fetched ${dtos.length} candidate books from Gutendex.',
      );
    } catch (e) {
      debugPrint(
        '[GutendexImporter] Gutendex metadata request timed out/failed: $e',
      );
      debugPrint(
        '[GutendexImporter] Switching to direct Project Gutenberg mirror fallback...',
      );
      dtos = _defaultStarterCatalog.take(maxBooksToImport).map((raw) {
        final item = raw as Map;
        final id = item['id'] as int;
        return GutendexBookDto(
          gutendexId: id,
          title: item['title'] as String,
          author: item['author'] as String,
          releaseYear: item['year'] as int,
          summary: item['summary'] as String,
          coverUrl:
              'https://www.gutenberg.org/cache/epub/$id/pg$id.cover.medium.jpg',
          plainTextUrl: 'https://www.gutenberg.org/cache/epub/$id/pg$id.txt',
          genres: item['genres'] as List,
        );
      }).toList();
    }

    int importedCount = 0;

    for (final rawDto in dtos.take(maxBooksToImport)) {
      final dto = rawDto as GutendexBookDto;
      final bookId = 'gutenberg_${dto.gutendexId}';
      debugPrint(
        '[GutendexImporter] Processing "$bookId" ("${dto.title}" by ${dto.author})...',
      );

      try {
        final existing = await _booksCol.doc(bookId).get();
        if (existing.exists) {
          debugPrint(
            '[GutendexImporter] Skipping "$bookId" — already exists in Firestore.',
          );
          continue;
        }

        final String rawText = await _gutendex.downloadPlainText(
          dto.plainTextUrl!,
        );
        debugPrint(
          '[GutendexImporter] Downloaded ${rawText.length} characters for "$bookId".',
        );

        final List splitIssues = _splitter.splitIntoIssues(
          bookId: bookId,
          rawText: rawText,
        );
        debugPrint(
          '[GutendexImporter] Split "$bookId" into ${splitIssues.length} issues.',
        );

        String resolvedCoverUrl = dto.coverUrl ?? '';
        if (resolvedCoverUrl.isNotEmpty) {
          try {
            final mirroredUrl = await mediaService.mirrorBookCoverFromUrl(
              bookId: bookId,
              sourceUrl: resolvedCoverUrl,
            );
            if (mirroredUrl != null && mirroredUrl.isNotEmpty) {
              resolvedCoverUrl = mirroredUrl;
              debugPrint(
                '[GutendexImporter] Mirrored cover for "$bookId" to Firebase Storage.',
              );
            }
          } catch (coverErr) {
            debugPrint(
              '[GutendexImporter] Cover mirror skipped for "$bookId", keeping source URL: $coverErr',
            );
          }
        }

        final book = BookModel(
          id: bookId,
          gutendexId: dto.gutendexId,
          title: dto.title,
          author: dto.author,
          releaseYear: dto.releaseYear,
          summary: dto.summary,
          coverUrl: resolvedCoverUrl,
          textDownloadUrl: dto.plainTextUrl,
          genres: List.from(dto.genres).cast(),
          totalIssues: splitIssues.length,
        );

        debugPrint(
          '[GutendexImporter] Saving book metadata to Firestore: books/$bookId',
        );
        await _booksCol.doc(bookId).set({
          ...book.toMap(),
          'isPrivate': false,
          'isCustomImport': false,
        }, SetOptions(merge: true));

        final batch = _db.batch();
        final issuesCol = _booksCol.doc(bookId).collection('issues');
        for (final item in splitIssues) {
          final issue = item as SerialIssueModel;
          batch.set(issuesCol.doc('issue_${issue.issueNumber}'), issue.toMap());
        }

        debugPrint(
          '[GutendexImporter] Committing ${splitIssues.length} issues for "$bookId"...',
        );
        await batch.commit();

        importedCount++;
        debugPrint(
          '[GutendexImporter] Successfully imported "$bookId" ($importedCount/$maxBooksToImport).',
        );
      } catch (e, stack) {
        debugPrint('[GutendexImporter] Failed to import "$bookId": $e');
        debugPrint('[GutendexImporter] Stack trace: $stack');
      }
    }

    debugPrint(
      '[GutendexImporter] Finished import. Total newly imported books: $importedCount',
    );
    return importedCount;
  }

  void _assertBookAccess(DocumentSnapshot bookDoc, String? requesterUid) {
    if (!bookDoc.exists || bookDoc.data() == null) {
      throw Exception('Book ${bookDoc.id} not found on server.');
    }
    final data = bookDoc.data() as Map<String, dynamic>;
    final isPrivate =
        (data['isPrivate'] as bool?) ??
        (data['isCustomImport'] as bool?) ??
        false;
    if (!isPrivate) return;

    final ownerUid = (data['importedByUid'] as String?) ?? '';
    final effectiveUid =
        requesterUid ?? FirebaseAuth.instance.currentUser?.uid ?? '';
    if (effectiveUid.isEmpty || ownerUid != effectiveUid) {
      throw StateError(
        'Access denied: this custom serialized book is private to its uploader.',
      );
    }
  }

  /// Writes an in-app + FCM-trigger notification when a new serial issue unlocks.
  Future<void> _createSerialUnlockNotification({
    required String uid,
    required String bookId,
    required String bookTitle,
    required int issueNumber,
    required String issueTitle,
  }) async {
    if (uid.isEmpty) return;

    final userDoc = await _usersCol.doc(uid).get();
    final userData = userDoc.data() ?? const <String, dynamic>{};
    final pushEnabled = (userData['pushNotificationsEnabled'] as bool?) ?? true;

    final displayIssue = issueTitle.trim().isNotEmpty
        ? issueTitle.trim()
        : 'Issue $issueNumber';

    await _usersCol.doc(uid).collection('notifications').add({
      'type': 'serial_unlock',
      'title': 'New Issue Unlocked',
      'body': '$displayIssue of $bookTitle is ready to read!',
      'route': '/reader/$bookId?issue=$issueNumber',
      'bookId': bookId,
      'issueNumber': issueNumber,
      'isRead': false,
      'deliverPush': pushEnabled,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Downloads a single issue from Firestore and saves it in local Hive cache.
  Future<SerialIssueModel> downloadIssueToCache({
    required String bookId,
    required int issueNumber,
    String? uid,
  }) async {
    final bookDoc = await _booksCol.doc(bookId).get();
    _assertBookAccess(bookDoc, uid);

    final cached = _cache.getCachedIssue(bookId, issueNumber);
    if (cached != null) return cached;

    final doc = await _booksCol
        .doc(bookId)
        .collection('issues')
        .doc('issue_$issueNumber')
        .get();
    if (!doc.exists || doc.data() == null) {
      throw Exception('Issue $issueNumber for $bookId not found on server.');
    }
    final issue = SerialIssueModel.fromSnapshot(doc);
    await _cache.cacheDownloadedIssue(issue);
    return issue;
  }

  Future<SerialSubscriptionSchedule> subscribeToSerial({
    required String uid,
    required String bookId,
    required bool isPremiumUser,
    int? customIntervalHours,
    int? customDeliveryHour,
  }) async {
    final bookDoc = await _booksCol.doc(bookId).get();
    _assertBookAccess(bookDoc, uid);
    final book = BookModel.fromSnapshot(bookDoc);

    if (!isPremiumUser) {
      final existingSnap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('serial_progress')
          .get();
      final activeCount = existingSnap.docs.where((d) {
        final status = (d.data()['status'] as String?) ?? 'subscribed';
        return d.id != bookId && status != 'completed';
      }).length;
      if (activeCount >= FreemiumLimits.maxFreeActiveSerials) {
        throw Exception(
          'Free accounts can subscribe to up to ${FreemiumLimits.maxFreeActiveSerials} active serials at once. Upgrade to Premium for unlimited serials.',
        );
      }
    }

    // Download Issue 1 immediately on subscribe
    await downloadIssueToCache(bookId: bookId, issueNumber: 1, uid: uid);

    final useCustom =
        isPremiumUser &&
        (customIntervalHours != null || customDeliveryHour != null);
    final intervalHours = useCustom ? (customIntervalHours ?? 24) : 24;
    final deliveryHour = useCustom ? (customDeliveryHour ?? 9) : 9;
    final now = DateTime.now();
    final nextDelivery = _computeNextDelivery(
      from: now,
      intervalHours: intervalHours,
      preferredHour: deliveryHour,
      useCustomHour: useCustom,
    );

    final schedule = SerialSubscriptionSchedule(
      bookId: bookId,
      userId: uid,
      status: 'subscribed',
      highestDownloadedIssue: 1,
      totalIssues: book.totalIssues,
      intervalHours: intervalHours,
      preferredDeliveryHour: deliveryHour,
      isCustomSchedule: useCustom,
      lastDownloadedAt: now,
      nextDeliveryAt: nextDelivery,
    );

    await _usersCol
        .doc(uid)
        .collection('serial_schedules')
        .doc(bookId)
        .set(schedule.toMap(), SetOptions(merge: true));

    final progress = SerialProgressModel(
      bookId: bookId,
      userId: uid,
      status: 'subscribed',
      currentIssue: 1,
      unlockedIssuesCount: 1,
      totalIssues: book.totalIssues,
      progress: 0.0,
      isPaused: false,
      intervalHours: intervalHours,
      preferredDeliveryHour: deliveryHour,
      updatedAt: now,
      completedIssues: const [],
      issueScrollOffsets: const {},
      lastScrollOffset: 0.0,
      lastReadIssue: 1,
    );

    await _usersCol.doc(uid).collection('serial_progress').doc(bookId).set({
      ...progress.toMap(),
      'lastDeliveredAt': Timestamp.fromDate(now),
      'nextDeliveryAt': Timestamp.fromDate(nextDelivery),
    }, SetOptions(merge: true));

    // Start foreground scheduler so subsequent issues unlock on schedule
    startForegroundDeliveryScheduler(uid);

    return schedule;
  }

  /// Allows premium users to update their delivery schedule (e.g., frequency & delivery hour).
  Future<void> updateCustomSchedule({
    required String uid,
    required String bookId,
    required bool isPremiumUser,
    required int intervalHours,
    required int preferredDeliveryHour,
  }) async {
    if (!isPremiumUser) {
      throw Exception(
        'Custom delivery schedules require a Premium subscription.',
      );
    }

    final now = DateTime.now();
    final nextDelivery = _computeNextDelivery(
      from: now,
      intervalHours: intervalHours,
      preferredHour: preferredDeliveryHour,
      useCustomHour: true,
    );

    await _usersCol.doc(uid).collection('serial_schedules').doc(bookId).set({
      'intervalHours': intervalHours,
      'preferredDeliveryHour': preferredDeliveryHour,
      'isCustomSchedule': true,
      'nextDeliveryAt': Timestamp.fromDate(nextDelivery),
      'updatedAt': Timestamp.fromDate(now),
    }, SetOptions(merge: true));

    await _usersCol.doc(uid).collection('serial_progress').doc(bookId).set({
      'intervalHours': intervalHours,
      'preferredDeliveryHour': preferredDeliveryHour,
      'nextDeliveryAt': Timestamp.fromDate(nextDelivery),
      'updatedAt': Timestamp.fromDate(now),
    }, SetOptions(merge: true));

    startForegroundDeliveryScheduler(uid);
  }

  /// 3. Checks active subscriptions, downloads due issues to Hive cache,
  /// updates `serial_progress`, and emits push notifications for newly unlocked issues.
  Future<void> syncScheduledDeliveries(String uid) async {
    if (uid.isEmpty || _isSyncingDeliveries) return;
    _isSyncingDeliveries = true;

    try {
      final snap = await _usersCol
          .doc(uid)
          .collection('serial_schedules')
          .where('status', isEqualTo: 'subscribed')
          .get();

      final now = DateTime.now();
      for (final doc in snap.docs) {
        try {
          final schedule = SerialSubscriptionSchedule.fromMap(
            doc.id,
            doc.data(),
          );
          if (schedule.highestDownloadedIssue >= schedule.totalIssues) continue;
          if (now.isBefore(schedule.nextDeliveryAt)) continue;

          final elapsedHours = now.difference(schedule.nextDeliveryAt).inHours;
          final safeInterval = schedule.intervalHours < 1
              ? 24
              : schedule.intervalHours;
          final dueCount = 1 + (elapsedHours ~/ safeInterval);
          final targetIssue = (schedule.highestDownloadedIssue + dueCount)
              .clamp(1, schedule.totalIssues);

          final bookDoc = await _booksCol.doc(schedule.bookId).get();
          _assertBookAccess(bookDoc, uid);
          final bookTitle =
              (bookDoc.data()?['title'] as String?) ?? 'Your Serial';

          int lastUnlockedIssue = schedule.highestDownloadedIssue;
          for (
            int issueNum = schedule.highestDownloadedIssue + 1;
            issueNum <= targetIssue;
            issueNum++
          ) {
            final downloadedIssue = await downloadIssueToCache(
              bookId: schedule.bookId,
              issueNumber: issueNum,
              uid: uid,
            );
            lastUnlockedIssue = issueNum;

            await _createSerialUnlockNotification(
              uid: uid,
              bookId: schedule.bookId,
              bookTitle: bookTitle,
              issueNumber: issueNum,
              issueTitle: downloadedIssue.title,
            );
          }

          final nextDelivery = _computeNextDelivery(
            from: now,
            intervalHours: safeInterval,
            preferredHour: schedule.preferredDeliveryHour,
            useCustomHour: schedule.isCustomSchedule,
          );

          await doc.reference.set({
            'highestDownloadedIssue': lastUnlockedIssue,
            'lastDownloadedAt': Timestamp.fromDate(now),
            'nextDeliveryAt': Timestamp.fromDate(nextDelivery),
            'updatedAt': Timestamp.fromDate(now),
          }, SetOptions(merge: true));

          await _usersCol
              .doc(uid)
              .collection('serial_progress')
              .doc(schedule.bookId)
              .set({
                'unlockedIssuesCount': lastUnlockedIssue,
                'lastDeliveredAt': Timestamp.fromDate(now),
                'nextDeliveryAt': Timestamp.fromDate(nextDelivery),
                'updatedAt': Timestamp.fromDate(now),
              }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('[SerialDelivery] Skipped schedule ${doc.id}: $e');
        }
      }
    } finally {
      _isSyncingDeliveries = false;
    }
  }

  /// 4. Offline-strict reader lookup:
  /// Only returns issue content if it was already downloaded into local cache.
  SerialIssueModel readIssueFromLocalCache({
    required String bookId,
    required int issueNumber,
  }) {
    final cached = _cache.getCachedIssue(bookId, issueNumber);
    if (cached == null) {
      throw OfflineIssueUnavailableException(
        'Issue $issueNumber has not been downloaded yet and is unavailable offline.',
      );
    }
    return cached;
  }

  /// 5. Deletes a serial from the user's library and clears all its cached issues.
  Future<void> deleteSerial({
    required String uid,
    required String bookId,
  }) async {
    await _usersCol.doc(uid).collection('serial_progress').doc(bookId).delete();
    await _usersCol
        .doc(uid)
        .collection('serial_schedules')
        .doc(bookId)
        .delete();
    await _cache.removeSerialFromCache(bookId);
  }

  DateTime _computeNextDelivery({
    required DateTime from,
    required int intervalHours,
    required int preferredHour,
    required bool useCustomHour,
  }) {
    final baseNext = from.add(Duration(hours: intervalHours));
    if (!useCustomHour) return baseNext;
    final candidate = DateTime(
      baseNext.year,
      baseNext.month,
      baseNext.day,
      preferredHour.clamp(0, 23),
    );
    // Ensure custom preferredHour never schedules in the past
    if (!candidate.isAfter(from)) {
      return candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  Stream<SerialSubscriptionSchedule?> streamSchedule(
    String uid,
    String bookId,
  ) {
    return _usersCol
        .doc(uid)
        .collection('serial_schedules')
        .doc(bookId)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return null;
          return SerialSubscriptionSchedule.fromMap(doc.id, doc.data()!);
        });
  }

  Future<void> setSerialPaused({
    required String uid,
    required String bookId,
    required bool isPaused,
  }) async {
    final newStatus = isPaused ? 'paused' : 'subscribed';
    final now = Timestamp.fromDate(DateTime.now());
    await _usersCol.doc(uid).collection('serial_schedules').doc(bookId).set({
      'status': newStatus,
      'updatedAt': now,
    }, SetOptions(merge: true));
    await _usersCol.doc(uid).collection('serial_progress').doc(bookId).set({
      'status': newStatus,
      'isPaused': isPaused,
      'updatedAt': now,
    }, SetOptions(merge: true));

    if (!isPaused) {
      startForegroundDeliveryScheduler(uid);
    }
  }

  Future<CustomEpubImportResult?> pickAndSerializeCustomEpub({
    required String uid,
    required bool isPremiumUser,
    // required GoogleDriveMediaService driveService,
    required FirebaseStorageMediaService mediaService,
    String? customTitle,
    String? customAuthor,
    int chaptersPerIssue = 1,
  }) async {
    // 1. Strict client + Firestore Premium gate
    if (!isPremiumUser) {
      throw StateError(
        'Custom EPUB serialization is a Biblio Premium feature.',
      );
    }
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final status = userDoc.data()?['subscriptionStatus'] as String? ?? 'free';
    if (status != 'premium') {
      throw StateError(
        'Upgrade to Biblio Premium to import and serialize custom EPUB files.',
      );
    }

    // 2. Pick .epub file and read bytes via PlatformFile.readAsBytes()
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['epub'],
    );
    if (files.isEmpty) return null;

    final pickedFile = files.single;
    final Uint8List bytes = await pickedFile.readAsBytes();
    if (bytes.isEmpty) {
      throw Exception('Could not read bytes from the selected EPUB file.');
    }

    // 3. Parse EPUB metadata & split chapters into serialized issues
    final epubBook = await EpubReader.readBook(bytes);
    final fallbackTitle = pickedFile.name.replaceAll(
      RegExp(r'\.epub$', caseSensitive: false),
      '',
    );
    final resolvedTitle = (customTitle?.trim().isNotEmpty ?? false)
        ? customTitle!.trim()
        : ((epubBook.Title?.trim().isNotEmpty ?? false)
              ? epubBook.Title!.trim()
              : fallbackTitle);
    final resolvedAuthor = (customAuthor?.trim().isNotEmpty ?? false)
        ? customAuthor!.trim()
        : ((epubBook.Author?.trim().isNotEmpty ?? false)
              ? epubBook.Author!.trim()
              : 'Custom Import');

    final rawChapters = epubBook.Chapters ?? const <EpubChapter>[];
    final List serializedIssues = [];

    if (rawChapters.isEmpty) {
      final htmlEntries = epubBook.Content?.Html?.entries.toList() ?? const [];
      for (int i = 0; i < htmlEntries.length; i++) {
        final plainText = _stripHtmlTags(htmlEntries[i].value.Content ?? '');
        if (plainText.trim().isEmpty) continue;
        serializedIssues.add({
          'issueNumber': serializedIssues.length + 1,
          'title': 'Issue ${serializedIssues.length + 1}',
          'content': plainText.trim(),
        });
      }
    } else {
      final step = chaptersPerIssue < 1 ? 1 : chaptersPerIssue;
      for (int i = 0; i < rawChapters.length; i += step) {
        final chunk = rawChapters.sublist(
          i,
          (i + step) > rawChapters.length ? rawChapters.length : (i + step),
        );
        final issueNum = serializedIssues.length + 1;
        final issueTitle = chunk.first.Title?.trim().isNotEmpty == true
            ? chunk.first.Title!.trim()
            : 'Issue $issueNum';
        final combinedText = chunk
            .map((ch) => _stripHtmlTags(ch.HtmlContent ?? ''))
            .where((t) => t.trim().isNotEmpty)
            .join('\n\n---\n\n');

        serializedIssues.add({
          'issueNumber': issueNum,
          'title': issueTitle,
          'content': combinedText.isEmpty ? '(Empty chapter)' : combinedText,
        });
      }
    }

    if (serializedIssues.isEmpty) {
      throw Exception('No readable text chapters were found in this EPUB.');
    }

    // 4. Upload source .epub file to Google Drive
    final slug = resolvedTitle
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    // final driveUrl = await driveService.uploadCustomEpubFile(
    //   uid: uid,
    //   serialSlug: slug.isEmpty
    //       ? '${DateTime.now().millisecondsSinceEpoch}'
    //       : slug,
    //   epubBytes: bytes,
    // );
    final driveUrl = await mediaService.uploadCustomEpubFile(
      uid: uid,
      serialSlug: slug.isEmpty
          ? '${DateTime.now().millisecondsSinceEpoch}'
          : slug,
      epubBytes: bytes,
    );

    // 5. Persist BookModel + serialized issues subcollection in Firestore
    final firestore = FirebaseFirestore.instance;
    final bookRef = firestore.collection('books').doc();
    final now = DateTime.now();

    await bookRef.set({
      'title': resolvedTitle,
      'author': resolvedAuthor,
      'releaseYear': now.year,
      'totalIssues': serializedIssues.length,
      'summary': 'Private custom serialized EPUB.',
      'sourceEpubUrl': driveUrl,
      'importedByUid': uid,
      'isCustomImport': true,
      'isPrivate': true,
      'rating': 0.0,
      'ratingCount': 0,
      'createdAt': Timestamp.fromDate(now),
    });

    final batch = firestore.batch();
    for (final issue in serializedIssues) {
      final issueNum = issue['issueNumber'] as int;
      final content = issue['content'] as String;
      final wordCount = content
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .length;
      final issueRef = bookRef.collection('issues').doc('issue_$issueNum');
      batch.set(issueRef, {
        'bookId': bookRef.id,
        'issueNumber': issueNum,
        'title': issue['title'],
        'content': content,
        'wordCount': wordCount,
        'releaseDate': Timestamp.fromDate(now),
      });
    }
    await batch.commit();

    // 6. Auto-subscribe the Premium user so Issue 1 appears in their Library immediately
    await subscribeToSerial(uid: uid, bookId: bookRef.id, isPremiumUser: true);

    return CustomEpubImportResult(
      bookId: bookRef.id,
      title: resolvedTitle,
      author: resolvedAuthor,
      totalIssues: serializedIssues.length,
      driveFileUrl: driveUrl,
    );
  }

  Future<CustomEpubImportResult> serializeAndUploadPickedEpub({
    required String uid,
    required bool isPremiumUser,
    required PlatformFile pickedFile,
    // required GoogleDriveMediaService driveService,
    required FirebaseStorageMediaService mediaService,

    required EpubUploadCancellationToken cancelToken,
    required ValueChanged<String> onStageChanged,
    String? customTitle,
    String? customAuthor,
    int chaptersPerIssue = 1,
  }) async {
    cancelToken.throwIfCancelled();

    // 1. Strict client + Firestore Premium gate
    onStageChanged('Verifying Biblio Premium status...');
    if (!isPremiumUser) {
      throw StateError(
        'Custom EPUB serialization is a Biblio Premium feature.',
      );
    }
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    cancelToken.throwIfCancelled();

    final status = userDoc.data()?['subscriptionStatus'] as String? ?? 'free';
    if (status != 'premium') {
      throw StateError(
        'Upgrade to Biblio Premium to import and serialize custom EPUB files.',
      );
    }

    // 2. Read file bytes
    onStageChanged('Reading EPUB file...');
    final Uint8List bytes = await pickedFile.readAsBytes();
    cancelToken.throwIfCancelled();

    if (bytes.isEmpty) {
      throw Exception('Could not read bytes from the selected EPUB file.');
    }

    // 3. Parse EPUB & split chapters into issues
    onStageChanged('Parsing chapters into weekly issues...');
    final epubBook = await EpubReader.readBook(bytes);
    cancelToken.throwIfCancelled();

    final fallbackTitle = pickedFile.name.replaceAll(
      RegExp(r'\.epub$', caseSensitive: false),
      '',
    );
    final resolvedTitle = (customTitle?.trim().isNotEmpty ?? false)
        ? customTitle!.trim()
        : ((epubBook.Title?.trim().isNotEmpty ?? false)
              ? epubBook.Title!.trim()
              : fallbackTitle);
    final resolvedAuthor = (customAuthor?.trim().isNotEmpty ?? false)
        ? customAuthor!.trim()
        : ((epubBook.Author?.trim().isNotEmpty ?? false)
              ? epubBook.Author!.trim()
              : 'Custom Import');

    final rawChapters = epubBook.Chapters ?? const <EpubChapter>[];
    final List serializedIssues = [];

    if (rawChapters.isEmpty) {
      final htmlEntries = epubBook.Content?.Html?.entries.toList() ?? const [];
      for (int i = 0; i < htmlEntries.length; i++) {
        cancelToken.throwIfCancelled();
        final plainText = _stripHtmlTags(htmlEntries[i].value.Content ?? '');
        if (plainText.trim().isEmpty) continue;
        serializedIssues.add({
          'issueNumber': serializedIssues.length + 1,
          'title': 'Issue ${serializedIssues.length + 1}',
          'content': plainText.trim(),
        });
      }
    } else {
      final step = chaptersPerIssue < 1 ? 1 : chaptersPerIssue;
      for (int i = 0; i < rawChapters.length; i += step) {
        cancelToken.throwIfCancelled();
        final chunk = rawChapters.sublist(
          i,
          (i + step) > rawChapters.length ? rawChapters.length : (i + step),
        );
        final issueNum = serializedIssues.length + 1;
        final issueTitle = chunk.first.Title?.trim().isNotEmpty == true
            ? chunk.first.Title!.trim()
            : 'Issue $issueNum';
        final combinedText = chunk
            .map((ch) => _stripHtmlTags(ch.HtmlContent ?? ''))
            .where((t) => t.trim().isNotEmpty)
            .join('\n\n---\n\n');

        serializedIssues.add({
          'issueNumber': issueNum,
          'title': issueTitle,
          'content': combinedText.isEmpty ? '(Empty chapter)' : combinedText,
        });
      }
    }

    if (serializedIssues.isEmpty) {
      throw Exception('No readable text chapters were found in this EPUB.');
    }

    // 4. Upload source .epub file to Google Drive
    cancelToken.throwIfCancelled();
    onStageChanged('Uploading EPUB...');
    final slug = resolvedTitle
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    // final driveUrl = await driveService.uploadCustomEpubFile(
    //   uid: uid,
    //   serialSlug: slug.isEmpty
    //       ? '${DateTime.now().millisecondsSinceEpoch}'
    //       : slug,
    //   epubBytes: bytes,
    // );
    final driveUrl = await mediaService.uploadCustomEpubFile(
      uid: uid,
      serialSlug: slug.isEmpty
          ? '${DateTime.now().millisecondsSinceEpoch}'
          : slug,
      epubBytes: bytes,
    );
    cancelToken.throwIfCancelled();

    // 5. Persist BookModel + issues in Firestore (roll back if cancelled mid-write)
    onStageChanged('Saving ${serializedIssues.length} issues to Biblio...');
    final firestore = FirebaseFirestore.instance;
    final bookRef = firestore.collection('books').doc();
    final now = DateTime.now();

    try {
      await bookRef.set({
        'title': resolvedTitle,
        'author': resolvedAuthor,
        'releaseYear': now.year,
        'totalIssues': serializedIssues.length,
        'summary': 'Private custom serialized EPUB.',
        'sourceEpubUrl': driveUrl,
        'importedByUid': uid,
        'isCustomImport': true,
        'isPrivate': true,
        'rating': 0.0,
        'ratingCount': 0,
        'createdAt': Timestamp.fromDate(now),
      });
      cancelToken.throwIfCancelled();

      final batch = firestore.batch();
      for (final issue in serializedIssues) {
        final issueNum = issue['issueNumber'] as int;
        final content = issue['content'] as String;
        final wordCount = content
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .length;
        final issueRef = bookRef.collection('issues').doc('issue_$issueNum');
        batch.set(issueRef, {
          'bookId': bookRef.id,
          'issueNumber': issueNum,
          'title': issue['title'],
          'content': content,
          'wordCount': wordCount,
          'releaseDate': Timestamp.fromDate(now),
        });
      }
      await batch.commit();
      cancelToken.throwIfCancelled();

      // 6. Auto-subscribe user to Issue 1
      onStageChanged('Adding Issue 1 to your Library...');
      await subscribeToSerial(
        uid: uid,
        bookId: bookRef.id,
        isPremiumUser: true,
      );
    } on EpubUploadCancelledException {
      await bookRef.delete().catchError((_) {});
      rethrow;
    }

    return CustomEpubImportResult(
      bookId: bookRef.id,
      title: resolvedTitle,
      author: resolvedAuthor,
      totalIssues: serializedIssues.length,
      driveFileUrl: driveUrl,
    );
  }

  String _stripHtmlTags(String html) {
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .trim();
  }
}
