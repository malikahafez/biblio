import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:tflite_flutter/tflite_flutter.dart';

class SpoilerDetectionService {
  Interpreter? _interpreter;
  Map _vocab = const {};
  int _maxLen = 128;
  bool _isLoaded = false;

  // Optional fallback Flask + Ngrok URL (leave empty to use local TFLite only)
  final String? fallbackApiUrl;

  SpoilerDetectionService({this.fallbackApiUrl});

  Future initialize() async {
    if (_isLoaded) return;
    try {
      final rawVocabJson = await rootBundle.loadString('assets/ml/vocab.json');
      final decoded = jsonDecode(rawVocabJson) as Map;
      _maxLen = (decoded['max_len'] as num?)?.toInt() ?? 128;
      final rawMap = (decoded['vocab'] as Map?) ?? const {};
      _vocab = rawMap.map(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()),
      );

      _interpreter = await Interpreter.fromAsset(
        'assets/ml/spoiler_model.tflite',
      );
      _isLoaded = true;
    } catch (_) {
      _isLoaded = false;
    }
  }

  List _encodeText(String text) {
    final matches = RegExp(r"[a-z0-9']+").allMatches(text.toLowerCase());
    final ids = List.filled(_maxLen, 0);
    int i = 0;
    for (final m in matches) {
      if (i >= _maxLen) break;
      final token = m.group(0) ?? '';
      final tokenId = (_vocab[token] as int?) ?? 1; // 1 = OOV
      ids[i] = tokenId;
      i++;
    }
    return ids;
  }

  Future<double> predictSpoilerProbability(String text) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return 0.0;

    if (!_isLoaded) {
      await initialize();
    }

    if (_isLoaded && _interpreter != null) {
      try {
        final encodedRow = _encodeText(cleaned);
        final input = [encodedRow];
        final output = [
          [0.0],
        ];
        _interpreter!.run(input, output);
        final prob = (output[0][0] as num).toDouble().clamp(0.0, 1.0);
        return prob;
      } catch (_) {
        // Fall through to HTTP API if TFLite inference fails
      }
    }

    if (fallbackApiUrl != null && fallbackApiUrl!.trim().isNotEmpty) {
      try {
        final uri = Uri.parse(
          fallbackApiUrl!.endsWith('/predict')
              ? fallbackApiUrl!
              : '${fallbackApiUrl!}/predict',
        );
        final res = await http.post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'text': cleaned}),
        );
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body) as Map;
          return ((body['probability'] as num?) ?? 0.0)
              .toDouble()
              .clamp(0.0, 1.0);
        }
      } catch (_) {
        // Ignore network failure and return 0.0
      }
    }

    return 0.0;
  }

  Future<bool> isSpoiler(String text, {double threshold = 0.55}) async {
    final prob = await predictSpoilerProbability(text);
    return prob >= threshold;
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isLoaded = false;
  }
}