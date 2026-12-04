import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class GutendexBookDto {
  final int gutendexId;
  final String title;
  final String author;
  final int releaseYear;
  final String summary;
  final String? coverUrl;
  final String? plainTextUrl;
  final List genres;

  const GutendexBookDto({
    required this.gutendexId,
    required this.title,
    required this.author,
    required this.releaseYear,
    required this.summary,
    this.coverUrl,
    this.plainTextUrl,
    required this.genres,
  });

  factory GutendexBookDto.fromJson(Map json) {
    final authorsList = (json['authors'] as List?) ?? const [];
    String authorName = 'Unknown Author';
    int birthYear = 0;

    if (authorsList.isNotEmpty) {
      final firstAuthor = authorsList.first as Map;
      final rawName = (firstAuthor['name'] as String?) ?? 'Unknown Author';
      if (rawName.contains(',')) {
        final parts = rawName.split(',');
        authorName = '${parts[1].trim()} ${parts[0].trim()}';
      } else {
        authorName = rawName;
      }
      birthYear = (firstAuthor['birth_year'] as num?)?.toInt() ?? 0;
    }

    final formats = (json['formats'] as Map?) ?? const {};
    String? textUrl = formats['text/plain; charset=utf-8'] as String?;
    textUrl ??= formats['text/plain; charset=us-ascii'] as String?;
    textUrl ??= formats['text/plain'] as String?;

    final coverUrl = formats['image/jpeg'] as String?;

    final rawSubjects = (json['subjects'] as List?) ?? const [];
    final cleanedGenres = rawSubjects
        .map((s) => s.toString().split('--').first.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .take(4)
        .toList();

    final summariesList = (json['summaries'] as List?) ?? const [];
    final summaryText = summariesList.isNotEmpty
        ? summariesList.first.toString()
        : 'A serialized public-domain edition from Project Gutenberg.';

    return GutendexBookDto(
      gutendexId: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] as String?) ?? 'Untitled',
      author: authorName,
      releaseYear: birthYear > 0 ? birthYear + 30 : 1900,
      summary: summaryText,
      coverUrl: coverUrl,
      plainTextUrl: textUrl,
      genres: cleanedGenres,
    );
  }
}

class GutendexService {
  GutendexService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _baseUrl = 'https://gutendex.com/books/';
  static const Map<String, String> _headers = {
    'User-Agent': 'BiblioApp/1.0 (Flutter)',
    'Accept': 'application/json',
  };

  Future fetchBooks({
    String? searchQuery,
    String? topic,
    List? bookIds,
    int page = 1,
  }) async {
    final queryParams = {
      'page': page.toString(),
    };

    if (bookIds != null && bookIds.isNotEmpty) {
      // Fast primary-key lookup on Gutendex
      queryParams['ids'] = bookIds.join(',');
    } else {
      queryParams['languages'] = 'en';
      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        queryParams['search'] = searchQuery.trim();
      }
      if (topic != null && topic.trim().isNotEmpty) {
        queryParams['topic'] = topic.trim();
      }
    }

    final uri = Uri.parse(_baseUrl).replace(queryParameters: queryParams);

    Object? lastError;
    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        debugPrint('[GutendexService] Attempt $attempt -> GET $uri');
        final response = await _client
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 20));

        debugPrint(
          '[GutendexService] Response HTTP ${response.statusCode} '
          '(${response.bodyBytes.length} bytes)',
        );

        if (response.statusCode != 200) {
          throw Exception('Gutendex API error: HTTP ${response.statusCode}');
        }

        final decoded = jsonDecode(response.body) as Map;
        final results = (decoded['results'] as List?) ?? const [];

        return results
            .map((item) => GutendexBookDto.fromJson(item as Map))
            .where((dto) =>
                dto.plainTextUrl != null && dto.plainTextUrl!.isNotEmpty)
            .toList();
      } catch (e) {
        lastError = e;
        debugPrint('[GutendexService] Attempt $attempt failed: $e');
        if (attempt < 2) {
          await Future.delayed(const Duration(seconds: 2));
        }
      }
    }

    throw Exception('Gutendex fetch failed after retries: $lastError');
  }

  Future downloadPlainText(String url) async {
    debugPrint('[GutendexService] Downloading text -> $url');
    final response = await _client
        .get(Uri.parse(url), headers: {'User-Agent': 'BiblioApp/1.0 (Flutter)'})
        .timeout(const Duration(seconds: 30));

    if (response.statusCode != 200) {
      throw Exception('Failed to download book text: HTTP ${response.statusCode}');
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }
}