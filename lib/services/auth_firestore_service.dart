import 'package:biblio/services/push_notification_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_models.dart';

class AuthFirestoreService {
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  AuthFirestoreService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = firestore ?? FirebaseFirestore.instance;

  User? get currentFirebaseUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  late final _usersCol = _db.collection('users');
  late final _booksCol = _db.collection('books');
  late final _clubsCol = _db.collection('book_clubs');

  Future<bool> isUsernameAvailable(String username) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    final snap = await _usersCol
        .where('usernameLower', isEqualTo: normalized)
        .limit(1)
        .get();
    return snap.docs.isEmpty;
  }

  Future<UserCredential> signInWithIdentifier({
    required String identifier,
    required String password,
  }) async {
    final trimmed = identifier.trim();
    String? email;
    if (trimmed.contains('@')) {
      email = trimmed;
    } else {
      final query = await _usersCol
          .where('usernameLower', isEqualTo: trimmed.toLowerCase())
          .limit(1)
          .get();
      if (query.docs.isNotEmpty) {
        email = query.docs.first.data()['email'] as String?;
      }
    }

    if (email == null || email.isEmpty) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'Incorrect email/username or password.',
      );
    }

    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    required String username,
    required DateTime dob,
    String fullName = '',
  }) async {
    final cleanUsername = username.trim();
    final available = await isUsernameAvailable(cleanUsername);
    if (!available) {
      throw FirebaseAuthException(
        code: 'username-already-in-use',
        message: 'That username is already taken.',
      );
    }

    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final uid = cred.user!.uid;
    final profile = AppUser(
      uid: uid,
      email: email.trim(),
      username: cleanUsername,
      usernameLower: cleanUsername.toLowerCase(),
      fullName: fullName.trim(),
      dob: dob,
      subscriptionStatus: 'free',
      profileImageUrl: '',
      createdAt: DateTime.now(),
    );

    await _usersCol.doc(uid).set(profile.toMap());
    return profile;
  }

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut({PushNotificationService? pushService}) async {
    final currentUid = _auth.currentUser?.uid ?? '';
    if (currentUid.isNotEmpty && pushService != null) {
      try {
        await pushService
            .removeCurrentDeviceRegistration(currentUid)
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        // Proceed with sign-out even if network or unregister fails
      }
    }
    await _auth.signOut();
  }

  Stream<AppUser?> streamUserProfile(String uid) {
    if (uid.isEmpty) return Stream.value(null);
    return _usersCol
        .doc(uid)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return null;
          return AppUser.fromSnapshot(doc);
        })
        .handleError((_) => null);
  }

  Future deleteUserAccountData(String uid) async {
    if (uid.isEmpty) return;
    final userRef = _usersCol.doc(uid);

    final subcollections = [
      'serial_progress',
      'tbr_lists',
      'muted_clubs',
      'monthly_stats',
      'notifications',
      'preferences',
    ];

    for (final subName in subcollections) {
      final subRef = userRef.collection(subName);
      final snap = await subRef.get();
      if (snap.docs.isNotEmpty) {
        final batch = _db.batch();
        for (final doc in snap.docs) {
          // Also remove any nested 'notes' inside serial_progress docs
          if (subName == 'serial_progress') {
            final notesSnap = await doc.reference.collection('notes').get();
            for (final noteDoc in notesSnap.docs) {
              batch.delete(noteDoc.reference);
            }
          }
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }

    // Remove user from any book clubs they joined
    final clubsSnap = await _clubsCol
        .where('memberIds', arrayContains: uid)
        .get();
    if (clubsSnap.docs.isNotEmpty) {
      final membershipBatch = _db.batch();
      for (final clubDoc in clubsSnap.docs) {
        membershipBatch.set(clubDoc.reference, {
          'memberIds': FieldValue.arrayRemove([uid]),
        }, SetOptions(merge: true));
      }
      await membershipBatch.commit();
    }

    await userRef.delete();
  }

  Future<void> updateSpoilerPreference(String uid, bool hideSpoilers) {
    return _usersCol.doc(uid).set({
      'hideSpoilersByDefault': hideSpoilers,
    }, SetOptions(merge: true));
  }

  Stream<List> streamUserMonthlyStats(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    return _usersCol
        .doc(uid)
        .collection('monthly_stats')
        .orderBy('order')
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList())
        .handleError((_) => const []);
  }

  // --- Books (ready for Gutendex population) ---
  Stream<List<BookModel>> streamBooks({bool includePrivateOwned = true}) {
    final currentUid = currentFirebaseUser?.uid ?? '';

    final publicBooksStream = _booksCol
        .where('isPrivate', isEqualTo: false)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((doc) => BookModel.fromSnapshot(doc)).toList(),
        )
        .handleError((_) => <BookModel>[]);

    if (!includePrivateOwned || currentUid.isEmpty) {
      return publicBooksStream;
    }

    final ownedPrivateStream = _booksCol
        .where('importedByUid', isEqualTo: currentUid)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((doc) => BookModel.fromSnapshot(doc)).toList(),
        )
        .handleError((_) => <BookModel>[]);

    // Merge public catalog books and user's private custom EPUBs cleanly
    return Stream<List<BookModel>>.multi((controller) {
      List<BookModel> latestPublic = const [];
      List<BookModel> latestOwned = const [];

      void emitMerged() {
        final byId = <String, BookModel>{};
        for (final b in latestPublic) {
          byId[b.id] = b;
        }
        for (final b in latestOwned) {
          byId[b.id] = b;
        }
        if (!controller.isClosed) {
          controller.add(byId.values.toList());
        }
      }

      final sub1 = publicBooksStream.listen((list) {
        latestPublic = list;
        emitMerged();
      }, onError: (_) => emitMerged());

      final sub2 = ownedPrivateStream.listen((list) {
        latestOwned = list;
        emitMerged();
      }, onError: (_) => emitMerged());

      controller.onCancel = () async {
        await sub1.cancel();
        await sub2.cancel();
      };
    });
  }

  /// Safely fetches a single book once, returning `null` if missing or private to another user.
  Future<BookModel?> getBookById(String bookId) async {
    if (bookId.isEmpty) return null;
    try {
      final doc = await _booksCol.doc(bookId).get();
      if (!doc.exists || doc.data() == null) return null;
      return BookModel.fromSnapshot(doc);
    } catch (_) {
      return null;
    }
  }

  Future<void> upsertBook(BookModel book) {
    return _booksCol.doc(book.id).set(book.toMap(), SetOptions(merge: true));
  }

  Stream<List> streamBookIssues(String bookId) {
    if (bookId.isEmpty) return Stream.value(const []);
    return _booksCol
        .doc(bookId)
        .collection('issues')
        .orderBy('issueNumber')
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList())
        .handleError((_) => const []);
  }

  Stream streamUserSerialSchedule(String uid, String bookId) {
    if (uid.isEmpty || bookId.isEmpty) return Stream.value(null);
    return _usersCol
        .doc(uid)
        .collection('serial_schedules')
        .doc(bookId)
        .snapshots()
        .map((doc) => doc.data())
        .handleError((_) => null);
  }

  // --- Serial Reading Progress per User ---
  Stream<List<SerialProgressModel>> streamUserSerialProgress(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    return _usersCol
        .doc(uid)
        .collection('serial_progress')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => SerialProgressModel.fromMap(d.id, d.data()))
              .toList(),
        )
        .handleError((_) => <SerialProgressModel>[]);
  }

  Future<void> upsertSerialProgress(String uid, SerialProgressModel entry) {
    return _usersCol
        .doc(uid)
        .collection('serial_progress')
        .doc(entry.bookId)
        .set(entry.toMap(), SetOptions(merge: true));
  }

  // --- Book Clubs ---
  Stream<List<BookClubModel>> streamUserClubs(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    return _clubsCol
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .map((snap) => snap.docs.map(BookClubModel.fromSnapshot).toList())
        .handleError((_) => <BookClubModel>[]);
  }

  Future<String> createBookClub(BookClubModel club) async {
    final docRef = await _clubsCol.add(club.toMap());
    return docRef.id;
  }

  // explore book clubs
  Stream streamPublicClubs() {
    return _clubsCol
        .where('isPrivate', isEqualTo: false)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(BookClubModel.fromSnapshot)
              .where((club) => !club.isEnded)
              .toList(),
        )
        .handleError((_) => <BookClubModel>[]);
  }

  // notifications
  Stream streamUserNotifications(String uid, {int limit = 20}) {
    if (uid.isEmpty) return Stream.value(const []);
    return _usersCol
        .doc(uid)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList())
        .handleError((_) => const []);
  }

  Future setNotificationRead({
    required String uid,
    required String notificationId,
    required bool isRead,
  }) async {
    await _usersCol
        .doc(uid)
        .collection('notifications')
        .doc(notificationId)
        .set({'isRead': isRead}, SetOptions(merge: true));
  }

  Future deleteNotification({
    required String uid,
    required String notificationId,
  }) async {
    await _usersCol
        .doc(uid)
        .collection('notifications')
        .doc(notificationId)
        .delete();
  }

  // notifications settings:
  Stream streamPushNotificationsEnabled(String uid) {
    if (uid.isEmpty) return Stream.value(true);
    return _usersCol
        .doc(uid)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return true;
          final data = doc.data() as Map;
          return (data['pushNotificationsEnabled'] as bool?) ?? true;
        })
        .handleError((_) => true);
  }

  Future updatePushNotificationsEnabled(String uid, bool enabled) async {
    await _usersCol.doc(uid).set({
      'pushNotificationsEnabled': enabled,
    }, SetOptions(merge: true));
  }

  // tbr list stuff
  Stream streamUserTbrLists(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    return _usersCol
        .doc(uid)
        .collection('tbr_lists')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList())
        .handleError((_) => const []);
  }

  Stream streamUserTbrListDetail(String uid, String listId) {
    if (uid.isEmpty || listId.isEmpty) return Stream.value(null);
    return _usersCol
        .doc(uid)
        .collection('tbr_lists')
        .doc(listId)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return null;
          return {'id': doc.id, ...doc.data()!};
        })
        .handleError((_) => null);
  }

  Future createUserTbrList({required String uid, required String name}) async {
    await _usersCol.doc(uid).collection('tbr_lists').add({
      'name': name.trim(),
      'bookIds': const [],
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future addBookToTbrList({
    required String uid,
    required String listId,
    required String bookId,
  }) async {
    await _usersCol.doc(uid).collection('tbr_lists').doc(listId).set({
      'bookIds': FieldValue.arrayUnion([bookId]),
    }, SetOptions(merge: true));
  }

  Future removeBookFromTbrList({
    required String uid,
    required String listId,
    required String bookId,
  }) async {
    await _usersCol.doc(uid).collection('tbr_lists').doc(listId).set({
      'bookIds': FieldValue.arrayRemove([bookId]),
    }, SetOptions(merge: true));
  }

  // book details (safely returns null on permission-denied for another user's private EPUB)
  Stream<BookModel?> streamBookDetail(String bookId) {
    if (bookId.isEmpty) return Stream.value(null);
    return _booksCol
        .doc(bookId)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return null;
          return BookModel.fromSnapshot(doc);
        })
        .handleError((_) => null);
  }

  Stream streamBookReviews(String bookId) {
    if (bookId.isEmpty) return Stream.value(const []);
    return _booksCol
        .doc(bookId)
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList())
        .handleError((_) => const []);
  }

  Future<String> _resolveReactorDisplayName(String uid) async {
    if (uid.isEmpty) return 'Someone';
    try {
      final userSnap = await _usersCol.doc(uid).get();
      final data = userSnap.data() as Map<String, dynamic>? ?? const {};
      final username = (data['username'] as String?)?.trim() ?? '';
      if (username.isNotEmpty) return username;
      final fullName = (data['fullName'] as String?)?.trim() ?? '';
      if (fullName.isNotEmpty) return fullName;
    } catch (_) {}
    final authName = currentFirebaseUser?.displayName?.trim() ?? '';
    return authName.isNotEmpty ? authName : 'Someone';
  }

  Future<void> reactToBookReview({
    required String bookId,
    required String reviewId,
    required String reactionKey,
    String? reactorUid,
    String? reactorName,
  }) async {
    final normalizedKey = reactionKey.trim();
    if (bookId.trim().isEmpty ||
        reviewId.trim().isEmpty ||
        normalizedKey.isEmpty) {
      return;
    }

    final effectiveReactorUid = (reactorUid ?? currentFirebaseUser?.uid ?? '')
        .trim();
    final reviewRef = _booksCol.doc(bookId).collection('reviews').doc(reviewId);

    String contentOwnerUid = '';
    bool addedNewReaction = false;

    if (effectiveReactorUid.isEmpty) {
      await reviewRef.set({
        'reactions': {normalizedKey: FieldValue.increment(1)},
      }, SetOptions(merge: true));
      return;
    }

    await _db.runTransaction((tx) async {
      final snap = await tx.get(reviewRef);
      final data =
          snap.data() as Map<String, dynamic>? ?? const <String, dynamic>{};

      contentOwnerUid =
          (data['reviewerId'] as String?) ?? (data['userId'] as String?) ?? '';

      final rawReactions =
          (data['reactions'] as Map?) ?? const <dynamic, dynamic>{};
      final counts = <String, int>{
        for (final entry in rawReactions.entries)
          entry.key.toString(): (entry.value as num?)?.toInt() ?? 0,
      };

      final rawUserReactions =
          (data['userReactions'] as Map?) ?? const <dynamic, dynamic>{};
      final userReactions = <String, String>{
        for (final entry in rawUserReactions.entries)
          if (entry.value != null && entry.value.toString().isNotEmpty)
            entry.key.toString(): entry.value.toString(),
      };

      final previousKey = userReactions[effectiveReactorUid];

      if (previousKey == normalizedKey) {
        // Toggle off existing reaction
        final currentCount = counts[normalizedKey] ?? 0;
        counts[normalizedKey] = currentCount > 0 ? currentCount - 1 : 0;
        userReactions.remove(effectiveReactorUid);
        addedNewReaction = false;
      } else {
        // Decrement previous reaction if switching from another one
        if (previousKey != null && previousKey.isNotEmpty) {
          final prevCount = counts[previousKey] ?? 0;
          counts[previousKey] = prevCount > 0 ? prevCount - 1 : 0;
        }
        // Increment newly selected reaction
        counts[normalizedKey] = (counts[normalizedKey] ?? 0) + 1;
        userReactions[effectiveReactorUid] = normalizedKey;
        addedNewReaction = true;
      }

      tx.set(reviewRef, {
        'reactions': counts,
        'userReactions': userReactions,
      }, SetOptions(merge: true));
    });

    if (!addedNewReaction ||
        contentOwnerUid.isEmpty ||
        contentOwnerUid == effectiveReactorUid) {
      return;
    }

    final resolvedName = (reactorName?.trim().isNotEmpty ?? false)
        ? reactorName!.trim()
        : await _resolveReactorDisplayName(effectiveReactorUid);

    await createUserNotification(
      recipientUid: contentOwnerUid,
      actorUid: effectiveReactorUid,
      type: 'reaction',
      title: 'New Reaction',
      body: '$resolvedName reacted ($normalizedKey) to your review.',
      route: '/book/$bookId',
      bookId: bookId,
    );
  }

  // club details:
  Stream streamClubDetail(String clubId) {
    if (clubId.isEmpty) return Stream.value(null);
    return _clubsCol
        .doc(clubId)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return null;
          return BookClubModel.fromSnapshot(doc);
        })
        .handleError((_) => null);
  }

  Stream streamClubPosts(String clubId, {int? limit}) {
    if (clubId.isEmpty) return Stream.value(const <DiscussionPostModel>[]);
    var query = _clubsCol
        .doc(clubId)
        .collection('posts')
        .orderBy('createdAt', descending: true);
    if (limit != null) {
      query = query.limit(limit);
    }
    return query
        .snapshots()
        .map((snap) => snap.docs.map(DiscussionPostModel.fromSnapshot).toList())
        .handleError((_) => <DiscussionPostModel>[]);
  }

  Future<void> reactToClubPost({
    required String clubId,
    required String postId,
    required String reactionKey,
    String? reactorUid,
    String? reactorName,
  }) async {
    final effectiveReactorUid = reactorUid ?? currentFirebaseUser?.uid ?? '';
    if (effectiveReactorUid.isEmpty) return;

    final postRef = _clubsCol.doc(clubId).collection('posts').doc(postId);

    final added = await _toggleSingleReactionTransaction(
      docRef: postRef,
      reactorUid: effectiveReactorUid,
      reactionKey: reactionKey,
    );
    if (!added) return;

    final postSnap = await postRef.get();
    final contentOwnerUid =
        (postSnap.data() as Map<String, dynamic>?)?['authorId'] as String? ??
        '';
    if (contentOwnerUid.isEmpty || contentOwnerUid == effectiveReactorUid) {
      return;
    }

    final muted = await streamIsClubMuted(
      contentOwnerUid,
      clubId,
    ).first.catchError((_) => false);
    if (muted) return;

    final resolvedName = (reactorName?.trim().isNotEmpty ?? false)
        ? reactorName!.trim()
        : await _resolveReactorDisplayName(effectiveReactorUid);

    await createUserNotification(
      recipientUid: contentOwnerUid,
      actorUid: effectiveReactorUid,
      type: 'reaction',
      title: 'New Reaction',
      body: '$resolvedName reacted ($reactionKey) to your post.',
      route: '/clubs/$clubId/discussions',
      clubId: clubId,
    );
  }

  // book club settings
  Stream streamUsersList() {
    return _usersCol
        .snapshots()
        .map((snap) => snap.docs.map(AppUser.fromSnapshot).toList())
        .handleError((_) => <AppUser>[]);
  }

  Stream<bool> streamIsClubMuted(String uid, String clubId) {
    if (uid.isEmpty || clubId.isEmpty) return Stream.value(false);
    return _usersCol
        .doc(uid)
        .collection('muted_clubs')
        .doc(clubId)
        .snapshots()
        .map((doc) => doc.exists && ((doc.data()?['muted'] as bool?) ?? true))
        .handleError((_) => false);
  }

  Future setClubMuted({
    required String uid,
    required String clubId,
    required bool muted,
  }) async {
    final docRef = _usersCol.doc(uid).collection('muted_clubs').doc(clubId);
    if (muted) {
      await docRef.set({
        'muted': true,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      }, SetOptions(merge: true));
    } else {
      await docRef.delete();
    }
  }

  Future<void> updateBookClubSettings({
    required String clubId,
    String? name,
    bool? isPrivate,
    String? bookId,
    String? bookTitle,
    bool updateCoverUrl = false,
    String? coverUrl,
    bool updateGenre = false,
    String? genre,
    bool updateMaxParticipants = false,
    int? maxParticipants,
    bool updateDeadline = false,
    DateTime? deadline,
  }) async {
    final updates = <String, dynamic>{
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    };
    if (name != null) updates['name'] = name;
    if (isPrivate != null) updates['isPrivate'] = isPrivate;
    if (bookId != null) updates['bookId'] = bookId;
    if (bookTitle != null) updates['bookTitle'] = bookTitle;
    if (updateCoverUrl || coverUrl != null) updates['coverUrl'] = coverUrl;
    if (updateGenre) updates['genre'] = genre;
    if (updateMaxParticipants) updates['maxParticipants'] = maxParticipants;
    if (updateDeadline) {
      updates['deadline'] = deadline != null
          ? Timestamp.fromDate(deadline)
          : null;
    }
    await _clubsCol.doc(clubId).set(updates, SetOptions(merge: true));
  }

  Future leaveBookClub({required String uid, required String clubId}) async {
    await _clubsCol.doc(clubId).set({
      'memberIds': FieldValue.arrayRemove([uid]),
    }, SetOptions(merge: true));
  }

  // posts and comments:
  Future<void> createClubPost({
    required String clubId,
    required String authorId,
    required String authorName,
    String? authorAvatarUrl,
    required String bodyText,
    bool containsSpoiler = false,
  }) async {
    final postRef = _db
        .collection('book_clubs')
        .doc(clubId)
        .collection('posts')
        .doc();

    await postRef.set({
      'clubId': clubId,
      'authorId': authorId,
      'authorName': authorName,
      'authorAvatarUrl': authorAvatarUrl,
      'bodyText': bodyText.trim(),
      'containsSpoiler': containsSpoiler,
      'reactions': {'like': 0, 'heart': 0, 'wow': 0, 'smile': 0},
      'commentCount': 0,
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });

    final clubSnap = await _clubsCol.doc(clubId).get();
    final clubData = clubSnap.data() as Map<String, dynamic>? ?? const {};
    final clubName = (clubData['name'] as String?) ?? 'Book Club';
    final memberIds = List<String>.from(clubData['memberIds'] ?? const []);

    for (final memberId in memberIds) {
      if (memberId == authorId) continue;
      final muted = await streamIsClubMuted(
        memberId,
        clubId,
      ).first.catchError((_) => false);
      if (muted) continue;
      await createUserNotification(
        recipientUid: memberId,
        actorUid: authorId,
        type: 'club_post',
        title: 'New Post in $clubName',
        body: '$authorName started a new discussion.',
        route: '/clubs/$clubId/discussions',
        clubId: clubId,
      );
    }
  }

  Stream streamPostComments(String clubId, String postId) {
    if (clubId.isEmpty || postId.isEmpty) return Stream.value(const []);
    return _clubsCol
        .doc(clubId)
        .collection('posts')
        .doc(postId)
        .collection('comments')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList())
        .handleError((_) => const []);
  }

  Future<void> addPostComment({
    required String clubId,
    required String postId,
    required String authorId,
    required String authorName,
    String? replyToAuthor,
    String? replyToAuthorId,
    required String commentText,
    bool containsSpoiler = false,
  }) async {
    final postRef = _db
        .collection('book_clubs')
        .doc(clubId)
        .collection('posts')
        .doc(postId);
    final commentRef = postRef.collection('comments').doc();

    final batch = _db.batch();
    batch.set(commentRef, {
      'authorId': authorId,
      'authorName': authorName,
      'replyToAuthor': replyToAuthor,
      'bodyText': commentText.trim(),
      'containsSpoiler': containsSpoiler,
      'reactions': {'like': 0, 'heart': 0, 'wow': 0, 'smile': 0},
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });
    batch.set(postRef, {
      'commentCount': FieldValue.increment(1),
    }, SetOptions(merge: true));
    await batch.commit();

    final postSnap = await postRef.get();
    final postAuthorId =
        (postSnap.data() as Map<String, dynamic>?)?['authorId'] as String? ??
        '';

    String? resolvedReplyUid = replyToAuthorId;
    if ((resolvedReplyUid == null || resolvedReplyUid.isEmpty) &&
        replyToAuthor != null &&
        replyToAuthor.trim().isNotEmpty) {
      final userQuery = await _usersCol
          .where('usernameLower', isEqualTo: replyToAuthor.trim().toLowerCase())
          .limit(1)
          .get();
      if (userQuery.docs.isNotEmpty) {
        resolvedReplyUid = userQuery.docs.first.id;
      }
    }

    final recipients = <String>{
      if (postAuthorId.isNotEmpty) postAuthorId,
      if (resolvedReplyUid != null && resolvedReplyUid.isNotEmpty)
        resolvedReplyUid,
    };

    for (final targetUid in recipients) {
      if (targetUid == authorId) continue;
      final muted = await streamIsClubMuted(
        targetUid,
        clubId,
      ).first.catchError((_) => false);
      if (muted) continue;

      await createUserNotification(
        recipientUid: targetUid,
        actorUid: authorId,
        type: 'club_comment',
        title: replyToAuthor != null ? 'New Reply' : 'New Comment',
        body: '$authorName replied in your book club discussion.',
        route: '/clubs/$clubId/discussions',
        clubId: clubId,
      );
    }
  }

  Future<bool> _toggleSingleReactionTransaction({
    required DocumentReference docRef,
    required String reactorUid,
    required String reactionKey,
  }) async {
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(docRef);
      final data = snap.data() as Map<String, dynamic>? ?? const {};
      final rawReactions = Map<String, dynamic>.from(
        (data['reactions'] as Map?) ?? const {},
      );
      final rawUserReactions = Map<String, dynamic>.from(
        (data['userReactions'] as Map?) ?? const {},
      );

      final previousKey = rawUserReactions[reactorUid]?.toString() ?? '';

      if (previousKey == reactionKey) {
        // Tap same reaction -> remove it
        final currentCount = (rawReactions[reactionKey] as num?)?.toInt() ?? 0;
        rawReactions[reactionKey] = (currentCount - 1).clamp(0, 1 << 30);
        rawUserReactions.remove(reactorUid);
        tx.set(docRef, {
          'reactions': rawReactions,
          'userReactions': rawUserReactions,
        }, SetOptions(merge: true));
        return false;
      }

      // Tap different reaction -> remove previous reaction if any, then add new one
      if (previousKey.isNotEmpty) {
        final prevCount = (rawReactions[previousKey] as num?)?.toInt() ?? 0;
        rawReactions[previousKey] = (prevCount - 1).clamp(0, 1 << 30);
      }

      final nextCount = (rawReactions[reactionKey] as num?)?.toInt() ?? 0;
      rawReactions[reactionKey] = nextCount + 1;
      rawUserReactions[reactorUid] = reactionKey;

      tx.set(docRef, {
        'reactions': rawReactions,
        'userReactions': rawUserReactions,
      }, SetOptions(merge: true));
      return true;
    });
  }

  Future<void> reactToPostComment({
    required String clubId,
    required String postId,
    required String commentId,
    required String reactionKey,
    String? reactorUid,
    String? reactorName,
  }) async {
    final effectiveReactorUid = reactorUid ?? currentFirebaseUser?.uid ?? '';
    if (effectiveReactorUid.isEmpty) return;

    final commentRef = _clubsCol
        .doc(clubId)
        .collection('posts')
        .doc(postId)
        .collection('comments')
        .doc(commentId);

    final added = await _toggleSingleReactionTransaction(
      docRef: commentRef,
      reactorUid: effectiveReactorUid,
      reactionKey: reactionKey,
    );
    if (!added) return;

    final commentSnap = await commentRef.get();
    final contentOwnerUid =
        (commentSnap.data() as Map<String, dynamic>?)?['authorId'] as String? ??
        '';
    if (contentOwnerUid.isEmpty || contentOwnerUid == effectiveReactorUid) {
      return;
    }

    final muted = await streamIsClubMuted(
      contentOwnerUid,
      clubId,
    ).first.catchError((_) => false);
    if (muted) return;

    final resolvedName = (reactorName?.trim().isNotEmpty ?? false)
        ? reactorName!.trim()
        : await _resolveReactorDisplayName(effectiveReactorUid);

    await createUserNotification(
      recipientUid: contentOwnerUid,
      actorUid: effectiveReactorUid,
      type: 'reaction',
      title: 'New Reaction',
      body: '$resolvedName reacted ($reactionKey) to your comment.',
      route: '/clubs/$clubId/discussions',
      clubId: clubId,
    );
  }

  // freemium stuff:
  Future<bool> isUserPremium(String uid) async {
    if (uid.isEmpty) return false;
    final doc = await _usersCol.doc(uid).get();
    final data = doc.data() as Map?;
    return (data?['subscriptionStatus'] as String?) == 'premium';
  }

  Future<bool> canSubscribeToMoreSerials(String uid) async {
    if (uid.isEmpty) return false;
    if (await isUserPremium(uid)) return true;
    final snap = await _usersCol.doc(uid).collection('serial_progress').get();
    final activeCount = snap.docs.where((doc) {
      final data = doc.data();
      final status = (data['status'] as String?) ?? 'subscribed';
      return status != 'completed';
    }).length;
    return activeCount < FreemiumLimits.maxFreeActiveSerials;
  }

  // join book club
  Future joinBookClub({required String uid, required String clubId}) async {
    await _clubsCol.doc(clubId).set({
      'memberIds': FieldValue.arrayUnion([uid]),
    }, SetOptions(merge: true));
  }

  // book club functions:
  Future<bool> canJoinOrCreateClub(String uid) async {
    if (uid.isEmpty) return false;
    if (await isUserPremium(uid)) return true;
    final snap = await _clubsCol.where('memberIds', arrayContains: uid).get();
    final activeClubsCount = snap.docs.where((doc) {
      final data = doc.data();
      return (data['isEnded'] as bool?) != true;
    }).length;
    return activeClubsCount < FreemiumLimits.maxFreeActiveClubs;
  }

  Future endBookClub(String clubId) async {
    await _clubsCol.doc(clubId).set({
      'isEnded': true,
      'endedAt': Timestamp.fromDate(DateTime.now()),
    }, SetOptions(merge: true));
  }

  Future deleteBookClub(String clubId) async {
    final clubRef = _clubsCol.doc(clubId);
    final postsSnap = await clubRef.collection('posts').get();
    final batch = _db.batch();
    for (final postDoc in postsSnap.docs) {
      final commentsSnap = await postDoc.reference.collection('comments').get();
      for (final commentDoc in commentsSnap.docs) {
        batch.delete(commentDoc.reference);
      }
      batch.delete(postDoc.reference);
    }
    batch.delete(clubRef);
    await batch.commit();
  }

  // reading mode:
  Stream streamBookIssueContent(String bookId, int issueNumber) {
    if (bookId.isEmpty) return Stream.value(null);
    return _booksCol
        .doc(bookId)
        .collection('issues')
        .doc('issue_$issueNumber')
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return null;
          return SerialIssueModel.fromSnapshot(doc);
        })
        .handleError((_) => null);
  }

  Stream streamSingleSerialProgress(String uid, String bookId) {
    if (uid.isEmpty || bookId.isEmpty) return Stream.value(null);
    return _usersCol
        .doc(uid)
        .collection('serial_progress')
        .doc(bookId)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return null;
          return SerialProgressModel.fromSnapshot(doc);
        })
        .handleError((_) => null);
  }

  Future<void> incrementCurrentMonthIssuesRead(String uid) async {
    if (uid.isEmpty) return;
    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final now = DateTime.now();
    final docId = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final label = monthNames[now.month - 1];

    await _db
        .collection('users')
        .doc(uid)
        .collection('monthly_stats')
        .doc(docId)
        .set({
          'label': label,
          'year': now.year,
          'month': now.month,
          'issuesRead': FieldValue.increment(1),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  Future<void> updateIssueReadingProgress({
    required String uid,
    required String bookId,
    required int currentIssue,
    required int totalIssues,
  }) async {
    if (uid.isEmpty || bookId.isEmpty) return;

    final safeTotal = totalIssues > 0 ? totalIssues : 1;
    final clampedIssue = currentIssue.clamp(0, safeTotal);
    final ratio = (clampedIssue / safeTotal).clamp(0.0, 1.0);
    final isDone = clampedIssue >= safeTotal;

    final progressRef = _usersCol
        .doc(uid)
        .collection('serial_progress')
        .doc(bookId);

    // Determine how many newly read issues were completed since last save
    final existingSnap = await progressRef.get();
    final previousIssue = existingSnap.exists
        ? ((existingSnap.data()?['currentIssue'] as num?)?.toInt() ?? 0)
        : 0;
    final newlyReadCount = clampedIssue > previousIssue
        ? (clampedIssue - previousIssue)
        : 0;

    final now = DateTime.now();
    await progressRef.set({
      'currentIssue': clampedIssue,
      'totalIssues': safeTotal,
      'progress': ratio,
      'status': isDone ? 'completed' : 'subscribed',
      'updatedAt': Timestamp.fromDate(now),
    }, SetOptions(merge: true));

    if (newlyReadCount > 0) {
      const monthNames = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final docId = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      final label = monthNames[now.month - 1];

      await _usersCol.doc(uid).collection('monthly_stats').doc(docId).set({
        'label': label,
        'year': now.year,
        'month': now.month,
        'issuesRead': FieldValue.increment(newlyReadCount),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  Future<void> saveIssueScrollPosition({
    required String uid,
    required String bookId,
    required int issueNumber,
    required double scrollOffset,
    required double issueProgress,
    required double overallProgress,
  }) async {
    if (uid.trim().isEmpty || bookId.trim().isEmpty) return;

    final clampedIssueProgress = issueProgress.clamp(0.0, 1.0);
    final clampedOverallProgress = overallProgress.clamp(0.0, 1.0);

    await _db
        .collection('users')
        .doc(uid.trim())
        .collection('serial_progress')
        .doc(bookId.trim())
        .set({
          'currentIssue': issueNumber,
          'lastReadIssue': issueNumber,
          'lastScrollOffset': scrollOffset,
          'issueProgress': clampedIssueProgress,
          'progress': clampedOverallProgress,
          'issueScrollOffsets': {issueNumber.toString(): scrollOffset},
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  Future<void> markIssueCompleted({
    required String uid,
    required String bookId,
    required int issueNumber,
    required int totalIssues,
  }) async {
    if (uid.isEmpty || bookId.isEmpty) return;
    final safeTotal = totalIssues > 0 ? totalIssues : 1;
    final completedFraction = (issueNumber / safeTotal).clamp(0.0, 1.0);
    await _db
        .collection('users')
        .doc(uid)
        .collection('serialProgress')
        .doc(bookId)
        .set({
          'completedIssues': FieldValue.arrayUnion([issueNumber]),
          'lastCompletedIssue': issueNumber,
          'lastScrollOffset': 0.0,
          'issueScrollOffsets': {issueNumber.toString(): 0.0},
          'progress': completedFraction,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  Stream streamReaderPreferences(String uid) {
    if (uid.isEmpty) return Stream.value(const {});
    return _usersCol
        .doc(uid)
        .collection('preferences')
        .doc('reader')
        .snapshots()
        .map((doc) => doc.data() ?? const {})
        .handleError((_) => const {});
  }

  Future saveReaderPreferences({
    required String uid,
    required String theme,
    required String fontFamily,
    required double fontSize,
    required double lineHeight,
    required double horizontalMargin,
  }) async {
    await _usersCol.doc(uid).collection('preferences').doc('reader').set({
      'theme': theme,
      'fontFamily': fontFamily,
      'fontSize': fontSize,
      'lineHeight': lineHeight,
      'horizontalMargin': horizontalMargin,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    }, SetOptions(merge: true));
  }

  Stream streamIssueNotes({
    required String uid,
    required String bookId,
    required int issueNumber,
  }) {
    if (uid.isEmpty || bookId.isEmpty) return Stream.value(const []);
    return _usersCol
        .doc(uid)
        .collection('serial_progress')
        .doc(bookId)
        .collection('notes')
        .where('issueNumber', isEqualTo: issueNumber)
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList())
        .handleError((_) => const []);
  }

  Future addIssueNote({
    required String uid,
    required String bookId,
    required int issueNumber,
    required String text,
  }) async {
    await _usersCol
        .doc(uid)
        .collection('serial_progress')
        .doc(bookId)
        .collection('notes')
        .add({
          'issueNumber': issueNumber,
          'text': text.trim(),
          'createdAt': Timestamp.fromDate(DateTime.now()),
        });
  }

  // serial details:
  Stream streamBookIssuesDetails(String bookId) {
    if (bookId.isEmpty) return Stream.value(const <SerialIssueModel>[]);
    return _booksCol
        .doc(bookId)
        .collection('issues')
        .orderBy('issueNumber', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map(SerialIssueModel.fromSnapshot).toList())
        .handleError((_) => <SerialIssueModel>[]);
  }

  Future updateSerialPauseState({
    required String uid,
    required String bookId,
    required bool paused,
  }) async {
    await _usersCol.doc(uid).collection('serial_progress').doc(bookId).set({
      'isPaused': paused,
      'status': paused ? 'paused' : 'subscribed',
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    }, SetOptions(merge: true));
  }

  Future updateSerialSchedule({
    required String uid,
    required String bookId,
    required int preferredDeliveryHour,
  }) async {
    await _usersCol.doc(uid).collection('serial_progress').doc(bookId).set({
      'preferredDeliveryHour': preferredDeliveryHour,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    }, SetOptions(merge: true));
  }

  Future addToTbrAndPauseSerial({
    required String uid,
    required String bookId,
    required String bookTitle,
  }) async {
    final tbrCol = _usersCol.doc(uid).collection('tbr_lists');
    final existingSnap = await tbrCol.limit(1).get();
    final String targetListId;
    if (existingSnap.docs.isNotEmpty) {
      targetListId = existingSnap.docs.first.id;
    } else {
      final created = await tbrCol.add({
        'name': 'My TBR',
        'bookIds': const [],
        'createdAt': Timestamp.fromDate(DateTime.now()),
      });
      targetListId = created.id;
    }
    await tbrCol.doc(targetListId).set({
      'bookIds': FieldValue.arrayUnion([bookId]),
    }, SetOptions(merge: true));
    await updateSerialPauseState(uid: uid, bookId: bookId, paused: true);
  }

  Future deleteSerialSubscription({
    required String uid,
    required String bookId,
  }) async {
    await _usersCol.doc(uid).collection('serial_progress').doc(bookId).delete();
  }

  // create book review
  Future<void> createBookReview({
    required String bookId,
    required String reviewerId,
    required String reviewerName,
    required String reviewText,
    required int rating,
    bool containsSpoiler = false,
  }) async {
    final cleanBookId = bookId.trim();
    final cleanReviewerId = reviewerId.trim();
    final cleanText = reviewText.trim();
    if (cleanBookId.isEmpty || cleanReviewerId.isEmpty || cleanText.isEmpty) {
      return;
    }

    final clampedRating = rating.clamp(1, 5);
    final reviewRef = _booksCol
        .doc(cleanBookId)
        .collection('reviews')
        .doc(cleanReviewerId);

    await _db.runTransaction((tx) async {
      final existingSnap = await tx.get(reviewRef);
      final isUpdate = existingSnap.exists;

      final payload = <String, dynamic>{
        'id': cleanReviewerId,
        'bookId': cleanBookId,
        'reviewerId': cleanReviewerId,
        'reviewerName': reviewerName.trim().isNotEmpty
            ? reviewerName.trim()
            : 'Reader',
        'reviewText': cleanText,
        'rating': clampedRating,
        'containsSpoiler': containsSpoiler,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (!isUpdate) {
        payload['createdAt'] = FieldValue.serverTimestamp();
        payload['reactions'] = <String, int>{};
        payload['userReactions'] = <String, String>{};
      }

      tx.set(reviewRef, payload, SetOptions(merge: true));
    });
  }

  Stream streamSharedTbrList({
    required String ownerUid,
    required String listId,
  }) {
    if (ownerUid.isEmpty || listId.isEmpty) return Stream.value(null);
    return _usersCol
        .doc(ownerUid)
        .collection('tbr_lists')
        .doc(listId)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return null;
          final data = doc.data() as Map;
          return {'id': doc.id, ...data};
        })
        .handleError((_) => null);
  }

  // highlights and notes:
  /// Streams all saved highlights (and attached notes) for a specific book issue.
  Stream<List> streamIssueHighlights({
    required String uid,
    required String bookId,
    required int issueNumber,
  }) {
    if (uid.isEmpty || bookId.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('users')
        .doc(uid)
        .collection('issue_highlights')
        .where('bookId', isEqualTo: bookId)
        .where('issueNumber', isEqualTo: issueNumber)
        .snapshots()
        .map((snap) {
          final list = snap.docs.map((doc) {
            final data = doc.data();
            return {'id': doc.id, ...data};
          }).toList();
          list.sort(
            (a, b) => ((a['startOffset'] as num?)?.toInt() ?? 0).compareTo(
              (b['startOffset'] as num?)?.toInt() ?? 0,
            ),
          );
          return list;
        })
        .handleError((_) => const []);
  }

  /// Creates or updates a highlight on a selected text range, with an optional note.
  Future<void> saveIssueHighlight({
    required String uid,
    required String bookId,
    required int issueNumber,
    required int startOffset,
    required int endOffset,
    required String selectedText,
    String? noteText,
    String colorHex = 'FFF59D',
  }) async {
    if (uid.isEmpty || bookId.isEmpty) return;
    final cleanSelected = selectedText.trim();
    if (cleanSelected.isEmpty || endOffset <= startOffset) return;

    final docId = '${bookId}_issue_${issueNumber}_${startOffset}_$endOffset';
    final payload = <String, dynamic>{
      'bookId': bookId,
      'issueNumber': issueNumber,
      'startOffset': startOffset,
      'endOffset': endOffset,
      'selectedText': cleanSelected,
      'colorHex': colorHex,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    };

    if (noteText != null && noteText.trim().isNotEmpty) {
      payload['noteText'] = noteText.trim();
    } else if (noteText != null) {
      payload['noteText'] = FieldValue.delete();
    }

    await _db
        .collection('users')
        .doc(uid)
        .collection('issue_highlights')
        .doc(docId)
        .set(payload, SetOptions(merge: true));
  }

  /// Deletes a highlight (and any note attached to it).
  Future<void> deleteIssueHighlight({
    required String uid,
    required String highlightId,
  }) async {
    if (uid.isEmpty || highlightId.isEmpty) return;
    await _db
        .collection('users')
        .doc(uid)
        .collection('issue_highlights')
        .doc(highlightId)
        .delete();
  }

  // search book clubs by id or invite link
  Stream streamClubByIdOrInviteCode({String? clubId, String? inviteCode}) {
    final trimmedId = (clubId ?? '').trim();
    final trimmedCode = (inviteCode ?? '').trim().toUpperCase();

    if (trimmedId.isNotEmpty) {
      return _clubsCol
          .doc(trimmedId)
          .snapshots()
          .asyncMap((doc) async {
            if (doc.exists && doc.data() != null) {
              return BookClubModel.fromSnapshot(doc);
            }
            if (trimmedCode.isNotEmpty) {
              final byCode = await _clubsCol
                  .where('inviteCode', isEqualTo: trimmedCode)
                  .limit(1)
                  .get();
              if (byCode.docs.isNotEmpty) {
                return BookClubModel.fromSnapshot(byCode.docs.first);
              }
            }
            return null;
          })
          .handleError((_) => null);
    }

    if (trimmedCode.isNotEmpty) {
      return _clubsCol
          .where('inviteCode', isEqualTo: trimmedCode)
          .limit(1)
          .snapshots()
          .map((snap) {
            if (snap.docs.isEmpty) return null;
            return BookClubModel.fromSnapshot(snap.docs.first);
          })
          .handleError((_) => null);
    }

    return Stream.value(null);
  }

  // profile image and book club image uploads
  Future updateUserProfileImage({
    required String uid,
    required String profileImageUrl,
  }) async {
    if (uid.isEmpty) return;
    await _db.collection('users').doc(uid).set({
      'profileImageUrl': profileImageUrl,
    }, SetOptions(merge: true));
  }

  Future updateBookClubCoverImage({
    required String clubId,
    required String coverUrl,
  }) async {
    if (clubId.isEmpty) return;
    await _db.collection('book_clubs').doc(clubId).set({
      'coverUrl': coverUrl,
    }, SetOptions(merge: true));
  }

  /// Creates an in-app + FCM-trigger notification document for [recipientUid].
  /// Creates an in-app + FCM-trigger notification document for [recipientUid].
  /// Creating or updating this document triggers Firestore v2 Cloud Functions
  /// (`onDocumentCreated`, `onDocumentUpdated`, `onDocumentWritten`).
  Future<void> createUserNotification({
    required String recipientUid,
    required String
    type, // 'club_post' | 'club_comment' | 'reaction' | 'serial_unlock'
    required String title,
    required String body,
    String? route,
    String? actorUid,
    String? clubId,
    String? bookId,
  }) async {
    if (recipientUid.isEmpty || recipientUid == actorUid) return;

    final userDoc = await _usersCol.doc(recipientUid).get();
    final userData = userDoc.data() as Map<String, dynamic>? ?? const {};
    final pushEnabled = (userData['pushNotificationsEnabled'] as bool?) ?? true;

    await _usersCol.doc(recipientUid).collection('notifications').add({
      'type': type,
      'title': title,
      'body': body,
      'route': route ?? '',
      'actorUid': actorUid ?? '',
      'clubId': clubId ?? '',
      'bookId': bookId ?? '',
      'isRead': false,
      'deliverPush': pushEnabled,
      'pushSentAt': null,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Optional helper if you re-trigger a push by updating an existing notification doc
  /// (which fires `onDocumentUpdated` and `onDocumentWritten` in Cloud Functions v2).
  Future<void> requestPushRedelivery({
    required String recipientUid,
    required String notificationId,
  }) async {
    if (recipientUid.isEmpty || notificationId.isEmpty) return;
    await _usersCol
        .doc(recipientUid)
        .collection('notifications')
        .doc(notificationId)
        .set({
          'deliverPush': true,
          'pushRetryRequestedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  Future<void> saveUserFcmToken({
    required String uid,
    required String token,
  }) async {
    if (uid.isEmpty || token.isEmpty) return;
    await _usersCol.doc(uid).set({
      'fcmTokens': FieldValue.arrayUnion([token]),
      'lastFcmToken': token,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
