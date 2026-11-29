// Host test: the real int8 tiny-voca model runs from Dart and returns audio
// plus per-token durations for both on-device voices. Skips on a clean
// checkout where the loose model tree is absent.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ebooks/features/audio/tiny_voca/synthesis.dart';
import 'package:ebooks/features/audio/tiny_voca/tiny_voca_engine.dart';

void main() {
  test('int8 tiny-voca synthesizes both voices', () async {
    final File model = File('models/raw/tiny-voca/onnx/model.onnx');
    final File vectors = File('models/reference/test_vectors.json');
    if (!model.existsSync() || !vectors.existsSync()) {
      // ignore: avoid_print
      print('skipped: dev model tree not present');
      return;
    }
    final List<dynamic> v = jsonDecode(vectors.readAsStringSync()) as List<dynamic>;
    final Map<String, dynamic> first = v.first as Map<String, dynamic>;

    final TinyVocaEngine engine = TinyVocaEngine(modelFile: model);
    try {
      for (final TinyVocaVoice voice in TinyVocaVoice.values) {
        final SynthesisResult result = await engine.synthesize(
          PhonemeInput(
            ids: (first['ids'] as List).cast<int>(),
            stress: (first['stress'] as List).cast<int>(),
          ),
          voice: voice,
        );
        expect(result.audio.isNotEmpty, isTrue);
        expect(result.durations.length, (first['ids'] as List).length);
        expect(
          result.audio.length,
          result.durations.fold<int>(0, (a, b) => a + b) * result.hop,
        );
        double peak = 0;
        for (final double s in result.audio) {
          if (s.abs() > peak) peak = s.abs();
        }
        // ignore: avoid_print
        print('${voice.label}: ${(result.audio.length / 24000).toStringAsFixed(2)}s, '
            'peak ${peak.toStringAsFixed(3)}');
        expect(peak, greaterThan(0.01));
      }
    } finally {
      engine.dispose();
    }
  });
}
