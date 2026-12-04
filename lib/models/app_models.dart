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

class SerialProgressModel {
  final String bookId;
  final String userId;
  final String status; // 'subscribed' | 'paused' | 'completed'
  final int currentIssue;
  final double progress; // 0.0 to 1.0
  final bool isPaused;
  final DateTime updatedAt;

  const SerialProgressModel({
    required this.bookId,
    required this.userId,
    required this.status,
    required this.currentIssue,
    required this.progress,
    this.isPaused = false,
    required this.updatedAt,
  });

  factory SerialProgressModel.fromMap(String bookId, Map<String, dynamic> map) {
    final ts = map['updatedAt'];
    return SerialProgressModel(
      bookId: bookId,
      userId: (map['userId'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'subscribed',
      currentIssue: (map['currentIssue'] as num?)?.toInt() ?? 1,
      progress: ((map['progress'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      isPaused: (map['isPaused'] as bool?) ?? false,
      updatedAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'status': status,
      'currentIssue': currentIssue,
      'progress': progress.clamp(0.0, 1.0),
      'isPaused': isPaused,
      'updatedAt': Timestamp.fromDate(updatedAt),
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
    this.inviteCode,
    required this.memberIds,
    required this.createdAt,
  });

  factory BookClubModel.fromMap(String id, Map<String, dynamic> map) {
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
      inviteCode: map['inviteCode'] as String?,
      memberIds: List<String>.from((map['memberIds'] as List?) ?? const []),
      createdAt: createdTs is Timestamp ? createdTs.toDate() : DateTime.now(),
    );
  }

  factory BookClubModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    return BookClubModel.fromMap(doc.id, data ?? <String, dynamic>{});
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
    this.commentCount = 0,
    required this.createdAt,
  });

  factory DiscussionPostModel.fromMap(String id, Map<String, dynamic> map) {
    final ts = map['createdAt'];
    final rawReactions = (map['reactions'] as Map?) ?? const {};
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
      'commentCount': commentCount,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
