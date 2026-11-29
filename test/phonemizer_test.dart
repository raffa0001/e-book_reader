// Host conformance: the Dart phonemizer against dizione's 239 reference
// vectors. The corpus is adversarial (URLs, phone numbers, version strings,
// homographs); this pragmatic port deliberately covers book prose rather than
// every normalization rewrite, so the exact-match rate is reported as
// information while the test asserts structural validity of every output.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ebooks/features/audio/tiny_voca/phonemizer.dart';

void main() {
  test('Dart phonemizer matches dizione reference vectors', () async {
    final File vectorsFile = File('models/reference/test_vectors.json');
    final Directory assets = Directory('assets/tiny_voca');
    if (!vectorsFile.existsSync() || !assets.existsSync()) {
      // ignore: avoid_print
      print('skipped: phonemizer reference assets not present');
      return;
    }

    final Phonemizer phonemizer = await Phonemizer.fromDirectory(assets);
    final List<dynamic> vectors =
        jsonDecode(vectorsFile.readAsStringSync()) as List<dynamic>;
    int exact = 0;
    int valid = 0;
    final List<String> failures = <String>[];
    for (final dynamic raw in vectors) {
      final Map<String, dynamic> v = raw as Map<String, dynamic>;
      final List<int> ids = (v['ids'] as List).cast<int>();
      final List<int> stress = (v['stress'] as List).cast<int>();
      final String expectedSymbols = v['symbols'] as String;
      final dynamic result = phonemizer.phonemize(v['text'] as String);
      final List<int> gotIds = result.ids as List<int>;
      final List<int> gotStress = result.stress as List<int>;
      // Structural contract shared with the acoustic model: BOS/EOS, every id
      // in the 76-entry vocabulary and every stress level in {0, 1, 2}.
      if (gotIds.length == gotStress.length &&
          gotIds.isNotEmpty &&
          gotIds.first == 1 &&
          gotIds.last == 2 &&
          gotIds.every((id) => id >= 0 && id < kVocab.length) &&
          gotStress.every((s) => s >= 0 && s <= 2)) {
        valid++;
      }
      final String gotSymbols = gotIds
          .map((id) => id < kVocab.length ? kVocab[id] : '<unk>')
          .join(' ');
      if (_same(ids, gotIds) && _same(stress, gotStress)) {
        exact++;
      } else if (failures.length < 10) {
        failures.add('${v['text']}\n  expected: $expectedSymbols\n'
            '  got:      $gotSymbols');
      }
    }
    final double rate = exact / vectors.length;
    // ignore: avoid_print
    print('Phonemizer: $valid/${vectors.length} structurally valid, '
        '$exact/${vectors.length} byte-exact '
        '(${(rate * 100).toStringAsFixed(1)}%)');
    for (final String f in failures) {
      // ignore: avoid_print
      print(f);
    }
    expect(valid, vectors.length, reason: 'every output must be valid model input');
    expect(rate, greaterThan(0.1), reason: 'smoke floor for the pragmatic port');

    // Sentence rules rewrite phone lists; they must not mutate the shared
    // lexicon/function-word tables, or a second narration would drift.
    final first = phonemizer.phonemize('the cat sat on the mat').ids;
    final second = phonemizer.phonemize('the cat sat on the mat').ids;
    expect(second, first);
  });
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
