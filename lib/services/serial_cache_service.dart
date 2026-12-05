import 'package:hive_flutter/hive_flutter.dart';
// import '../models/serial_issue_model.dart';
import '../models/app_models.dart';

class SerialCacheService {
  static const String boxName = 'serialIssuesCacheBox';

  Box get _box => Hive.box(boxName);

  String _issueKey(String bookId, int issueNumber) =>
      'serial_${bookId}_issue_$issueNumber';

  /// Saves a downloaded issue to local device cache for offline reading.
  Future<void> cacheDownloadedIssue(SerialIssueModel issue) async {
    await _box.put(_issueKey(issue.bookId, issue.issueNumber), issue.toMap());
  }

  /// Checks whether a specific issue has been downloaded and exists in local cache.
  bool isIssueDownloaded(String bookId, int issueNumber) {
    return _box.containsKey(_issueKey(bookId, issueNumber));
  }

  /// Returns the cached issue if downloaded, or null if not available offline.
  SerialIssueModel? getCachedIssue(String bookId, int issueNumber) {
    final raw = _box.get(_issueKey(bookId, issueNumber));
    if (raw is Map) {
      final typedMap = Map<String, dynamic>.from(raw);
      return SerialIssueModel.fromMap(bookId, typedMap);
    }
    return null;
  }

  /// Returns all downloaded issue numbers for a given serial in ascending order.
  List getDownloadedIssueNumbers(String bookId) {
    final prefix = 'serial_${bookId}_issue_';
    final numbers = [];
    for (final key in _box.keys) {
      final keyStr = key.toString();
      if (keyStr.startsWith(prefix)) {
        final numPart = int.tryParse(keyStr.substring(prefix.length));
        if (numPart != null) {
          numbers.add(numPart);
        }
      }
    }
    numbers.sort();
    return numbers;
  }

  /// Removes every cached issue belonging to a deleted/unsubscribed serial.
  Future<void> removeSerialFromCache(String bookId) async {
    final prefix = 'serial_${bookId}_issue_';
    final keysToDelete = _box.keys
        .where((k) => k.toString().startsWith(prefix))
        .toList();
    if (keysToDelete.isNotEmpty) {
      await _box.deleteAll(keysToDelete);
    }
  }
}