// import '../models/serial_issue_model.dart';
import '../models/app_models.dart';

class SerialSplitterService {
  const SerialSplitterService();

  /// Removes Project Gutenberg header and footer boilerplate.
  String stripGutenbergBoilerplate(String rawText) {
    String text = rawText.replaceAll('\r\n', '\n');

    final startMarker = RegExp(
      r'\*\*\*\s*START OF (THE|THIS) PROJECT GUTENBERG EBOOK.*?\*\*\*',
      caseSensitive: false,
    );
    final startMatch = startMarker.firstMatch(text);
    if (startMatch != null) {
      text = text.substring(startMatch.end);
    }

    final endMarker = RegExp(
      r'\*\*\*\s*END OF (THE|THIS) PROJECT GUTENBERG EBOOK.*',
      caseSensitive: false,
    );
    final endMatch = endMarker.firstMatch(text);
    if (endMatch != null) {
      text = text.substring(0, endMatch.start);
    }

    return text.trim();
  }

  /// Splits cleaned book text into readable serial issues (~targetWordsPerIssue words each)
  /// breaking only on paragraph boundaries.
  List splitIntoIssues({
    required String bookId,
    required String rawText,
    int targetWordsPerIssue = 2200,
    int maxIssues = 40,
  }) {
    final cleaned = stripGutenbergBoilerplate(rawText);
    final paragraphs = cleaned
        .split(RegExp(r'\n\s*\n'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    if (paragraphs.isEmpty) {
      return [
        SerialIssueModel(
          bookId: bookId,
          issueNumber: 1,
          title: 'Issue 1',
          content: cleaned,
          wordCount: _countWords(cleaned),
        ),
      ];
    }

    final totalWords = _countWords(cleaned);
    final estimatedIssues = (totalWords / targetWordsPerIssue).ceil().clamp(1, maxIssues);
    final adjustedWordsPerIssue = (totalWords / estimatedIssues).ceil();

    final issues = [];
    final buffer = StringBuffer();
    int currentWords = 0;
    int issueNumber = 1;

    for (final para in paragraphs) {
      final paraWords = _countWords(para);
      if (currentWords > 0 &&
          currentWords + paraWords > adjustedWordsPerIssue &&
          issueNumber < maxIssues) {
        final contentStr = buffer.toString().trim();
        issues.add(
          SerialIssueModel(
            bookId: bookId,
            issueNumber: issueNumber,
            title: _extractIssueTitle(contentStr, issueNumber),
            content: contentStr,
            wordCount: currentWords,
          ),
        );
        issueNumber++;
        buffer.clear();
        currentWords = 0;
      }

      if (buffer.isNotEmpty) {
        buffer.writeln();
        buffer.writeln();
      }
      buffer.write(para);
      currentWords += paraWords;
    }

    if (buffer.isNotEmpty) {
      final contentStr = buffer.toString().trim();
      issues.add(
        SerialIssueModel(
          bookId: bookId,
          issueNumber: issueNumber,
          title: _extractIssueTitle(contentStr, issueNumber),
          content: contentStr,
          wordCount: currentWords,
        ),
      );
    }

    return issues;
  }

  String _extractIssueTitle(String issueContent, int issueNumber) {
    final firstLine = issueContent.split('\n').first.trim();
    if (firstLine.length >= 4 &&
        firstLine.length <= 60 &&
        RegExp(r'^(chapter|book|part|letter|act|scene|stave)\b',
                caseSensitive: false)
            .hasMatch(firstLine)) {
      return 'Issue $issueNumber — $firstLine';
    }
    return 'Issue $issueNumber';
  }

  int _countWords(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }
}