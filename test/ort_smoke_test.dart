// Phase 0 smoke test: proves the onnxruntime Flutter plugin loads and runs
// the tiny-voca model with the exact input contract the app will use
// (int64 tokens/stress, float32 voice/speed/pitch).
//
// Runs on the host (Linux) via: flutter test test/ort_smoke_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:onnxruntime/onnxruntime.dart';

List<T> _flatten<T>(dynamic nested) {
  final out = <T>[];
  void rec(dynamic x) {
    if (x is List) {
      for (final e in x) {
        rec(e);
      }
    } else {
      out.add(x as T);
    }
  }

  rec(nested);
  return out;
}

void main() {
  test('tiny-voca ONNX: phonemes in, waveform out', () async {
    // Runs only on a dev checkout that carries the raw model tree and has a
    // resolvable libonnxruntime for the host; skips cleanly on devices.
    final modelFile = File('models/raw/tiny-voca/onnx/model.onnx');
    final vectorsFile = File('models/reference/test_vectors.json');
    if (!modelFile.existsSync() || !vectorsFile.existsSync()) {
      // ignore: avoid_print
      print('skipped: dev model tree not present (host-only smoke test)');
      return;
    }

    OrtEnv.instance.init();

    final vectors = jsonDecode(
            File('models/reference/test_vectors.json').readAsStringSync())
        as List;
    final v = vectors.first; // "Hello Samir, how are you?"
    final ids = Int64List.fromList((v['ids'] as List).cast<int>());
    final stress = Int64List.fromList((v['stress'] as List).cast<int>());

    final session = OrtSession.fromFile(
        File('models/raw/tiny-voca/onnx/model.onnx'), OrtSessionOptions());

    final tokens =
        OrtValueTensor.createTensorWithDataList(ids, [1, ids.length]);
    final stressT =
        OrtValueTensor.createTensorWithDataList(stress, [1, stress.length]);
    final voice = OrtValueTensor.createTensorWithDataList(
        Int64List.fromList([0]), [1]); // 0 = F2
    final speed = OrtValueTensor.createTensorWithDataList(
        Float32List.fromList([1.0]), [1]);
    final pitchShift = OrtValueTensor.createTensorWithDataList(
        Float32List.fromList([0.0]), [1]);
    final pitchRange = OrtValueTensor.createTensorWithDataList(
        Float32List.fromList([1.0]), [1]);

    final outputs = session.run(OrtRunOptions(), {
      'tokens': tokens,
      'stress': stressT,
      'voice': voice,
      'speed': speed,
      'pitch_shift': pitchShift,
      'pitch_range': pitchRange,
    });

    expect(outputs.length, 2, reason: 'audio + durations outputs');
    final names = session.outputNames;
    final audioVal = outputs[names.indexOf('audio')]!;
    final durVal = outputs[names.indexOf('durations')]!;

    final audio = _flatten<double>(audioVal.value);
    final durations = _flatten<int>(durVal.value);

    expect(durations.length, ids.length);
    final expectedSamples = durations.fold(0, (a, b) => a + b) * 256;
    expect(audio.length, expectedSamples,
        reason: 'samples == sum(durations) * 256');
    final peak =
        audio.fold(0.0, (m, x) => x.abs() > m ? x.abs() : m);
    expect(peak, greaterThan(0.05), reason: 'audio should not be silent');

    for (final o in outputs) {
      o?.release();
    }
    tokens.release();
    stressT.release();
    voice.release();
    speed.release();
    pitchShift.release();
    pitchRange.release();

    // ignore: avoid_print
    print('SMOKE OK: ${(audio.length / 24000).toStringAsFixed(2)}s audio, '
        'peak ${peak.toStringAsFixed(3)}, ${ids.length} phonemes');
    OrtEnv.instance.release();
  });
}
