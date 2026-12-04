import 'package:cloud_firestore/cloud_firestore.dart';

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
    required this.wordCount,
  });

  factory SerialIssueModel.fromMap(String bookId, Map<String, dynamic> map) {
    return SerialIssueModel(
      bookId: bookId,
      issueNumber: (map['issueNumber'] as num?)?.toInt() ?? 1,
      title: (map['title'] as String?) ?? 'Issue',
      content: (map['content'] as String?) ?? '',
      wordCount: (map['wordCount'] as num?)?.toInt() ?? 0,
    );
  }

  factory SerialIssueModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    return SerialIssueModel.fromMap(doc.id, data ?? {});
  }

  Map<String, dynamic> toMap() {
    return {
      'bookId': bookId,
      'issueNumber': issueNumber,
      'title': title,
      'content': content,
      'wordCount': wordCount,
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
      lastDownloadedAt:
          lastTs is Timestamp ? lastTs.toDate() : DateTime.now(),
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