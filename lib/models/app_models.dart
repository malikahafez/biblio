import 'package:cloud_firestore/cloud_firestore.dart';

class AppUser {
  final String uid;
  final String email;
  final String username;
  final String usernameLower;
  final String fullName;
  final DateTime? dob;
  final String subscriptionStatus; // 'free' | 'premium'
  final String profileImageUrl;
  final DateTime createdAt;
  final List<String> badgeNames;
  final bool hideSpoilersByDefault;
  final bool pushNotificationsEnabled;

  const AppUser({
    required this.uid,
    required this.email,
    required this.username,
    required this.usernameLower,
    this.fullName = '',
    this.dob,
    this.subscriptionStatus = 'free',
    this.profileImageUrl = '',
    required this.createdAt,
    this.badgeNames = const [],
    this.hideSpoilersByDefault = true,
    this.pushNotificationsEnabled = true,
  });

  factory AppUser.fromMap(String uid, Map<String, dynamic> map) {
    final createdTs = map['createdAt'] ?? map['joinedAt'];
    final dobTs = map['dob'];
    return AppUser(
      uid: uid,
      email: (map['email'] as String?) ?? '',
      username: (map['username'] as String?) ?? '',
      usernameLower:
          (map['usernameLower'] as String?) ??
          ((map['username'] as String?) ?? '').toLowerCase(),
      fullName: (map['fullName'] as String?) ?? '',
      dob: dobTs is Timestamp ? dobTs.toDate() : null,
      subscriptionStatus: (map['subscriptionStatus'] as String?) ?? 'free',
      profileImageUrl: (map['profileImageUrl'] as String?) ?? '',
      createdAt: createdTs is Timestamp ? createdTs.toDate() : DateTime.now(),
      badgeNames: List<String>.from((map['badgeNames'] as List?) ?? const []),
      hideSpoilersByDefault: (map['hideSpoilersByDefault'] as bool?) ?? true,
    );
  }

  factory AppUser.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    return AppUser.fromMap(doc.id, data ?? <String, dynamic>{});
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'username': username,
      'usernameLower': usernameLower,
      'fullName': fullName,
      'dob': dob != null ? Timestamp.fromDate(dob!) : null,
      'subscriptionStatus': subscriptionStatus,
      'profileImageUrl': profileImageUrl,
      'createdAt': Timestamp.fromDate(createdAt),
      'badgeNames': badgeNames,
      'hideSpoilersByDefault': hideSpoilersByDefault,
    };
  }
}

class BookModel {
  final String id;
  final int? gutendexId;
  final String title;
  final String author;
  final int releaseYear;
  final String summary;
  final String? coverUrl;
  final String? textDownloadUrl;
  final List<String> genres;
  final int totalIssues;
  final double rating;
  final int ratingCount;

  const BookModel({
    required this.id,
    this.gutendexId,
    required this.title,
    required this.author,
    required this.releaseYear,
    required this.summary,
    this.coverUrl,
    this.textDownloadUrl,
    this.genres = const [],
    this.totalIssues = 20,
    this.rating = 0.0,
    this.ratingCount = 0,
  });

  factory BookModel.fromMap(String id, Map<String, dynamic> map) {
    return BookModel(
      id: id,
      gutendexId: (map['gutendexId'] as num?)?.toInt(),
      title: (map['title'] as String?) ?? 'Untitled',
      author: (map['author'] as String?) ?? 'Unknown Author',
      releaseYear: (map['releaseYear'] as num?)?.toInt() ?? 0,
      summary: (map['summary'] as String?) ?? '',
      coverUrl: map['coverUrl'] as String?,
      textDownloadUrl: map['textDownloadUrl'] as String?,
      genres: List<String>.from((map['genres'] as List?) ?? const []),
      totalIssues: (map['totalIssues'] as num?)?.toInt() ?? 20,
      rating: (map['rating'] as num?)?.toDouble() ?? 0.0,
      ratingCount: (map['ratingCount'] as num?)?.toInt() ?? 0,
    );
  }

  factory BookModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    return BookModel.fromMap(doc.id, data ?? <String, dynamic>{});
  }

  Map<String, dynamic> toMap() {
    return {
      'gutendexId': gutendexId,
      'title': title,
      'author': author,
      'releaseYear': releaseYear,
      'summary': summary,
      'coverUrl': coverUrl,
      'textDownloadUrl': textDownloadUrl,
      'genres': genres,
      'totalIssues': totalIssues,
      'rating': rating,
      'ratingCount': ratingCount,
    };
  }
}

class SerialIssueModel {
  final String bookId;
  final int issueNumber;
  final String title;
  final String content;
  final int wordCount;

  const SerialIssueModel({
    required this.bookId,
    required this.issueNumber,
    required this.title,
    required this.content,
    this.wordCount = 0,
  });

  factory SerialIssueModel.fromMap(String id, Map map) {
    final parsedNum =
        (map['issueNumber'] as num?)?.toInt() ??
        int.tryParse(id.replaceFirst('issue_', '')) ??
        1;
    final body = (map['content'] as String?) ?? '';
    return SerialIssueModel(
      bookId: (map['bookId'] as String?) ?? '',
      issueNumber: parsedNum,
      title: (map['title'] as String?) ?? 'Issue $parsedNum',
      content: body,
      wordCount:
          (map['wordCount'] as num?)?.toInt() ??
          body.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length,
    );
  }

  factory SerialIssueModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map?;
    return SerialIssueModel.fromMap(doc.id, data ?? const {});
  }

  Map toMap() {
    return {
      'bookId': bookId,
      'issueNumber': issueNumber,
      'title': title,
      'content': content,
      'wordCount': wordCount,
    };
  }
}

class SerialProgressModel {
  final String bookId;
  final String userId;
  final String status;
  final int currentIssue;
  final int unlockedIssuesCount;
  final int totalIssues;
  final double progress;
  final bool isPaused;
  final int intervalHours;
  final int preferredDeliveryHour;
  final DateTime updatedAt;
  final List<int> completedIssues;
  final Map<String, double> issueScrollOffsets;
  final double lastScrollOffset;
  final int? lastReadIssue;

  const SerialProgressModel({
    required this.bookId,
    required this.userId,
    required this.status,
    required this.currentIssue,
    this.unlockedIssuesCount = 1,
    this.totalIssues = 20,
    required this.progress,
    required this.isPaused,
    this.intervalHours = 24,
    this.preferredDeliveryHour = 9,
    required this.updatedAt,
    this.completedIssues = const [],
    this.issueScrollOffsets = const {},
    this.lastScrollOffset = 0.0,
    this.lastReadIssue,
  });

  factory SerialProgressModel.fromMap(String bookId, Map map) {
    final ts = map['updatedAt'];
    final current = (map['currentIssue'] as num?)?.toInt() ?? 1;
    final unlocked = (map['unlockedIssuesCount'] as num?)?.toInt() ?? current;
    final rawCompleted = (map['completedIssues'] as List?) ?? const [];
    final parsedCompleted =
        rawCompleted
            .map(
              (e) => (e is num) ? e.toInt() : int.tryParse(e.toString()) ?? 0,
            )
            .where((n) => n > 0)
            .toSet()
            .toList()
          ..sort();

    final rawOffsets = (map['issueScrollOffsets'] as Map?) ?? const {};
    final parsedOffsets = <String, double>{
      for (final entry in rawOffsets.entries)
        if (entry.value is num)
          entry.key.toString(): (entry.value as num).toDouble().clamp(
            0.0,
            double.infinity,
          ),
    };

    final parsedLastOffset =
        ((map['lastScrollOffset'] as num?)?.toDouble() ?? 0.0).clamp(
          0.0,
          double.infinity,
        );

    final parsedLastIssue = (map['lastReadIssue'] as num?)?.toInt();

    return SerialProgressModel(
      bookId: bookId,
      userId: (map['userId'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'subscribed',
      currentIssue: current,
      unlockedIssuesCount: unlocked < 1 ? 1 : unlocked,
      totalIssues: (map['totalIssues'] as num?)?.toInt() ?? 20,
      progress: ((map['progress'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      isPaused: (map['isPaused'] as bool?) ?? false,
      intervalHours: (map['intervalHours'] as num?)?.toInt() ?? 24,
      preferredDeliveryHour:
          (map['preferredDeliveryHour'] as num?)?.toInt() ?? 9,
      updatedAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
      completedIssues: parsedCompleted,
      issueScrollOffsets: parsedOffsets,
      lastScrollOffset: parsedLastOffset,
      lastReadIssue: parsedLastIssue,
    );
  }

  factory SerialProgressModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map?;
    return SerialProgressModel.fromMap(doc.id, data ?? const {});
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'status': status,
      'currentIssue': currentIssue,
      'unlockedIssuesCount': unlockedIssuesCount,
      'totalIssues': totalIssues,
      'progress': progress.clamp(0.0, 1.0),
      'isPaused': isPaused,
      'intervalHours': intervalHours,
      'preferredDeliveryHour': preferredDeliveryHour,
      'updatedAt': Timestamp.fromDate(updatedAt),
      'completedIssues': completedIssues,
      'issueScrollOffsets': issueScrollOffsets,
      'lastScrollOffset': lastScrollOffset,
      if (lastReadIssue != null) 'lastReadIssue': lastReadIssue,
    };
  }
}

class BookClubModel {
  final String id;
  final String name;
  final String hostId;
  final String bookId;
  final String bookTitle;
  final String? coverUrl;
  final String? genre;
  final int? maxParticipants;
  final DateTime? deadline;
  final bool isPrivate;
  final bool isEnded;
  final String? inviteCode;
  final List<String> memberIds;
  final DateTime createdAt;

  const BookClubModel({
    required this.id,
    required this.name,
    required this.hostId,
    required this.bookId,
    required this.bookTitle,
    this.coverUrl,
    this.genre,
    this.maxParticipants,
    this.deadline,
    required this.isPrivate,
    this.isEnded = false,
    this.inviteCode,
    required this.memberIds,
    required this.createdAt,
  });

  factory BookClubModel.fromMap(String id, Map map) {
    final createdTs = map['createdAt'];
    final deadlineTs = map['deadline'];
    return BookClubModel(
      id: id,
      name: (map['name'] as String?) ?? 'Book Club',
      hostId: (map['hostId'] as String?) ?? '',
      bookId: (map['bookId'] as String?) ?? '',
      bookTitle: (map['bookTitle'] as String?) ?? '',
      coverUrl: map['coverUrl'] as String?,
      genre: map['genre'] as String?,
      maxParticipants: (map['maxParticipants'] as num?)?.toInt(),
      deadline: deadlineTs is Timestamp ? deadlineTs.toDate() : null,
      isPrivate: (map['isPrivate'] as bool?) ?? false,
      isEnded: (map['isEnded'] as bool?) ?? false,
      inviteCode: map['inviteCode'] as String?,
      memberIds: List<String>.from((map['memberIds'] as List?) ?? const []),
      createdAt: createdTs is Timestamp ? createdTs.toDate() : DateTime.now(),
    );
  }

  factory BookClubModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map?;
    return BookClubModel.fromMap(doc.id, data ?? const {});
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'hostId': hostId,
      'bookId': bookId,
      'bookTitle': bookTitle,
      'coverUrl': coverUrl,
      'genre': genre,
      'maxParticipants': maxParticipants,
      'deadline': deadline != null ? Timestamp.fromDate(deadline!) : null,
      'isPrivate': isPrivate,
      'isEnded': isEnded,
      'inviteCode': inviteCode,
      'memberIds': memberIds,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}

class DiscussionPostModel {
  final String id;
  final String clubId;
  final String authorId;
  final String authorName;
  final String? authorAvatarUrl;
  final String bodyText;
  final bool containsSpoiler;
  final Map<String, int> reactions;
  final Map<String, String> userReactions;
  final int commentCount;
  final DateTime createdAt;

  const DiscussionPostModel({
    required this.id,
    required this.clubId,
    required this.authorId,
    required this.authorName,
    this.authorAvatarUrl,
    required this.bodyText,
    this.containsSpoiler = false,
    this.reactions = const {},
    this.userReactions = const {},
    this.commentCount = 0,
    required this.createdAt,
  });

  factory DiscussionPostModel.fromMap(String id, Map<String, dynamic> map) {
    final ts = map['createdAt'];
    final rawReactions = (map['reactions'] as Map?) ?? const {};
    final rawUserReactions = (map['userReactions'] as Map?) ?? const {};
    return DiscussionPostModel(
      id: id,
      clubId: (map['clubId'] as String?) ?? '',
      authorId: (map['authorId'] as String?) ?? '',
      authorName: (map['authorName'] as String?) ?? 'Member',
      authorAvatarUrl: map['authorAvatarUrl'] as String?,
      bodyText: (map['bodyText'] as String?) ?? '',
      containsSpoiler: (map['containsSpoiler'] as bool?) ?? false,
      reactions: rawReactions.map(
        (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
      ),
      userReactions: rawUserReactions.map(
        (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
      ),
      commentCount: (map['commentCount'] as num?)?.toInt() ?? 0,
      createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }

  factory DiscussionPostModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    return DiscussionPostModel.fromMap(doc.id, data ?? <String, dynamic>{});
  }

  Map<String, dynamic> toMap() {
    return {
      'clubId': clubId,
      'authorId': authorId,
      'authorName': authorName,
      'authorAvatarUrl': authorAvatarUrl,
      'bodyText': bodyText,
      'containsSpoiler': containsSpoiler,
      'reactions': reactions,
      'userReactions': userReactions,
      'commentCount': commentCount,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}

class SerialSubscriptionSchedule {
  final String bookId;
  final String userId;
  final String status; // 'subscribed' | 'paused' | 'completed'
  final int highestDownloadedIssue;
  final int totalIssues;
  final int intervalHours; // Default 24 (daily); customizable for premium
  final int preferredDeliveryHour; // 0-23
  final bool isCustomSchedule;
  final DateTime lastDownloadedAt;
  final DateTime nextDeliveryAt;

  const SerialSubscriptionSchedule({
    required this.bookId,
    required this.userId,
    this.status = 'subscribed',
    required this.highestDownloadedIssue,
    required this.totalIssues,
    this.intervalHours = 24,
    this.preferredDeliveryHour = 9,
    this.isCustomSchedule = false,
    required this.lastDownloadedAt,
    required this.nextDeliveryAt,
  });

  factory SerialSubscriptionSchedule.fromMap(
    String bookId,
    Map<String, dynamic> map,
  ) {
    final lastTs = map['lastDownloadedAt'];
    final nextTs = map['nextDeliveryAt'];
    return SerialSubscriptionSchedule(
      bookId: bookId,
      userId: (map['userId'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'subscribed',
      highestDownloadedIssue:
          (map['highestDownloadedIssue'] as num?)?.toInt() ?? 1,
      totalIssues: (map['totalIssues'] as num?)?.toInt() ?? 1,
      intervalHours: (map['intervalHours'] as num?)?.toInt() ?? 24,
      preferredDeliveryHour:
          (map['preferredDeliveryHour'] as num?)?.toInt() ?? 9,
      isCustomSchedule: (map['isCustomSchedule'] as bool?) ?? false,
      lastDownloadedAt: lastTs is Timestamp ? lastTs.toDate() : DateTime.now(),
      nextDeliveryAt: nextTs is Timestamp
          ? nextTs.toDate()
          : DateTime.now().add(const Duration(hours: 24)),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'status': status,
      'highestDownloadedIssue': highestDownloadedIssue,
      'totalIssues': totalIssues,
      'intervalHours': intervalHours,
      'preferredDeliveryHour': preferredDeliveryHour,
      'isCustomSchedule': isCustomSchedule,
      'lastDownloadedAt': Timestamp.fromDate(lastDownloadedAt),
      'nextDeliveryAt': Timestamp.fromDate(nextDeliveryAt),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    };
  }
}

class FreemiumLimits {
  static const int maxFreeActiveSerials = 3;
  static const int maxFreeActiveClubs =
      2; // Combined hosted + joined active clubs
}
