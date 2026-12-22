import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'phonemizer.dart';
import 'synthesis.dart';
import 'tiny_voca_engine.dart';
import 'wav.dart';

enum NarrationStatus { idle, preparing, playing, paused }

/// One spoken word with its time range in the current utterance.
class SpokenWord {
  const SpokenWord(this.text, this.start, this.end);

  final String text;
  final double start;
  final double end;
}

class NarrationSnapshot {
  const NarrationSnapshot({
    required this.status,
    this.words = const <SpokenWord>[],
    this.current = -1,
    this.error,
  });

  final NarrationStatus status;
  final List<SpokenWord> words;
  final int current;
  final Object? error;
}

/// Synthesizes text on-device with tiny-voca, plays it, and publishes the
/// word currently being spoken so the UI can highlight it.
class NarrationController {
  NarrationController({this._phonemizer, this._engine, AudioPlayer? player})
    : _player = player ?? AudioPlayer();

  final Phonemizer? _phonemizer;
  final TinyVocaEngine? _engine;

  /// One word list and one model for the whole app: loading them costs
  /// seconds, so it happens once.
  static Future<Phonemizer>? _sharedPhonemizer;
  static final TinyVocaEngine _sharedEngine = TinyVocaEngine();

  Future<({Phonemizer phonemizer, TinyVocaEngine engine})> _voice() async {
    final TinyVocaEngine engine = _engine ?? _sharedEngine;
    final Future<Phonemizer> phonemizer = _phonemizer != null
        ? Future<Phonemizer>.value(_phonemizer)
        : _sharedPhonemizer ??= Phonemizer.load().onError((
            Object error,
            StackTrace stack,
          ) {
            _sharedPhonemizer = null; // let the next attempt retry
            Error.throwWithStackTrace(error, stack);
          });
    final Phonemizer loaded = await phonemizer;
    await engine.initialize();
    return (phonemizer: loaded, engine: engine);
  }

  /// Loads the voice ahead of the first [speak].
  Future<void> warmUp() async {
    await _voice();
  }
  final AudioPlayer _player;

  final ValueNotifier<NarrationSnapshot> state =
      ValueNotifier<NarrationSnapshot>(
        const NarrationSnapshot(status: NarrationStatus.idle),
      );

  /// Invoked when playback reaches the end of the utterance naturally
  /// (not after [stop]), so the reader can auto-advance the page.
  void Function()? onCompleted;

  final LinkedHashMap<String, Uint8List> _cache =
      LinkedHashMap<String, Uint8List>();
  static const int _cacheLimit = 24;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<void>? _completionSubscription;
  List<SpokenWord> _words = <SpokenWord>[];
  int _current = -1;
  bool _disposed = false;

  /// Bumped by [stop], so speech still being synthesized when the user
  /// stops is discarded instead of starting afterwards.
  int _generation = 0;

  /// Word index at which each sentence of the current utterance starts.
  List<int> _sentenceStarts = <int>[];

  Future<void> speak(
    String text, {
    required TinyVocaVoice voice,
    double speed = 1.0,
  }) async {
    if (text.trim().isEmpty) return;
    await stop();
    final int run = _generation;
    _publish(NarrationStatus.preparing);
    try {
      final (:Phonemizer phonemizer, :TinyVocaEngine engine) = await _voice();

      final String key = sha256
          .convert(utf8.encode('$text|${voice.name}|$speed'))
          .toString();
      Uint8List? wav = _cache[key];
      List<SpokenWord> words = <SpokenWord>[];
      if (wav == null) {
        final ({List<PhonemeInput> chunks, List<int> sentenceWordCounts})
        built = await _chunks(phonemizer, text);
        final List<PhonemeInput> inputs = built.chunks;
        _sentenceStarts = sentenceStarts(built.sentenceWordCounts);
        final BytesBuilder audio = BytesBuilder(copy: false);
        final List<SpokenWord> timings = <SpokenWord>[];
        double offset = 0;
        for (final PhonemeInput input in inputs) {
          if (input.ids.isEmpty) continue;
          final SynthesisResult result = await engine.synthesize(
            input,
            voice: voice,
            speed: speed,
          );
          final Uint8List chunk = encodeWav(result.audio, result.sampleRate);
          // Skip the 44-byte WAV header when joining chunks.
          audio.add(Uint8List.sublistView(chunk, 44));
          for (final timing in result.wordTimings(input)) {
            timings.add(
              SpokenWord(
                timing.word.isEmpty ? '' : timing.word,
                timing.start + offset,
                timing.end + offset,
              ),
            );
          }
          offset += result.audio.length / result.sampleRate;
        }
        if (audio.length == 0) {
          throw StateError('nothing pronounceable in the selected text');
        }
        // Chunks are already PCM16; wrap them in a single WAV container.
        wav = _wrapPcm16(audioBytes: audio.takeBytes(), sampleRate: 24000);
        words = timings;
        _cache[key] = wav;
        _cachedWords[key] = timings;
        if (_cache.length > _cacheLimit) {
          final String oldest = _cache.keys.first;
          _cache.remove(oldest);
          _cachedWords.remove(oldest);
        }
      } else {
        words = _cachedWords[key] ?? <SpokenWord>[];
        // Cached utterances still need sentence bounds for skipping.
        _sentenceStarts = sentenceStarts(_sentenceCounts(phonemizer, text));
      }

      if (_disposed || run != _generation) return;
      _words = words;
      _current = -1;
      _positionSubscription?.cancel();
      _positionSubscription = _player.onPositionChanged.listen(_onPosition);
      _completionSubscription?.cancel();
      _completionSubscription = _player.onPlayerComplete.listen((_) {
        if (_disposed) return;
        _publish(NarrationStatus.idle);
        onCompleted?.call();
      });
      await _player.play(BytesSource(wav));
      if (!_disposed) _publish(NarrationStatus.playing);
    } on Object catch (error) {
      if (!_disposed && run == _generation) {
        state.value = NarrationSnapshot(
          status: NarrationStatus.idle,
          words: _words,
          error: error,
        );
      }
    }
  }

  static Uint8List _wrapPcm16({
    required Uint8List audioBytes,
    required int sampleRate,
  }) {
    final int dataBytes = audioBytes.length;
    final Uint8List wav = Uint8List(44 + dataBytes);
    final ByteData b = ByteData.view(wav.buffer);
    void text(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        wav[offset + i] = s.codeUnitAt(i);
      }
    }

    text(0, 'RIFF');
    b.setUint32(4, 36 + dataBytes, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little);
    b.setUint16(22, 1, Endian.little);
    b.setUint32(24, sampleRate, Endian.little);
    b.setUint32(28, sampleRate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    text(36, 'data');
    b.setUint32(40, dataBytes, Endian.little);
    wav.setRange(44, 44 + dataBytes, audioBytes);
    return wav;
  }

  final Map<String, List<SpokenWord>> _cachedWords =
      <String, List<SpokenWord>>{};

  /// Split prose into model-sized chunks. The model allows 512 tokens; 320
  /// leaves room for BOS/EOS and avoids its quality dropping at the limit.
  ///
  /// Also reports how many spoken words each sentence contributed, so the
  /// UI can skip sentence by sentence.
  Future<({List<PhonemeInput> chunks, List<int> sentenceWordCounts})> _chunks(
    Phonemizer phonemizer,
    String text,
  ) async {
    final List<PhonemeInput> out = <PhonemeInput>[];
    final List<int> counts = <int>[];
    final List<String> sentences = _sentences(text);
    PhonemeInput current = const PhonemeInput(ids: <int>[], stress: <int>[]);
    for (final String sentence in sentences) {
      final PhonemeInput input = phonemizer.phonemize(sentence);
      counts.add(input.words.length);
      // Yield between sentences so a long passage never blocks rendering.
      await Future<void>.delayed(Duration.zero);
      // A sentence already within budget is its own chunk: it keeps natural
      // intonation at the sentence boundary.
      if (input.ids.length > 320) {
        if (current.ids.isNotEmpty) {
          out.add(current);
          current = const PhonemeInput(ids: <int>[], stress: <int>[]);
        }
        out.addAll(_splitTokens(input));
        continue;
      }
      if (current.ids.isNotEmpty &&
          current.ids.length + input.ids.length > 320) {
        out.add(current);
        current = const PhonemeInput(ids: <int>[], stress: <int>[]);
      }
      if (current.ids.isEmpty) {
        current = input;
      } else {
        current = PhonemeInput(
          ids: <int>[...current.ids, ...input.ids.skip(1)],
          stress: <int>[...current.stress, ...input.stress.skip(1)],
          wordEnds: <int>[
            ...current.wordEnds,
            ...input.wordEnds.map((e) => e + current.ids.length - 1),
          ],
          words: <String>[...current.words, ...input.words],
        );
      }
    }
    if (current.ids.isNotEmpty) out.add(current);
    return (chunks: out, sentenceWordCounts: counts);
  }

  /// Word counts per sentence without synthesizing (cached-utterance path).
  List<int> _sentenceCounts(Phonemizer phonemizer, String text) {
    return <int>[
      for (final String sentence in _sentences(text))
        phonemizer.phonemize(sentence).words.length,
    ];
  }

  /// Cumulative word indices at which each sentence starts.
  static List<int> sentenceStarts(List<int> counts) {
    final List<int> starts = <int>[];
    int total = 0;
    for (final int count in counts) {
      starts.add(total);
      total += count;
    }
    return starts;
  }

  /// Number of sentences in the current utterance.
  int get sentenceCount => _sentenceStarts.length;

  int _sentenceAt(int wordIndex) {
    int index = 0;
    for (int i = 0; i < _sentenceStarts.length; i++) {
      if (_sentenceStarts[i] <= wordIndex) {
        index = i;
      }
    }
    return index;
  }

  /// Jump playback to the sentence [delta] sentences away from the one
  /// being spoken; forward past the last sentence stops playback.
  Future<void> skipSentence(int delta) async {
    if (_words.isEmpty || _sentenceStarts.isEmpty) {
      return;
    }
    final int from = _sentenceAt(_current < 0 ? 0 : _current);
    final int target = (from + delta).clamp(0, _sentenceStarts.length - 1);
    if (target == from) {
      if (delta > 0) {
        await stop();
      }
      return;
    }
    final SpokenWord word = _words[_sentenceStarts[target]];
    await _player.seek(Duration(milliseconds: (word.start * 1000).round()));
    _current = _sentenceStarts[target];
    if (!_disposed) {
      _publish(NarrationStatus.playing);
    }
  }

  /// Dart's RegExp has no lookbehind, so split after sentence marks by hand.
  static List<String> _sentences(String text) {
    final List<String> out = <String>[];
    final StringBuffer buffer = StringBuffer();
    int i = 0;
    while (i < text.length) {
      final String c = text[i];
      buffer.write(c);
      if ((c == '.' || c == '!' || c == '?') && i + 1 < text.length) {
        final String next = text[i + 1];
        if (next == ' ' || next == '\n' || next == '\r') {
          while (i + 1 < text.length &&
              (text[i + 1] == ' ' ||
                  text[i + 1] == '\n' ||
                  text[i + 1] == '\r')) {
            i++;
          }
          if (buffer.toString().trim().isNotEmpty) {
            out.add(buffer.toString().trim());
          }
          buffer.clear();
        }
      }
      i++;
    }
    if (buffer.toString().trim().isNotEmpty) {
      out.add(buffer.toString().trim());
    }
    return out;
  }

  static List<PhonemeInput> _splitTokens(PhonemeInput input) {
    final List<PhonemeInput> out = <PhonemeInput>[];
    int start = 1;
    while (start < input.ids.length - 1) {
      int end = (start + 320).clamp(start, input.ids.length - 1).toInt();
      // Prefer a word boundary (the <sp> token) as the cut point.
      if (end < input.ids.length - 1) {
        for (int i = end; i > start; i--) {
          if (input.ids[i] == 3) {
            end = i;
            break;
          }
        }
      }
      final List<int> ids = <int>[1, ...input.ids.sublist(start, end), 2];
      final List<int> stress = <int>[0, ...input.stress.sublist(start, end), 0];
      final int shift = start - 1;
      final List<int> wordEnds = input.wordEnds
          .where((e) => e > start && e <= end)
          .map((e) => e - shift + 1)
          .toList();
      final List<String> words = <String>[
        for (int i = 0; i < input.wordEnds.length; i++)
          if (input.wordEnds[i] > start && input.wordEnds[i] <= end)
            (i < input.words.length ? input.words[i] : ''),
      ];
      out.add(
        PhonemeInput(
          ids: ids,
          stress: stress,
          wordEnds: wordEnds,
          words: words,
        ),
      );
      start = end;
    }
    return out;
  }

  void _onPosition(Duration position) {
    final double seconds = position.inMicroseconds / 1000000;
    int found = -1;
    for (int i = 0; i < _words.length; i++) {
      if (seconds >= _words[i].start && seconds < _words[i].end) {
        found = i;
        break;
      }
    }
    if (found != _current) {
      _current = found;
      if (!_disposed) {
        _publish(NarrationStatus.playing);
      }
    }
  }

  Future<void> pause() async {
    if (state.value.status == NarrationStatus.playing) {
      await _player.pause();
      _publish(NarrationStatus.paused);
    }
  }

  Future<void> resume() async {
    if (state.value.status == NarrationStatus.paused) {
      await _player.resume();
      _publish(NarrationStatus.playing);
    }
  }

  Future<void> stop() async {
    _generation++;
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    await _completionSubscription?.cancel();
    _completionSubscription = null;
    await _player.stop();
    _words = <SpokenWord>[];
    _current = -1;
    if (!_disposed) {
      _publish(NarrationStatus.idle);
    }
  }

  void _publish(NarrationStatus status) {
    state.value = NarrationSnapshot(
      status: status,
      words: List<SpokenWord>.from(_words),
      current: _current,
    );
  }

  void dispose() {
    _disposed = true;
    unawaited(stop());
    _positionSubscription?.cancel();
    _player.dispose();
    state.dispose();
  }
}
