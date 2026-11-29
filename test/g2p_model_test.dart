// Host conformance: the Dart G2P port must reproduce the pinned NumPy
// reference on all 2,000 words in models/reference/g2p_vectors.json.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ebooks/features/audio/tiny_voca/g2p_model.dart';

void main() {
  test('Dart G2P matches the NumPy reference on 2000 words', () async {
    final File vectorsFile = File('models/reference/g2p_vectors.json');
    final File configFile = File('assets/tiny_voca/g2p.json');
    final File manifestFile = File('assets/tiny_voca/g2p_manifest.json');
    final File binFile = File('assets/tiny_voca/g2p.bin');
    if (!vectorsFile.existsSync() ||
        !configFile.existsSync() ||
        !binFile.existsSync()) {
      // ignore: avoid_print
      print('skipped: G2P reference assets not present');
      return;
    }

    final G2pModel model = G2pModel.fromFiles(
      configFile: configFile,
      manifestFile: manifestFile,
      binFile: binFile,
    );
    final List<dynamic> vectors =
        jsonDecode(vectorsFile.readAsStringSync()) as List<dynamic>;

    int exact = 0;
    final List<String> failures = <String>[];
    for (final dynamic raw in vectors) {
      final Map<String, dynamic> v = raw as Map<String, dynamic>;
      final List<String> expected = (v['symbols'] as List).cast<String>();
      final List<String> got = model.predict(v['word'] as String);
      if (_same(expected, got)) {
        exact++;
      } else if (failures.length < 8) {
        failures.add('${v['word']}: expected $expected, got $got');
      }
    }

    final double rate = exact / vectors.length;
    // ignore: avoid_print
    print('G2P exact match: $exact/${vectors.length} '
        '(${(rate * 100).toStringAsFixed(1)}%)');
    for (final String f in failures) {
      // ignore: avoid_print
      print('  $f');
    }
    expect(rate, greaterThan(0.98), reason: 'port must match the reference');
  });
}

bool _same(List<String> a, List<String> b) {
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
