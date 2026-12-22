import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Contents of the three G2P asset files.
typedef G2pBytes = ({ByteData config, ByteData manifest, ByteData weights});

/// Faithful Dart port of dizione's `g2p.py` unknown-word model.
///
/// IMPORTANT: the GRU here is the reference NumPy Cho blend from
/// `g2p.py:38-50`, *not* torch's GRUCell (which blends gates differently and
/// changes almost every prediction). The weights are the exported `g2p.npz`
/// arrays flattened into `g2p.bin` by `tools/export_assets.py`.
class G2pModel {
  G2pModel._({
    required this.letters,
    required this.symbols,
    required this.width,
    required this.hidden,
    required this.slots,
    required this.layers,
    required Map<String, _Array> weightMap,
  }) : _weights = weightMap;

  final Map<String, int> letters;
  final List<String> symbols;
  final int width;
  final int hidden;
  final int slots;
  final int layers;
  final Map<String, _Array> _weights;

  /// Loads the assets bundled in the APK.
  static Future<G2pModel> load() async => fromBytes(await loadBytes());

  /// The raw bundled files, for parsing off the UI isolate.
  static Future<G2pBytes> loadBytes() async {
    final ByteData config = await rootBundle.load('assets/tiny_voca/g2p.json');
    final ByteData manifest = await rootBundle.load(
      'assets/tiny_voca/g2p_manifest.json',
    );
    final ByteData bytes = await rootBundle.load('assets/tiny_voca/g2p.bin');
    return (config: config, manifest: manifest, weights: bytes);
  }

  static G2pModel fromBytes(G2pBytes raw) =>
      _fromBytes(raw.config, raw.manifest, raw.weights);

  /// Loads from loose files (host conformance test / dev checkout).
  static G2pModel fromFiles({
    required File configFile,
    required File manifestFile,
    required File binFile,
  }) {
    return _fromBytes(
      ByteData.view(Uint8List.fromList(configFile.readAsBytesSync()).buffer),
      ByteData.view(Uint8List.fromList(manifestFile.readAsBytesSync()).buffer),
      ByteData.view(Uint8List.fromList(binFile.readAsBytesSync()).buffer),
    );
  }

  static G2pModel _fromBytes(
    ByteData config,
    ByteData manifest,
    ByteData bytes,
  ) {
    final Map<String, dynamic> settings = jsonDecode(
      utf8.decode(
        config.buffer.asUint8List(config.offsetInBytes, config.lengthInBytes),
      ),
    ) as Map<String, dynamic>;
    final Map<String, dynamic> index = jsonDecode(
      utf8.decode(
        manifest.buffer.asUint8List(
          manifest.offsetInBytes,
          manifest.lengthInBytes,
        ),
      ),
    ) as Map<String, dynamic>;
    final Float32List data = Float32List.view(
      bytes.buffer,
      bytes.offsetInBytes,
      bytes.lengthInBytes ~/ 4,
    );
    final Map<String, _Array> weights = <String, _Array>{};
    for (final MapEntry<String, dynamic> entry in index.entries) {
      final Map<String, dynamic> m = entry.value as Map<String, dynamic>;
      weights[entry.key] = _Array(
        data,
        (m['offset'] as int),
        (m['shape'] as List).cast<int>(),
      );
    }
    final String alphabet = settings['letters'] as String;
    return G2pModel._(
      letters: <String, int>{
        for (int i = 0; i < alphabet.length; i++) alphabet[i]: i + 1,
      },
      symbols: (settings['symbols'] as List).cast<String>(),
      width: settings['width'] as int,
      hidden: settings['hidden'] as int,
      slots: settings['slots'] as int,
      layers: settings['layers'] as int,
      weightMap: weights,
    );
  }

  /// `g2p.py:63-66`: NFKD-fold, keep known letters, strip apostrophes.
  String spellable(String word) {
    final String lower = word.toLowerCase();
    final StringBuffer out = StringBuffer();
    for (final int rune in lower.runes) {
      // The pinned vocabulary is ASCII; the export's letter table is too.
      // Decomposing accented Latin letters covers ordinary book text.
      final String ch = _decompose(rune);
      if (ch.length == 1 && letters.containsKey(ch)) {
        out.write(ch);
      }
    }
    final String plain = out.toString();
    return plain.replaceAll(RegExp(r"^'+|'+$"), '');
  }

  static String _decompose(int rune) {
    // Minimal NFKD for Latin-1 letters that appear in English text.
    const Map<int, String> folded = <int, String>{
      0xE0: 'a',
      0xE1: 'a',
      0xE2: 'a',
      0xE3: 'a',
      0xE4: 'a',
      0xE5: 'a',
      0xE7: 'c',
      0xE8: 'e',
      0xE9: 'e',
      0xEA: 'e',
      0xEB: 'e',
      0xEC: 'i',
      0xED: 'i',
      0xEE: 'i',
      0xEF: 'i',
      0xF1: 'n',
      0xF2: 'o',
      0xF3: 'o',
      0xF4: 'o',
      0xF5: 'o',
      0xF6: 'o',
      0xF9: 'u',
      0xFA: 'u',
      0xFB: 'u',
      0xFC: 'u',
      0xFF: 'y',
      0xFD: 'y',
    };
    return folded[rune] ?? String.fromCharCode(rune);
  }

  /// `g2p.py:85-95`: greedy CTC decode -> CMUdict symbols with stress.
  List<String> predict(String word) {
    final String plain = spellable(word);
    if (plain.isEmpty) {
      return <String>[];
    }
    final Float32List logp = logProbabilities(plain);
    final List<String> out = <String>[];
    int previous = 0;
    for (int f = 0; f < plain.length * 2; f++) {
      int label = 0;
      double best = double.negativeInfinity;
      for (int l = 0; l < symbols.length; l++) {
        final double v = logp[f * symbols.length + l];
        if (v > best) {
          best = v;
          label = l;
        }
      }
      if (label != 0 && label != previous) {
        out.add(symbols[label - 1]);
      }
      previous = label;
    }
    return out;
  }

  /// `g2p.py:68-83`: embed + slots -> 2 x bidirectional GRU -> log-softmax.
  Float32List logProbabilities(String word) {
    final int t = word.length;
    final int size = hidden;
    final _Array embed = _weights['embed__weight']!;
    final _Array slot = _weights['slot']!;
    Float32List x = Float32List(t * slots * width);
    for (int i = 0; i < t; i++) {
      final int id = letters[word[i]]!;
      for (int s = 0; s < slots; s++) {
        final int dest = (i * slots + s) * width;
        for (int d = 0; d < width; d++) {
          x[dest + d] = embed.at2(id, d, width) + slot.at2(s, d, width);
        }
      }
    }

    int inputSize = width;
    for (int layer = 0; layer < layers; layer++) {
      final String base = 'gru__';
      final int frames = t * slots;
      final Float32List forward = _gru(
        x,
        frames,
        inputSize,
        _weights['${base}weight_ih_l$layer']!,
        _weights['${base}weight_hh_l$layer']!,
        _weights['${base}bias_ih_l$layer']!,
        _weights['${base}bias_hh_l$layer']!,
        false,
      );
      final Float32List backward = _gru(
        x,
        frames,
        inputSize,
        _weights['${base}weight_ih_l${layer}_reverse']!,
        _weights['${base}weight_hh_l${layer}_reverse']!,
        _weights['${base}bias_ih_l${layer}_reverse']!,
        _weights['${base}bias_hh_l${layer}_reverse']!,
        true,
      );
      final Float32List both = Float32List(frames * size * 2);
      for (int i = 0; i < frames; i++) {
        for (int j = 0; j < size; j++) {
          both[i * size * 2 + j] = forward[i * size + j];
          both[i * size * 2 + size + j] = backward[i * size + j];
        }
      }
      x = both;
      inputSize = size * 2;
    }

    final _Array outWeight = _weights['out__weight']!;
    final _Array outBias = _weights['out__bias']!;
    final int labels = symbols.length;
    final Float32List logits = Float32List(t * slots * labels);
    for (int f = 0; f < t * slots; f++) {
      double maxValue = double.negativeInfinity;
      for (int l = 0; l < labels; l++) {
        double sum = outBias.at(l);
        for (int k = 0; k < inputSize; k++) {
          sum += x[f * inputSize + k] * outWeight.at2(l, k, inputSize);
        }
        logits[f * labels + l] = sum;
        if (sum > maxValue) {
          maxValue = sum;
        }
      }
      double total = 0;
      for (int l = 0; l < labels; l++) {
        logits[f * labels + l] = logits[f * labels + l] - maxValue;
        total += math.exp(logits[f * labels + l]);
      }
      final double logTotal = math.log(total);
      for (int l = 0; l < labels; l++) {
        logits[f * labels + l] = logits[f * labels + l] - logTotal;
      }
    }
    return logits;
  }

  /// Reference `_gru` in g2p.py:38-50, using Cho's
  /// `state = (1 - update) * candidate + update * state` blend.
  Float32List _gru(
    Float32List x,
    int frames,
    int inputSize,
    _Array wih,
    _Array whh,
    _Array bih,
    _Array bhh,
    bool reverse,
  ) {
    final int size = hidden;
    final Float32List inputs = Float32List(frames * size * 3);
    for (int t = 0; t < frames; t++) {
      for (int j = 0; j < size * 3; j++) {
        double sum = bih.at(j);
        for (int k = 0; k < inputSize; k++) {
          sum += x[t * inputSize + k] * wih.at2(j, k, inputSize);
        }
        inputs[t * size * 3 + j] = sum;
      }
    }
    final Float32List state = Float32List(size);
    final Float32List recurrent = Float32List(size * 3);
    final Float32List out = Float32List(frames * size);
    for (int n = 0; n < frames; n++) {
      final int t = reverse ? frames - 1 - n : n;
      for (int j = 0; j < size * 3; j++) {
        double sum = bhh.at(j);
        for (int k = 0; k < size; k++) {
          sum += whh.at2(j, k, size) * state[k];
        }
        recurrent[j] = sum;
      }
      for (int j = 0; j < size; j++) {
        final double reset = _sigmoid(inputs[t * size * 3 + j] + recurrent[j]);
        final double update = _sigmoid(
          inputs[t * size * 3 + size + j] + recurrent[size + j],
        );
        final double candidate = _tanh(
          inputs[t * size * 3 + size * 2 + j] + reset * recurrent[size * 2 + j],
        );
        state[j] = (1 - update) * candidate + update * state[j];
        out[t * size + j] = state[j];
      }
    }
    return out;
  }

  static double _sigmoid(double x) => 1.0 / (1.0 + math.exp(-x));

  static double _tanh(double x) {
    if (x > 20) return 1;
    if (x < -20) return -1;
    final double e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }
}

/// A 2-D float32 array (or 1-D when `shape.length == 1`) backed by the
/// shared flat weight buffer.
class _Array {
  const _Array(this._data, this.offset, this.shape);

  final Float32List _data;
  final int offset;
  final List<int> shape;

  double at(int i) => _data[offset + i];

  double at2(int row, int col, int columns) =>
      _data[offset + row * columns + col];
}
