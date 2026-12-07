import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:tflite_flutter/tflite_flutter.dart';

class SpoilerDetectionService {
  Uint8List? _modelBytes;
  Map _vocab = const {};
  int _maxLen = 128;
  bool _isLoaded = false;
  bool _initFailed = false;

  final String? fallbackApiUrl;

  SpoilerDetectionService({this.fallbackApiUrl});

  Future initialize() async {
    if (_isLoaded || _initFailed) return;
    try {
      final rawVocabJson = await rootBundle.loadString('assets/ml/vocab.json');
      final decoded = jsonDecode(rawVocabJson) as Map;
      _maxLen = (decoded['max_len'] as num?)?.toInt() ?? 128;
      final rawMap = (decoded['vocab'] as Map?) ?? const {};
      _vocab = rawMap.map(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()),
      );

      final byteData = await rootBundle.load('assets/ml/spoiler_model.tflite');
      _modelBytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      _isLoaded = true;
    } catch (_) {
      _initFailed = true;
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
      final tokenId = (_vocab[token] as int?) ?? 1;
      ids[i] = tokenId;
      i++;
    }
    return ids;
  }

  /// Runs TFLite inference on a separate background isolate so the UI never freezes.
  static double _runTfliteInIsolate(Map payload) {
    final modelBytes = payload['modelBytes'] as Uint8List;
    final encodedRow = payload['encodedRow'] as List;

    Interpreter? interpreter;
    try {
      final options = InterpreterOptions()..threads = 2;
      interpreter = Interpreter.fromBuffer(modelBytes, options: options);
      final input = [encodedRow];
      final output = [
        [0.0],
      ];
      interpreter.run(input, output);
      return (output[0][0] as num).toDouble().clamp(0.0, 1.0);
    } catch (_) {
      return -1.0;
    } finally {
      interpreter?.close();
    }
  }

  Future<double> predictSpoilerProbability(String text) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return 0.0;

    if (!_isLoaded && !_initFailed) {
      await initialize();
    }

    if (_isLoaded && _modelBytes != null) {
      final encodedRow = _encodeText(cleaned);
      final prob = await compute(_runTfliteInIsolate, {
        'modelBytes': _modelBytes!,
        'encodedRow': encodedRow,
      });
      if (prob >= 0.0) {
        return prob;
      }
    }

    if (fallbackApiUrl != null && fallbackApiUrl!.trim().isNotEmpty) {
      try {
        final uri = Uri.parse(
          fallbackApiUrl!.endsWith('/predict')
              ? fallbackApiUrl!
              : '${fallbackApiUrl!}/predict',
        );
        final res = await http
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'text': cleaned}),
            )
            .timeout(const Duration(seconds: 3));
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body) as Map;
          return ((body['probability'] as num?) ?? 0.0)
              .toDouble()
              .clamp(0.0, 1.0);
        }
      } catch (_) {
        // Ignore network/timeout failure
      }
    }

    return 0.0;
  }

  Future<bool> isSpoiler(String text, {double threshold = 0.55}) async {
    try {
      final prob = await predictSpoilerProbability(text)
          .timeout(const Duration(seconds: 3), onTimeout: () => 0.0);
      return prob >= threshold;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _modelBytes = null;
    _isLoaded = false;
  }
}