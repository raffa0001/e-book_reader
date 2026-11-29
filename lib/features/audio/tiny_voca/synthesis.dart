import 'dart:typed_data';

/// The acoustic model's input/output contract.
///
/// `ids`/`stress` come from the phonemizer (see `phonemes.dart`). `durations`
/// is one frame count per input token; the model produces `256` samples per
/// frame at 24 kHz (config.json: sample_rate 24000, hop 256).
class PhonemeInput {
  const PhonemeInput({
    required this.ids,
    required this.stress,
    this.wordEnds = const <int>[],
    this.words = const <String>[],
  });

  final List<int> ids;
  final List<int> stress;

  /// Token index (exclusive) where each word ends. Used to turn per-token
  /// durations into word timings for highlight sync.
  final List<int> wordEnds;
  final List<String> words;

  int get length => ids.length;
}

class SynthesisResult {
  const SynthesisResult({
    required this.audio,
    required this.durations,
    this.sampleRate = 24000,
    this.hop = 256,
  });

  final Float32List audio;
  final List<int> durations;
  final int sampleRate;
  final int hop;

  Duration get duration => Duration(
        microseconds: (audio.length * 1000000 / sampleRate).round(),
      );

  /// Start/end offsets in seconds for each word, derived from the model's
  /// per-token duration predictions and the phonemizer's word boundaries.
  List<({double start, double end, String word})> wordTimings(
    PhonemeInput input,
  ) {
    final List<({double start, double end, String word})> out = <
        ({double start, double end, String word})>[];
    if (input.wordEnds.length != input.words.length) {
      return out;
    }
    final double perFrame = hop / sampleRate;
    int frame = 0;
    int from = 0;
    for (int w = 0; w < input.words.length; w++) {
      final int to = input.wordEnds[w].clamp(from, durations.length).toInt();
      int frames = 0;
      for (int t = from; t < to; t++) {
        frames += durations[t];
      }
      final double start = frame * perFrame;
      frame += frames;
      out.add((start: start, end: frame * perFrame, word: input.words[w]));
      from = to;
    }
    return out;
  }
}

/// The two on-device voices shipped with tiny-voca. These are real, distinct
/// models — unlike the aliases exposed by the platform TTS engine.
enum TinyVocaVoice {
  f2(0, 'F2', 'Female'),
  m2(1, 'M2', 'Male');

  const TinyVocaVoice(this.voiceIndex, this.code, this.label);

  final int voiceIndex;
  final String code;
  final String label;
}
