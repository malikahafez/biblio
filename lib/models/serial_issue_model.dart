// import 'package:cloud_firestore/cloud_firestore.dart';

// class SerialIssueModel {
//   final String bookId;
//   final int issueNumber;
//   final String title;
//   final String content;
//   final int wordCount;

//   const SerialIssueModel({
//     required this.bookId,
//     required this.issueNumber,
//     required this.title,
//     required this.content,
//     required this.wordCount,
//   });

//   factory SerialIssueModel.fromMap(String bookId, Map<String, dynamic> map) {
//     return SerialIssueModel(
//       bookId: bookId,
//       issueNumber: (map['issueNumber'] as num?)?.toInt() ?? 1,
//       title: (map['title'] as String?) ?? 'Issue',
//       content: (map['content'] as String?) ?? '',
//       wordCount: (map['wordCount'] as num?)?.toInt() ?? 0,
//     );
//   }

//   factory SerialIssueModel.fromSnapshot(DocumentSnapshot doc) {
//     final data = doc.data() as Map<String, dynamic>?;
//     return SerialIssueModel.fromMap(doc.id, data ?? {});
//   }

//   Map<String, dynamic> toMap() {
//     return {
//       'bookId': bookId,
//       'issueNumber': issueNumber,
//       'title': title,
//       'content': content,
//       'wordCount': wordCount,
//     };
//   }
// }

